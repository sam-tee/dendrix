import argparse
import json
import os
import re
import shlex
import shutil
import socket
import subprocess
import sys
import tempfile
from collections.abc import Generator
from contextlib import contextmanager
from pathlib import Path

# Remote darwin deploys (rsync + ssh + remote build) can take a while.
REMOTE_TIMEOUT_SECONDS = 3600
DARWIN_REMOTE_MKTEMP_TEMPLATE = "/tmp/nhw-flake.XXXXXX"
DARWIN_REMOTE_TMP_PATTERN = re.compile(r"^/tmp/nhw-flake\.[A-Za-z0-9]+$")
# Exit code the remote launcher script uses when neither nhw nor nh is on
# PATH. Picked to avoid clashing with ssh (255), shells (126/127) and
# signals (128+n).
REMOTE_NO_NH_EXIT_CODE = 87
# Modes each nh subcommand supports; `clean` is handled separately.
NH_MODES = {
    "os": {"switch", "boot", "test", "build"},
    "darwin": {"switch", "build"},
    "home": {"switch", "build"},
}
# Subcommands of `nh clean`; anything else gets the default `all` inserted.
NH_CLEAN_SUBCOMMANDS = {"all", "user", "profile", "help"}


class NhwError(Exception):
    """A failure with a user-facing message; reported without a traceback."""

    def __init__(self, message: str, exit_code: int = 1) -> None:
        super().__init__(message)
        self.exit_code = exit_code


def _normalize_host(host: str | None) -> str:
    """Map empty/localhost hostnames to the machine hostname.

    Any other value is passed through verbatim -- it is used as-is for
    both the flake lookup and `nh -H`.
    """
    if not host or host.strip() == "" or host.strip().lower() == "localhost":
        fallback = socket.gethostname().split(".")[0]
        print(
            f"Warning: empty/localhost hostname supplied; using local hostname '{fallback}'",
            file=sys.stderr,
        )
        return fallback
    return host.strip()


def _ssh_base_opts() -> list[str]:
    """Extra options for our own ssh invocations.

    Honors NHW_SSHOPTS, falling back to NH_SSHOPTS/NIX_SSHOPTS for
    consistency with nh/nixos-rebuild conventions.
    """
    raw = (
        os.environ.get("NHW_SSHOPTS")
        or os.environ.get("NH_SSHOPTS")
        or os.environ.get("NIX_SSHOPTS")
        or ""
    )
    return shlex.split(raw) if raw.strip() else []


def clean(clean_args: list[str] | None = None) -> None:
    """Run `nh clean`, inserting the default `all` subcommand if needed.

    Extra arguments are forwarded verbatim when the first one is a known
    `nh clean` subcommand; otherwise `all` is inserted first, so e.g.
    `--keep-since 1d` becomes `nh clean all --keep-since 1d`.
    """
    forwarded = list(clean_args) if clean_args else []
    if not forwarded or forwarded[0] not in NH_CLEAN_SUBCOMMANDS:
        forwarded.insert(0, "all")
    subprocess.run(["nh", "clean", *forwarded], check=True)


def run(
    nh_cmd: str,
    mode: str,
    host: str,
    flake_path: Path | str,
    remote: bool,
    update: bool | str | None,
    ssh_target: str | None = None,
) -> None:
    if remote and nh_cmd == "darwin":
        # `nh darwin` has --build-host but no --target-host, and --build-host
        # alone builds remotely but activates locally -- useless for a
        # Linux -> Mac deploy. Sync the flake to a temp dir on the Mac and
        # run the rebuild locally over there instead.
        run_darwin_remote(mode, host, ssh_target or host, flake_path, update)
        return
    if remote and nh_cmd == "home":
        print(
            "Error: `nh home` has no --target-host flag, so remote deploys "
            "are not supported for home configurations",
            file=sys.stderr,
        )
        sys.exit(1)
    custom_env = os.environ.copy()
    custom_env["NH_FLAKE"] = str(flake_path)
    cmd = ["nh", nh_cmd, mode, "-H", host]
    if remote:
        remote_host = ssh_target or host
        cmd.extend(["--build-host", remote_host, "--target-host", remote_host])
    if isinstance(update, str):
        cmd.extend(["-U", update])
    elif update:
        cmd.append("-u")
    subprocess.run(cmd, env=custom_env, check=True)


def _mk_remote_temp_dir(ssh_target: str, ssh_opts: list[str]) -> str:
    """Create a staging dir on the remote host; returns its path."""
    result = subprocess.run(
        ["ssh", *ssh_opts, ssh_target, "mktemp", "-d", DARWIN_REMOTE_MKTEMP_TEMPLATE],
        text=True,
        capture_output=True,
        check=True,
    )
    # Login sessions can print MOTD/profile noise to stdout before the
    # command output, so take the last line (mktemp's path). The regex
    # guard below still rejects anything unexpected.
    lines = result.stdout.strip().splitlines()
    remote_tmp = lines[-1] if lines else ""
    if not DARWIN_REMOTE_TMP_PATTERN.match(remote_tmp):
        raise NhwError(
            f"Refusing to use unexpected remote temp dir {remote_tmp!r} "
            f"from host {ssh_target!r}"
        )
    return remote_tmp


def _rsync_flake_to_remote(
    flake_path: Path | str, ssh_target: str, remote_tmp: str, ssh_opts: list[str]
) -> None:
    """Copy the flake (including dirty state and .git) to the remote temp dir."""
    src = str(flake_path)
    if Path(src).is_dir() and not src.endswith("/"):
        src += "/"
    cmd = [
        "rsync",
        "-a",
        "--delete",
        "--compress",
        "--exclude=result",
        "--exclude=result-*",
    ]
    if ssh_opts:
        cmd.extend(["-e", f"ssh {' '.join(shlex.quote(o) for o in ssh_opts)}"])
    cmd.extend([src, f"{ssh_target}:{remote_tmp}/"])
    subprocess.run(cmd, check=True, timeout=REMOTE_TIMEOUT_SECONDS)


def _remote_darwin_script(
    mode: str,
    host: str,
    ssh_target: str,
    remote_tmp: str,
    update: bool | str | None,
) -> str:
    """Build a POSIX sh script that runs the rebuild with whatever the Mac has.

    Prefers the remote `nhw` (run in local mode, so it uses its own bundled
    `nh`), then a bare `nh darwin`, and otherwise prints an error with the
    remote PATH and exits with REMOTE_NO_NH_EXIT_CODE.
    """
    nhw_cmd = ["nhw", mode, "--flake", remote_tmp, "--host", host]
    nh_cmd = ["nh", "darwin", mode, "-H", host]
    if isinstance(update, str):
        # `=` keeps an input name starting with `-` from parsing as a flag.
        nhw_cmd.append(f"--update={update}")
        nh_cmd.extend(["-U", update])
    elif update:
        nhw_cmd.append("--update")
        nh_cmd.append("-u")
    # The PATH is only known remotely, so the script prints the message itself.
    missing_fmt = (
        "Error: neither `nhw` nor `nh` found on PATH on %s "
        "(non-interactive SSH PATH: %s). Install at least one of them on the "
        "target, e.g. add nhw or nh to its system packages.\\n"
    )
    return "\n".join(
        [
            "if command -v nhw >/dev/null 2>&1; then",
            f"  exec {shlex.join(nhw_cmd)}",
            "elif command -v nh >/dev/null 2>&1; then",
            f"  NH_FLAKE={shlex.quote(remote_tmp)}; export NH_FLAKE",
            f"  exec {shlex.join(nh_cmd)}",
            "fi",
            shlex.join(["printf", missing_fmt, ssh_target]) + ' "$PATH" >&2',
            f"exit {REMOTE_NO_NH_EXIT_CODE}",
        ]
    )


def _run_remote_nh_darwin(
    mode: str,
    host: str,
    ssh_target: str,
    remote_tmp: str,
    update: bool | str | None,
    ssh_opts: list[str],
) -> None:
    """Run the darwin rebuild on the remote host against the staged flake.

    Detection and the rebuild happen in a single ssh round trip; see
    _remote_darwin_script.
    """
    script = _remote_darwin_script(mode, host, ssh_target, remote_tmp, update)
    # ssh hands the command to the remote login shell (often zsh), so wrap
    # the script in `sh -c` to keep it POSIX.
    remote_cmd = shlex.join(["sh", "-c", script])
    # -t allocates a tty so remote sudo can prompt if needed.
    result = subprocess.run(
        ["ssh", "-t", *ssh_opts, ssh_target, remote_cmd],
        check=False,
        timeout=REMOTE_TIMEOUT_SECONDS,
    )
    if result.returncode == REMOTE_NO_NH_EXIT_CODE:
        # The remote script has already printed the details.
        raise NhwError(f"no usable nhw or nh on {ssh_target}", result.returncode)
    if result.returncode != 0:
        raise NhwError(
            f"remote darwin {mode} on {ssh_target} failed "
            f"(exit code {result.returncode})",
            result.returncode if result.returncode > 0 else 1,
        )


def _cleanup_remote_temp_dir(
    ssh_target: str, remote_tmp: str, ssh_opts: list[str]
) -> None:
    """Remove the remote staging dir; never raises."""
    if not DARWIN_REMOTE_TMP_PATTERN.match(remote_tmp):
        print(
            f"Warning: skipping cleanup of unexpected remote path {remote_tmp!r}",
            file=sys.stderr,
        )
        return
    try:
        subprocess.run(
            ["ssh", *ssh_opts, ssh_target, "rm", "-rf", "--", remote_tmp],
            check=True,
        )
    except (subprocess.SubprocessError, OSError) as exc:
        print(
            f"Warning: failed to clean up remote temp dir {remote_tmp!r} "
            f"on {ssh_target!r}: {exc}",
            file=sys.stderr,
        )


def run_darwin_remote(
    mode: str,
    host: str,
    ssh_target: str,
    flake_path: Path | str,
    update: bool | str | None,
) -> None:
    """Deploy a darwin config to a remote Mac via rsync + ssh.

    Stages the flake in a temp dir on the target, runs the rebuild locally
    there, and always removes the temp dir afterwards.
    """
    ssh_opts = _ssh_base_opts()
    print(f"Creating staging dir on {ssh_target}...", file=sys.stderr)
    remote_tmp = _mk_remote_temp_dir(ssh_target, ssh_opts)
    try:
        print(f"Syncing flake to {ssh_target}:{remote_tmp}/ ...", file=sys.stderr)
        _rsync_flake_to_remote(flake_path, ssh_target, remote_tmp, ssh_opts)
        print(f"Running remote darwin {mode} on {ssh_target} ...", file=sys.stderr)
        _run_remote_nh_darwin(mode, host, ssh_target, remote_tmp, update, ssh_opts)
    finally:
        print(f"Cleaning up {ssh_target}:{remote_tmp} ...", file=sys.stderr)
        _cleanup_remote_temp_dir(ssh_target, remote_tmp, ssh_opts)


def _git(*args: str, cwd: Path | str) -> str:
    result = subprocess.run(
        ["git", "-C", str(cwd), *args],
        text=True,
        capture_output=True,
        check=True,
    )
    return result.stdout.strip()


@contextmanager
def pr_checkout(flake_path: Path, pr: int, remote: str) -> Generator[Path]:
    """Yield a throwaway checkout of PR `pr` of the flake's git repo.

    Clones the flake's repo into a temp dir, fetches `refs/pull/<pr>/head`
    (as served by Forgejo/Gitea and GitHub) from `remote` into it and checks
    that out, so the user's own checkout is never touched. The clone keeps a
    real .git dir, so remote darwin deploys can rsync it as-is. Yields the
    flake path inside the clone and removes the clone afterwards.
    """
    flake_path = flake_path.expanduser().resolve()
    try:
        toplevel = Path(_git("rev-parse", "--show-toplevel", cwd=flake_path))
        remote_url = _git("remote", "get-url", remote, cwd=flake_path)
    except subprocess.CalledProcessError as exc:
        detail = (exc.stderr or "").strip() or str(exc)
        raise NhwError(
            f"--pr needs the flake to be a git repo with remote {remote!r}: {detail}"
        ) from exc
    subdir = flake_path.relative_to(toplevel)
    tmp = Path(tempfile.mkdtemp(prefix=f"nhw-pr-{pr}-"))
    try:
        clone = tmp / "flake"
        print(f"Cloning {toplevel} to {clone} ...", file=sys.stderr)
        subprocess.run(
            ["git", "clone", "--quiet", "--no-checkout", str(toplevel), str(clone)],
            check=True,
        )
        ref = f"refs/pull/{pr}/head"
        print(f"Fetching PR #{pr} ({ref}) from {remote} ...", file=sys.stderr)
        fetch = subprocess.run(
            ["git", "-C", str(clone), "fetch", "--quiet", remote_url, ref],
            check=False,
        )
        if fetch.returncode != 0:
            raise NhwError(f"could not fetch PR #{pr} ({ref}) from {remote_url}")
        subprocess.run(
            ["git", "-C", str(clone), "checkout", "--quiet", "--detach", "FETCH_HEAD"],
            check=True,
        )
        summary = _git("log", "-1", "--format=%h %s", "HEAD", cwd=clone)
        print(f"Using PR #{pr} at {summary}", file=sys.stderr)
        yield clone / subdir
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _validate_flake_path_for_nix_expr(flake_path: Path) -> str:
    """Validate a flake path for safe interpolation into a Nix expression.

    Rejects quotes/newlines to prevent Nix expression injection. Returns a
    JSON-encoded path string safe to embed in the expression.
    """
    raw = str(flake_path)
    if any(c in raw for c in ('"', "'", "`", "$", "\n", "\r", "\x00")):
        raise ValueError(
            f"Refusing to interpolate unsafe flake path into Nix expression: {raw!r} "
            "(contains quotes, newlines, or shell/Nix metacharacters)"
        )
    # json.dumps produces a double-quoted, escaped string Nix can parse as a string literal.
    return json.dumps(f"path:{raw}")


def parse_flake(flake_url: Path | str) -> dict[str, str]:
    flake_path = Path(flake_url).expanduser().resolve()
    try:
        encoded = _validate_flake_path_for_nix_expr(flake_path)
    except ValueError as exc:
        print(f"Error: invalid flake path: {exc}", file=sys.stderr)
        sys.exit(1)
    get_flake = f"builtins.getFlake {encoded}"
    configs_expr = (
        f"let f = {get_flake}; in {{ "
        "nixos = builtins.attrNames (f.nixosConfigurations or {}); "
        "darwin = builtins.attrNames (f.darwinConfigurations or {}); "
        "home = builtins.attrNames (f.homeConfigurations or {}); }"
    )
    try:
        result = subprocess.run(
            ["nix", "eval", "--impure", "--json", "--expr", configs_expr],
            text=True,
            capture_output=True,
            check=True,
        )
    except subprocess.CalledProcessError as exc:
        print(f"Error: `nix eval` failed for flake {flake_path}:", file=sys.stderr)
        if exc.stderr:
            print(exc.stderr.strip(), file=sys.stderr)
        else:
            print(exc, file=sys.stderr)
        sys.exit(1)
    try:
        configs = json.loads(result.stdout)
    except json.JSONDecodeError as exc:
        print(
            f"Error: could not parse `nix eval` output as JSON: {exc}", file=sys.stderr
        )
        sys.exit(1)
    output: dict[str, str] = {}
    for host in configs.get("nixos", []):
        output[host] = "os"
    for host in configs.get("darwin", []):
        output[host] = "darwin"
    for host in configs.get("home", []):
        output[host] = "home"
    return output


def print_version():
    subprocess.run(["nh", "--version"], check=True)


def _format_cmd(cmd: object) -> str:
    if isinstance(cmd, (list, tuple)):
        return shlex.join(str(part) for part in cmd)
    return str(cmd)


def main():
    try:
        _main()
    except NhwError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(exc.exit_code)
    except subprocess.CalledProcessError as exc:
        print(
            f"Error: `{_format_cmd(exc.cmd)}` failed with exit code {exc.returncode}",
            file=sys.stderr,
        )
        sys.exit(exc.returncode if exc.returncode > 0 else 1)
    except subprocess.TimeoutExpired as exc:
        print(
            f"Error: `{_format_cmd(exc.cmd)}` timed out after {exc.timeout:g}s",
            file=sys.stderr,
        )
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)


def _main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "mode",
        nargs="?",
        type=str,
        choices=["switch", "boot", "test", "build", "clean"],
        help="Mode to run nh in. Defaults to switch, or test with --pr. "
        "`clean` forwards any extra arguments to `nh clean` "
        "(defaulting to the `all` subcommand)",
        default=None,
    )
    parser.add_argument(
        "--flake",
        "-F",
        type=Path,
        help="Path to flake. Defaults to NH_FLAKE",
        default=Path(os.environ["NH_FLAKE"]).expanduser()
        if "NH_FLAKE" in os.environ
        else None,
    )
    parser.add_argument(
        "--host",
        "-H",
        type=str,
        help="Host to update. Defaults to machine hostname",
        default=socket.gethostname().split(".")[0],
    )
    parser.add_argument(
        "--target",
        "-T",
        type=str,
        default=None,
        help="SSH destination for remote deploys. Defaults to the --host value",
    )
    parser.add_argument(
        "--remote",
        "-R",
        action="store_true",
        help="build on remote (darwin: rsync flake to temp dir and rebuild via ssh)",
    )
    parser.add_argument(
        "--update",
        "-u",
        nargs="?",
        const=True,
        help="Update provided input or all inputs",
    )
    parser.add_argument(
        "--pr",
        "-P",
        type=int,
        metavar="NUMBER",
        default=None,
        help="Deploy the flake from this PR (refs/pull/NUMBER/head) in a temp "
        "checkout. Defaults the mode to test (switch for darwin/home)",
    )
    parser.add_argument(
        "--pr-remote",
        type=str,
        metavar="REMOTE",
        default="origin",
        help="Git remote of the flake repo to fetch --pr from. Defaults to origin",
    )
    parser.add_argument(
        "--version",
        "-v",
        action="store_true",
        help="print version information",
    )
    # parse_known_args so unrecognised arguments after `clean` can be
    # forwarded to `nh clean`; for any other mode they are an error, as
    # with parse_args.
    args, clean_args = parser.parse_known_args()
    if clean_args and args.mode != "clean":
        parser.error(f"unrecognized arguments: {' '.join(clean_args)}")
    if args.version:
        print_version()
        return
    args.host = _normalize_host(args.host)
    if args.target is not None and args.target.strip() != "":
        ssh_target = args.target.strip()
    else:
        ssh_target = args.host
    if args.mode == "clean":
        if args.pr is not None:
            parser.error("--pr cannot be used with clean")
        clean(clean_args)
        return
    if args.pr is not None and args.pr <= 0:
        parser.error("--pr must be a positive PR number")
    if args.flake is None:
        parser.error("--flake is required (pass -F or set NH_FLAKE)")
    if args.pr is None:
        _deploy(parser, args, args.flake, ssh_target)
        return
    with pr_checkout(args.flake, args.pr, args.pr_remote) as pr_flake:
        _deploy(parser, args, pr_flake, ssh_target)


def _deploy(
    parser: argparse.ArgumentParser,
    args: argparse.Namespace,
    flake: Path,
    ssh_target: str,
) -> None:
    # Hosts are read from the flake being deployed, so a PR can add new ones.
    flake_hosts = parse_flake(flake)
    nh_cmd = flake_hosts.get(args.host)
    if nh_cmd is None:
        parser.error(f"Host {args.host} not in flake")
    mode = args.mode
    if mode is None:
        # PRs default to test, but nh darwin/home have no test mode.
        if args.pr is not None and "test" in NH_MODES[nh_cmd]:
            mode = "test"
        else:
            mode = "switch"
    elif mode not in NH_MODES[nh_cmd]:
        parser.error(
            f"`nh {nh_cmd}` does not support {mode}; "
            f"use one of: {', '.join(sorted(NH_MODES[nh_cmd]))}"
        )
    run(
        nh_cmd,
        mode,
        args.host,
        flake,
        args.remote,
        args.update,
        ssh_target,
    )


if __name__ == "__main__":
    main()
