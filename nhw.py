import argparse
import json
import os
import socket
import subprocess
import sys
from pathlib import Path

SUBPROCESS_TIMEOUT_SECONDS = 120
NIX_EVAL_TIMEOUT_SECONDS = 60


def _normalize_host(host: str | None) -> str:
    """Map empty/localhost hostnames to the machine hostname."""
    if not host or host.strip() == "" or host.strip().lower() == "localhost":
        fallback = socket.gethostname().split(".")[0]
        print(
            f"Warning: empty/localhost hostname supplied; using local hostname '{fallback}'",
            file=sys.stderr,
        )
        return fallback
    return host.split(".")[0]


def clean() -> None:
    subprocess.run(["nh", "clean", "all"], check=True, timeout=SUBPROCESS_TIMEOUT_SECONDS)


def run(
    nh_cmd: str,
    mode: str,
    host: str,
    flake_path: Path | str,
    remote: bool,
    update: bool | str | None,
) -> None:
    custom_env = os.environ.copy()
    custom_env["NH_FLAKE"] = str(flake_path)
    cmd = ["nh", nh_cmd, mode, "-H", host]
    if remote:
        cmd.extend(["--build-host", host, "--target-host", host])
    if update is True:
        cmd.append("-u")
    elif update is not None:
        cmd.extend(["-U", update])
    subprocess.run(cmd, env=custom_env, check=True, timeout=SUBPROCESS_TIMEOUT_SECONDS)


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
        "--remote",
        "-R",
        action="store_true",
        help="build on remote",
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
    )


if __name__ == "__main__":
    main()
