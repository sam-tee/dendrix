import argparse
import json
import os
import socket
import subprocess
from pathlib import Path


def mkCmd(cmd: str) -> list[str]:
    return cmd.split(" ")


def get_build_host(host: str) -> str:
    if host == "duet3":
        return "oracle"
    return host


def clean() -> None:
    cmd = mkCmd("nh clean all")
    subprocess.run(cmd, check=True)


def run(
    type: str,
    mode: str,
    host: str,
    flake_path: Path | str,
    remote: bool,
    update: bool | str | None,
):
    custom_env = os.environ.copy()
    custom_env["NH_FLAKE"] = str(flake_path)
    command = f"nh {type} {mode} -H {host}"
    cmd = mkCmd(command)
    if remote:
        cmd.extend(
            [
                "--build-host",
                get_build_host(host),
                "--target-host",
                host,
            ]
        )
    if update is True:
        cmd.extend(["-u"])
    elif update is False:
        pass
    elif update is not None:
        cmd.extend(["-U", update])
    subprocess.run(cmd, env=custom_env, check=True)


def get_hosts(hosts: dict) -> dict[str, str]:
    output: dict[str, str] = {}
    for host, info in hosts.items():
        system = info.get("system")
        host_type = info.get("hostType")
        if system == "":
            continue
        if host_type == "darwin":
            output[host] = "darwin"
        elif host_type == "home":
            output[host] = "home"
        elif host_type == "nixos":
            output[host] = "os"
    return output


def parse_flake(flake_url: Path | str):
    cmd = mkCmd(f"nix eval {flake_url}#hosts --json")
    outputs = subprocess.run(
        cmd,
        text=True,
        capture_output=True,
        check=True,
    )
    hosts = json.loads(outputs.stdout)
    return get_hosts(hosts)


def print_version():
    cmd = mkCmd("nh --version")
    subprocess.run(cmd, check=True)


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
        default=socket.gethostname(),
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
    flake_hosts = parse_flake(args.flake)
    type = flake_hosts.get(args.host)
    if type is None:
        print(f"\033[31mError: Host {args.host} not in flake\033[0m")
        return
    run(
        type,
        args.mode,
        args.host,
        args.flake,
        args.remote,
        args.update,
    )


if __name__ == "__main__":
    main()
