import argparse
import json
import os
import re
import shlex
import socket
import subprocess
import sys
from pathlib import Path

SUBPROCESS_TIMEOUT_SECONDS = 120
NIX_EVAL_TIMEOUT_SECONDS = 60
# Remote darwin deploys (rsync + ssh + remote build) can take a while.
REMOTE_TIMEOUT_SECONDS = 3600
DARWIN_REMOTE_MKTEMP_TEMPLATE = "/tmp/nhw-flake.XXXXXX"
DARWIN_REMOTE_TMP_PATTERN = re.compile(r"^/tmp/nhw-flake\.[A-Za-z0-9]+$")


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


def clean() -> None:
    subprocess.run(["nh", "clean", "all"], check=True, timeout=SUBPROCESS_TIMEOUT_SECONDS)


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
    if update is True:
        cmd.append("-u")
    elif update is not None:
        cmd.extend(["-U", update])
    subprocess.run(cmd, env=custom_env, check=True, timeout=SUBPROCESS_TIMEOUT_SECONDS)


def _mk_remote_temp_dir(ssh_target: str, ssh_opts: list[str]) -> str:
    """Create a staging dir on the remote host; returns its path."""
    result = subprocess.run(
        ["ssh", *ssh_opts, ssh_target, "mktemp", "-d", DARWIN_REMOTE_MKTEMP_TEMPLATE],
        text=True,
        capture_output=True,
        check=True,
        timeout=NIX_EVAL_TIMEOUT_SECONDS,
    )
    # Login sessions can print MOTD/profile noise to stdout before the
    # command output, so take the last line (mktemp's path). The regex
    # guard below still rejects anything unexpected.
    lines = result.stdout.strip().splitlines()
    remote_tmp = lines[-1] if lines else ""
    if not DARWIN_REMOTE_TMP_PATTERN.match(remote_tmp):
        raise ValueError(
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


def _run_remote_nh_darwin(
    mode: str,
    host: str,
    ssh_target: str,
    remote_tmp: str,
    update: bool | str | None,
    ssh_opts: list[str],
) -> None:
    """Run `nh darwin <mode>` on the remote host against the staged flake."""
    parts = [
        f"NH_FLAKE={shlex.quote(remote_tmp)}",
        "nh",
        "darwin",
        mode,
        "-H",
        shlex.quote(host),
    ]
    if update is True:
        parts.append("-u")
    elif update is not None:
        parts.extend(["-U", shlex.quote(update)])
    remote_cmd = " ".join(parts)
    # -t allocates a tty so remote sudo can prompt if needed.
    subprocess.run(
        ["ssh", "-t", *ssh_opts, ssh_target, remote_cmd],
        check=True,
        timeout=REMOTE_TIMEOUT_SECONDS,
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
            timeout=NIX_EVAL_TIMEOUT_SECONDS,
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
        print(f"Running remote `nh darwin {mode}` on {ssh_target} ...", file=sys.stderr)
        _run_remote_nh_darwin(mode, host, ssh_target, remote_tmp, update, ssh_opts)
    finally:
        print(f"Cleaning up {ssh_target}:{remote_tmp} ...", file=sys.stderr)
        _cleanup_remote_temp_dir(ssh_target, remote_tmp, ssh_opts)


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
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
            timeout=NIX_EVAL_TIMEOUT_SECONDS,
        )
    except subprocess.CalledProcessError as exc:
        print(f"Error: `nix eval` failed for flake {flake_path}:", file=sys.stderr)
        if exc.stderr:
            print(exc.stderr.strip(), file=sys.stderr)
        else:
            print(exc, file=sys.stderr)
        sys.exit(1)
    except subprocess.TimeoutExpired:
        print(f"Error: `nix eval` timed out for flake {flake_path}", file=sys.stderr)
        sys.exit(1)
    try:
        configs = json.loads(result.stdout)
    except json.JSONDecodeError as exc:
        print(f"Error: could not parse `nix eval` output as JSON: {exc}", file=sys.stderr)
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
    subprocess.run(["nh", "--version"], check=True, timeout=SUBPROCESS_TIMEOUT_SECONDS)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "mode",
        nargs="?",
        type=str,
        choices=["switch", "boot", "build", "clean"],
        help="Mode to run nh in",
        default="switch",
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
        "--version",
        "-v",
        action="store_true",
        help="print version information",
    )
    args = parser.parse_args()
    if args.version:
        print_version()
        return
    args.host = _normalize_host(args.host)
    if args.target is not None and args.target.strip() != "":
        ssh_target = args.target.strip()
    else:
        ssh_target = args.host
    if args.mode == "clean":
        clean()
        return
    if args.flake is None:
        parser.error("--flake is required (pass -F or set NH_FLAKE)")
    flake_hosts = parse_flake(args.flake)
    nh_cmd = flake_hosts.get(args.host)
    if nh_cmd is None:
        parser.error(f"Host {args.host} not in flake")
    run(
        nh_cmd,
        args.mode,
        args.host,
        args.flake,
        args.remote,
        args.update,
        ssh_target,
    )


if __name__ == "__main__":
    main()
