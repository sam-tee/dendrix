import argparse
import os
import re
import subprocess
import tempfile
from pathlib import Path

from ruamel.yaml import YAML
from ruamel.yaml.comments import CommentedMap, CommentedSeq
from ruamel.yaml.scalarstring import PlainScalarString


def replace_references(node, old_value, new_value):
    if isinstance(node, CommentedMap):
        for key, value in node.items():
            if value is old_value:
                node[key] = new_value
            else:
                replace_references(value, old_value, new_value)
    elif isinstance(node, CommentedSeq):
        for idx, value in enumerate(node):
            if value is old_value:
                node[idx] = new_value
            else:
                replace_references(value, old_value, new_value)


def update_secrets(
    host_age_key: str,
    target_host: str,
    flake_path: Path,
    rule_index: int | None = None,
    auto_yes: bool = False,
):
    if not re.fullmatch(r"[A-Za-z0-9_-]+", target_host):
        raise ValueError(
            f"Invalid host name {target_host!r}: "
            "only alphanumeric characters, dash and underscore are allowed"
        )
    yaml_file = flake_path / ".sops.yaml"
    secrets_yaml = flake_path / "secrets.yaml"
    if not yaml_file.is_file():
        raise RuntimeError(f"SOPS config not found: {yaml_file}")
    if not secrets_yaml.is_file():
        raise RuntimeError(f"Encrypted secrets file not found: {secrets_yaml}")
    status = subprocess.run(
        ["git", "status", "--porcelain", "--", ".sops.yaml", "secrets.yaml"],
        cwd=flake_path,
        text=True,
        capture_output=True,
        check=True,
        timeout=120,
    )
    if status.stdout.strip():
        raise RuntimeError(
            "Flake has uncommitted changes to .sops.yaml/secrets.yaml; "
            "commit or stash them before deploying"
        )

    yaml = YAML()
    yaml.preserve_quotes = True
    yaml.indent(mapping=2, sequence=4, offset=2)
    data = yaml.load(yaml_file.read_text())
    keys = data["keys"]

    found = False
    for key in keys:
        anchor = getattr(key, "anchor", None)
        anchor_name = anchor.value if anchor else None
        if anchor_name == target_host:
            if str(key) == host_age_key:
                print(f"Secrets key for {target_host} is unchanged")
                return
            replacement = PlainScalarString(host_age_key)
            replacement.yaml_set_anchor(target_host, always_dump=True)
            replace_references(data, key, replacement)
            found = True
            break
    if not found:
        replacement = PlainScalarString(host_age_key)
        replacement.yaml_set_anchor(target_host, always_dump=True)
        keys.append(replacement)

        creation_rules = data.get("creation_rules", [])
        if not creation_rules:
            raise RuntimeError(f"No creation_rules found in {yaml_file}")
        # Collect (rule_idx, key_group) pairs that contain an age list.
        indexed_age_groups: list[tuple[int, dict]] = [
            (rule_idx, key_group)
            for rule_idx, rule in enumerate(creation_rules)
            for key_group in rule.get("key_groups", [])
            if "age" in key_group
        ]
        if not indexed_age_groups:
            raise RuntimeError(f"No age key groups found in {yaml_file}")
        if rule_index is not None:
            if not 0 <= rule_index < len(creation_rules):
                raise ValueError(
                    f"--secrets-rule-index {rule_index} out of range "
                    f"(0..{len(creation_rules) - 1})"
                )
            target_groups = [
                group
                for idx, group in indexed_age_groups
                if idx == rule_index
            ]
            if not target_groups:
                raise RuntimeError(
                    f"creation_rules[{rule_index}] has no age key groups "
                    f"in {yaml_file}"
                )
        elif len(creation_rules) == 1 and len(indexed_age_groups) == 1:
            # Unambiguous: single rule with a single age group.
            target_groups = [indexed_age_groups[0][1]]
        else:
            # Ambiguous over-grant risk: don't silently add to every group.
            print(
                "Multiple creation rules / age key groups found; "
                "adding the new host key to all of them would over-grant "
                "access."
            )
            for idx, rule in enumerate(creation_rules):
                n_age = sum(
                    1 for kg in rule.get("key_groups", []) if "age" in kg
                )
                print(
                    f"  [{idx}] path_regex: "
                    f"{rule.get('path_regex', '<none>')} "
                    f"({n_age} age group(s))"
                )
            if auto_yes:
                raise RuntimeError(
                    "Refusing to choose a creation rule non-interactively: "
                    "re-run with an explicit --secrets-rule-index."
                )
            choice = input(
                "Enter the creation rule index to add the new host key to: "
            ).strip()
            try:
                chosen = int(choice)
            except ValueError:
                raise ValueError(
                    f"Invalid rule index {choice!r}: must be an integer"
                )
            if not 0 <= chosen < len(creation_rules):
                raise ValueError(
                    f"Rule index {chosen} out of range "
                    f"(0..{len(creation_rules) - 1})"
                )
            target_groups = [
                group
                for idx, group in indexed_age_groups
                if idx == chosen
            ]
            if not target_groups:
                raise RuntimeError(
                    f"creation_rules[{chosen}] has no age key groups "
                    f"in {yaml_file}"
                )
        for age_group in target_groups:
            age_group["age"].append(replacement)

        print(f"Added secrets key for {target_host}")
    # Atomic write: write to a temp file in the same directory, then replace.
    fd, tmp_name = tempfile.mkstemp(
        dir=str(flake_path), prefix=".sops.yaml.", suffix=".tmp"
    )
    try:
        with os.fdopen(fd, "w") as f:
            yaml.dump(data, f)
        os.replace(tmp_name, yaml_file)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise

    subprocess.run(
        ["sops", "updatekeys", "-y", str(secrets_yaml)],
        cwd=flake_path,
        check=True,
        timeout=120,
    )

    # Secrets live in-tree, so commit them to the flake checkout. Pushing
    # is left to the user: `git push` also pushes unrelated commits.
    subprocess.run(
        ["git", "add", ".sops.yaml", "secrets.yaml"],
        cwd=flake_path,
        check=True,
        timeout=120,
    )
    subprocess.run(
        ["git", "commit", "-m", f"deploy: updated host {target_host}"],
        cwd=flake_path,
        check=True,
        timeout=120,
    )
    print("Committed updated secrets; run `git push` after deploying")


def get_age_key(host_ip: str, host_port: int, auto_yes: bool = False) -> str:
    keyscan_cmd = [
        "ssh-keyscan",
        "-p",
        str(host_port),
        "-t",
        "ed25519",
        host_ip,
    ]
    keyscan = subprocess.run(
        keyscan_cmd,
        text=True,
        capture_output=True,
        check=True,
        timeout=30,
    )
    if not keyscan.stdout.strip():
        raise RuntimeError(
            f"ssh-keyscan returned no keys for {host_ip}:{host_port}"
        )

    # Show the TOFU key and its fingerprint so the user can verify it.
    print(f"ssh-keyscan result for {host_ip}:{host_port}:")
    print(keyscan.stdout.strip())
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", suffix=".pub", delete=True
        ) as tf:
            tf.write(keyscan.stdout)
            tf.flush()
            fp = subprocess.run(
                ["ssh-keygen", "-lf", tf.name],
                text=True,
                capture_output=True,
                check=False,
                timeout=30,
            )
        if fp.stdout.strip():
            print(f"Key fingerprint(s):\n{fp.stdout.strip()}")
        else:
            print("WARNING: could not compute key fingerprint; raw key above.")
    except Exception as exc:  # noqa: BLE001 - fingerprint is best-effort
        print(f"WARNING: could not compute key fingerprint: {exc}")
    print(
        "WARNING: this host key is TOFU-unverified "
        "(trust-on-first-use). Verify the fingerprint out-of-band "
        "before proceeding, especially if you did not just reinstall "
        "this machine."
    )
    # Gate on explicit confirmation: the key below is about to be
    # granted secrets access via .sops.yaml.
    if not auto_yes:
        answer = input(
            "Trust this host key and grant it secrets access? [y/N]: "
        ).strip().lower()
        if answer not in ("y", "yes"):
            raise RuntimeError(
                f"Refusing to trust unverified host key for {host_ip}"
            )
    else:
        print("--yes given: trusting TOFU host key without confirmation")

    ssh_to_age = subprocess.run(
        ["ssh-to-age"],
        input=keyscan.stdout,
        text=True,
        capture_output=True,
        check=True,
        timeout=30,
    )
    keys = [
        line.strip()
        for line in ssh_to_age.stdout.splitlines()
        if line.strip().startswith("age1")
    ]
    if not keys:
        raise RuntimeError(f"No age key found for {host_ip}:{host_port}")
    return keys[0]


def clear_known_host_key(host_ip: str, host_port: int, auto_yes: bool = False):
    target = host_ip if host_port == 22 else f"[{host_ip}]:{host_port}"
    check = subprocess.run(
        ["ssh-keygen", "-F", target],
        text=True,
        capture_output=True,
        check=False,
        timeout=30,
    )
    old_entry = check.stdout.strip()
    if check.returncode != 0 or not old_entry:
        return
    print(f"WARNING: known_hosts already contains an entry for {target}:")
    print(old_entry)
    print(
        "The new host may legitimately have a different key (e.g. fresh "
        "install/reinstall), but a changed key can also indicate a "
        "man-in-the-middle attack. Do not remove the old entry unless "
        "you expected this change."
    )
    if not auto_yes:
        answer = input(
            f"Remove old known_hosts entry for {target}? [y/N]: "
        ).strip().lower()
        if answer not in ("y", "yes"):
            raise RuntimeError(
                f"Refusing to remove known_hosts entry for {target} "
                "without confirmation"
            )
    else:
        print(f"--yes given: removing old known_hosts entry for {target}")
    subprocess.run(
        ["ssh-keygen", "-R", target],
        text=True,
        capture_output=True,
        check=False,
        timeout=30,
    )


def ssh_env() -> dict[str, str]:
    # nixos-anywhere runs without the agent; deploy-py's own ssh calls use
    # the same environment so they authenticate the same way it does.
    env = os.environ.copy()
    env.pop("SSH_AUTH_SOCK", None)
    return env


def run_remote_script(
    ssh_host: str, ssh_port: int, script: str, capture: bool = False
) -> subprocess.CompletedProcess:
    """
    Runs a POSIX sh script on the target as the --target user.
    """
    return subprocess.run(
        [
            "ssh",
            "-T",
            "-p",
            str(ssh_port),
            "-o",
            "ConnectTimeout=30",
            # TOFU, as for nixos-anywhere: the host key was confirmed in
            # get_age_key() and --copy-host-keys keeps it after the reboot.
            "-o",
            "StrictHostKeyChecking=accept-new",
            ssh_host,
            "sh -s",
        ],
        input=script,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        env=ssh_env(),
        check=True,
    )


def as_root(script: str) -> str:
    """
    Wraps a script so it runs as root, via passwordless sudo unless the
    --target user already is root.
    """
    return (
        'if [ "$(id -u)" -eq 0 ]; then sh -s; else sudo -n sh -s; fi'
        " <<'DEPLOY_PY_ROOT'\n" + script + "DEPLOY_PY_ROOT\n"
    )


# Shared by the root parts of the Wi-Fi scripts below. They read the
# keyfiles only with awk, which prints nothing, so the PSKs never reach
# stdout/stderr and never leave the installer.
WIFI_SCRIPT_PRELUDE = r"""set -eu
umask 077
src=/etc/NetworkManager/system-connections
# A keyfile is a Wi-Fi profile if its [connection] section says
# type=wifi (or its long form, 802-11-wireless).
is_wifi() {
  awk '
    /^[ \t]*\[/ { s = $0; gsub(/[ \t]/, "", s); next }
    s == "[connection]" && /^[ \t]*type[ \t]*=/ {
      v = $0
      sub(/^[^=]*=[ \t]*/, "", v)
      sub(/[ \t\r]*$/, "", v)
      found = (v == "wifi" || v == "802-11-wireless")
      exit
    }
    END { exit !found }
  ' "$1"
}
"""

# Lists the installer's Wi-Fi connections by name. The installer check
# mirrors nixos-anywhere's get-facts.sh, which decides whether it kexecs;
# after a kexec the installer's connections would be gone. It runs as the
# --target user, so non-installer targets don't need passwordless sudo.
WIFI_LIST_SCRIPT = r"""set -eu
if ! { [ -f /etc/os-release ] &&
  grep -Eq 'ID(_LIKE)?="?nixos"?' /etc/os-release &&
  grep -Eq 'VARIANT_ID="?installer"?' /etc/os-release; }; then
  echo not-installer
  exit 0
fi
[ -d /etc/NetworkManager/system-connections ] || exit 0
""" + as_root(
    WIFI_SCRIPT_PRELUDE
    + r"""for f in "$src"/*.nmconnection; do
  [ -f "$f" ] && [ ! -L "$f" ] || continue
  if is_wifi "$f"; then
    name=${f##*/}
    printf 'wifi\t%s\n' "${name%.nmconnection}"
  fi
done
"""
)

# Copies the Wi-Fi connections into the installed system on /mnt, then
# does what nixos-anywhere's reboot phase does (nixosReboot in
# src/nixos-anywhere.sh). Connections the new system already has, or a
# connections directory managed by its configuration, are left alone.
WIFI_COPY_AND_REBOOT_SCRIPT = as_root(
    WIFI_SCRIPT_PRELUDE
    + r"""if [ ! -e /mnt/etc/NIXOS ]; then
  echo "/mnt does not hold the installed system" >&2
  exit 1
fi
nm=/mnt/etc/NetworkManager
dst=$nm/system-connections
if [ -L "$nm" ] || [ -L "$dst" ]; then
  echo "WARNING: ${dst#/mnt} is managed by the NixOS configuration;" \
    "not copying Wi-Fi connections" >&2
else
  for f in "$src"/*.nmconnection; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    is_wifi "$f" || continue
    name=${f##*/}
    if [ -e "$dst/$name" ]; then
      echo "Keeping the installed system's ${name%.nmconnection}"
      continue
    fi
    [ -d "$nm" ] || mkdir -m 0755 "$nm"
    [ -d "$dst" ] || mkdir -m 0700 "$dst"
    install -m 0600 -o root -g root -- "$f" "$dst/$name"
    echo "Copied Wi-Fi connection ${name%.nmconnection}"
  done
fi

set +e
if command -v zpool >/dev/null && [ "$(zpool list)" != "no pools available" ]; then
  # export the zfs pools so the new system can import them without force
  umount -Rv /mnt/
  swapoff -a
  zpool export -a || true
fi
nohup sh -c 'sleep 6 && reboot' </dev/null >/dev/null 2>&1 &
"""
)


def find_wifi_connections(ssh_host: str, ssh_port: int) -> list[str]:
    """
    Returns the names of the installer's saved Wi-Fi connections, or an
    empty list if there are none or the target is not a NixOS installer.
    """
    try:
        result = run_remote_script(
            ssh_host, ssh_port, WIFI_LIST_SCRIPT, capture=True
        )
    except subprocess.CalledProcessError as exc:
        raise RuntimeError(
            f"Could not list the Wi-Fi connections on {ssh_host} (this "
            "needs passwordless sudo); re-run with --no-copy-wifi to skip "
            "copying them"
        ) from exc
    lines = result.stdout.splitlines()
    if "not-installer" in lines:
        return []
    return [
        line.split("\t", 1)[1] for line in lines if line.startswith("wifi\t")
    ]


def copy_wifi_and_reboot(ssh_host: str, ssh_port: int):
    print("Copying Wi-Fi connections into the installed system")
    try:
        run_remote_script(ssh_host, ssh_port, WIFI_COPY_AND_REBOOT_SCRIPT)
    except subprocess.CalledProcessError as exc:
        raise RuntimeError(
            f"NixOS is installed on {ssh_host}, but copying the Wi-Fi "
            "connections failed, so it was not rebooted. Copy them into "
            "/mnt/etc/NetworkManager/system-connections and reboot, or "
            "reboot it as it is."
        ) from exc
    print(f"Rebooting {ssh_host}")


def deploy(
    flake_path: Path,
    flake_uri: str,
    ssh_host: str,
    ssh_port: int,
    build_remote: bool,
    copy_wifi: bool = False,
):
    """
    Runs nixos-anywhere with specified parameters
    """
    subprocess.run(
        ["nix", "flake", "archive", "--no-write-lock-file"],
        cwd=flake_path,
        check=True,
    )

    cmd = [
        "nix",
        "run",
        "github:nix-community/nixos-anywhere",
        "--",
        "--flake",
        f"{flake_uri}",
        "--copy-host-keys",
        "--target-host",
        ssh_host,
        "--ssh-option",
        # TOFU: accept and store a previously unseen host key, but still
        # reject a changed key for a known host. The candidate key was
        # fetched via ssh-keyscan and its fingerprint shown to the user
        # in get_age_key() above for out-of-band verification.
        "StrictHostKeyChecking=accept-new",
    ]
    if ssh_port != 22:
        cmd.extend(["--ssh-port", str(ssh_port)])
    if build_remote:
        cmd.extend(["--build-on", "remote"])
    if copy_wifi:
        # Stop before the reboot so the Wi-Fi connections can be copied on
        # the installer. kexec must stay listed: it is skipped on an
        # installer anyway, and without it nixos-anywhere logs in as root@
        # from the start instead of as the -T user.
        cmd.extend(["--phases", "kexec,disko,install"])

    print(f"Running: {' '.join(cmd)}\n")

    subprocess.run(cmd, env=ssh_env(), check=True)

    if copy_wifi:
        copy_wifi_and_reboot(ssh_host, ssh_port)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Deploy a NixOS host with nixos-anywhere, rotating "
        "its sops age key into the in-tree secrets "
        "(.sops.yaml/secrets.yaml)."
    )
    parser.add_argument(
        "--host",
        "-H",
        type=str,
        help="Host to deploy. Must be a nixosConfiguration in flake",
        required=True,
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
        "--target",
        "-T",
        type=str,
        help="Target SSH host in form <user>@<ip/hostname>",
        default="nixos@nixos",
    )
    parser.add_argument(
        "--port",
        "-p",
        type=int,
        help="Port to access ssh",
        default=22,
    )
    parser.add_argument(
        "--remote",
        "-R",
        action="store_true",
        help="build on remote",
    )
    parser.add_argument(
        "--yes",
        "-y",
        action="store_true",
        help="assume yes for interactive confirmations (non-interactive)",
    )
    parser.add_argument(
        "--secrets-rule-index",
        type=int,
        default=None,
        help="creation_rules index in .sops.yaml to add a new host key to",
    )
    parser.add_argument(
        "--no-copy-wifi",
        dest="copy_wifi",
        action="store_false",
        help="don't copy the installer's NetworkManager Wi-Fi connections "
        "into the installed system",
    )
    args = parser.parse_args()
    if args.flake is None:
        parser.error("--flake is required when NH_FLAKE is not set")
    if args.target.count("@") != 1:
        parser.error("--target must be in the form <user>@<ip/hostname>")
    _, target_host = args.target.split("@", 1)
    if not target_host:
        parser.error("--target must be in the form <user>@<ip/hostname>")

    clear_known_host_key(
        host_ip=target_host, host_port=args.port, auto_yes=args.yes
    )

    age_key = get_age_key(
        host_ip=target_host, host_port=args.port, auto_yes=args.yes
    )

    # Checked before the secrets are committed, so an ssh/sudo failure
    # here leaves the flake untouched.
    wifi_connections = (
        find_wifi_connections(ssh_host=args.target, ssh_port=args.port)
        if args.copy_wifi
        else []
    )
    if wifi_connections:
        print(
            f"Will copy {len(wifi_connections)} Wi-Fi connection(s) into "
            f"the installed system: {', '.join(wifi_connections)}"
        )

    update_secrets(
        host_age_key=age_key,
        target_host=args.host,
        flake_path=args.flake,
        rule_index=args.secrets_rule_index,
        auto_yes=args.yes,
    )
    deploy(
        flake_path=args.flake,
        flake_uri=f"{args.flake}#{args.host}",
        ssh_host=args.target,
        ssh_port=args.port,
        build_remote=args.remote,
        copy_wifi=bool(wifi_connections),
    )
