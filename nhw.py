import argparse
import json
import os
import socket
import subprocess
from pathlib import Path


def clean() -> None:
    subprocess.run(["nh", "clean", "all"], check=True)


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
    subprocess.run(cmd, env=custom_env, check=True)


def parse_flake(flake_url: Path | str) -> dict[str, str]:
    flake_path = Path(flake_url).expanduser().resolve()
    get_flake = f'builtins.getFlake "path:{flake_path}"'
    configs_expr = (
        f"let f = {get_flake}; in {{ "
        "nixos = builtins.attrNames (f.nixosConfigurations or {}); "
        "darwin = builtins.attrNames (f.darwinConfigurations or {}); "
        "home = builtins.attrNames (f.homeConfigurations or {}); }"
    )
    result = subprocess.run(
        ["nix", "eval", "--impure", "--json", "--expr", configs_expr],
        text=True,
        stdout=subprocess.PIPE,
        check=True,
    )
    configs = json.loads(result.stdout)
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
