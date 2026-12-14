import subprocess
import os
from pathlib import Path

# make late dnf_cli import survive python upgrade:
# fedora-44-xfce:err:   File "/run/qubes-update/agent/source/dnf/dnf_cli.py", line 26, in <module>
# fedora-44-xfce:err:     import random
# fedora-44-xfce:err:   File "/usr/lib64/python3.14/random.py", line 63, in <module>
# fedora-44-xfce:err:     import _random
# fedora-44-xfce:err: ImportError: internal Python C API version mismatch: module _random compiled with 3.14.7; runtime version is 3.14.6
import random

UPDATE_REPO_URL = "@REPO_URL@"
UPDATE_REPO_KEY = """@REPO_KEY@"""
UPDATE_REPO_DEVEL = "@REPO_DEVEL@"
ENABLE_TESTING = True
QUBES_VER = "@QUBES_VER@"
WHONIX_REPO = "@WHONIX_REPO@"
# Arch Linux upstream repositories to enable in addition to the stable ones:
# empty - stable only, "testing" - [*-testing], "staging" - [*-staging] and
# [*-testing] (staging requires testing to be enabled too)
ARCHLINUX_REPO = "@ARCHLINUX_REPO@"


def enable_archlinux_upstream_repos(level):
    repos = []
    if level == "staging":
        repos += ["core-staging", "extra-staging"]
    repos += ["core-testing", "extra-testing"]
    with open("/etc/pacman.conf") as f:
        lines = f.readlines()
    present = {line.strip() for line in lines}
    new_repos = "".join(
        f"[{repo}]\nInclude = /etc/pacman.d/mirrorlist\n\n"
        for repo in repos if f"[{repo}]" not in present)
    if not new_repos:
        return
    # those repositories need to be listed before the stable ones to take
    # precedence, and staging needs to be listed before testing
    anchors = ("[core-testing]", "[extra-testing]", "[core]")
    idx = next(i for i, line in enumerate(lines) if line.strip() in anchors)
    lines.insert(idx, new_repos)
    with open("/etc/pacman.conf", "w") as f:
        f.writelines(lines)


def atestrepo(os_data, log, **kwargs):
    if os.path.exists("/usr/share/whonix/marker"):
        # Whonix randomizes time, sometimes setting it in the future, which breaks
        # at least Debian fasttrack
        subprocess.call(["date", "-s", "+5min"])

    if os_data["os_family"] == "Debian":
        with open('/etc/apt/sources.list.d/qubes-testing.list', 'w') as f:
            if ENABLE_TESTING:
                keyring = "/usr/share/keyrings/qubes-archive-keyring.gpg"
                if QUBES_VER == "devel":
                    keyring = "/usr/share/keyrings/qubes-devel-debian.pgp"
                f.write(f"deb [arch=amd64 signed-by={keyring}] https://deb.qubes-os.org/r{QUBES_VER}/vm {os_data['codename']}-testing main\n")
            if UPDATE_REPO_URL:
                f.write(f"deb [arch=amd64 signed-by=/usr/share/keyrings/test.asc] {UPDATE_REPO_URL}/vm {os_data['codename']} main\n")
                with open("/usr/share/keyrings/test.asc", "w") as key_f:
                    key_f.write(UPDATE_REPO_KEY)
        if UPDATE_REPO_DEVEL == "1":
            subprocess.check_call(["apt-get", "update"])
            subprocess.check_call(["apt-get", "install", "-y", "qubes-repo-devel"])
    elif os_data["os_family"] == "RedHat":
        with open('/etc/yum.repos.d/qubes-testing.repo', 'w') as f:
            if ENABLE_TESTING:
                f.write("[qubes-testing]\n")
                f.write("name=qubes testing\n")
                f.write(f"baseurl=https://yum.qubes-os.org/r{QUBES_VER}/current-testing/vm/fc$releasever\n")
                f.write(f"gpgkey = file:///etc/pki/rpm-gpg/RPM-GPG-KEY-qubes-{QUBES_VER}-primary\n")
                f.write("gpgcheck = 1\n")
                f.write("repo_gpgcheck = 1\n")
            if UPDATE_REPO_URL:
                f.write("[test-repo]\n")
                f.write("name=test repo\n")
                f.write(f"baseurl={UPDATE_REPO_URL}/vm/fc$releasever\n")
                f.write(f"gpgkey = file:///etc/pki/rpm-gpg/RPM-GPG-KEY-test\n")
                f.write("gpgcheck = 1\n")
                f.write("repo_gpgcheck = 1\n")
                with open("/etc/pki/rpm-gpg/RPM-GPG-KEY-test", "w") as key_f:
                    key_f.write(UPDATE_REPO_KEY)
        if UPDATE_REPO_DEVEL == "1":
            subprocess.check_call(["dnf", "install", "-y", "qubes-repo-devel"])
    elif os_data["os_family"] == "ArchLinux":
        with open('/etc/pacman.d/80-qubes-testing.conf', 'w') as f:
            if UPDATE_REPO_URL:
                f.write("[qubes-test]\n")
                f.write(f"Server = {UPDATE_REPO_URL}/vm/archlinux/pkgs\n")
                with open("/usr/share/pacman/keyrings/qubes-test.gpg", "w") as fk:
                    fk.write(UPDATE_REPO_KEY)
                list_output = subprocess.check_output([
                    "gpg", "--show-keys", "--with-colons", "--with-fingerprint",
                    "/usr/share/pacman/keyrings/qubes-test.gpg"
                ]).decode()
                key_fpr = [l for l in list_output.splitlines() if l.startswith("fpr:")][0].split(":")[9]
                with open("/usr/share/pacman/keyrings/qubes-test-trusted", "w") as fk:
                    fk.write(key_fpr + ":4:\n")
                with open("/usr/share/pacman/keyrings/qubes-test-revoked", "w") as fk:
                    pass
                if not os.listdir('/etc/pacman.d/gnupg/private-keys-v1.d'):
                    subprocess.run(["pacman-key", "--init"], check=True)
                    subprocess.run(["pacman-key", "--populate"], check=True)
                else:
                    subprocess.run(["pacman-key", "--populate", "qubes-test"], check=True)
            # qubes-repo-devel provides both [qubes-devel-current-testing]
            # and its signing key for templates based on a stable release.
            if ENABLE_TESTING and QUBES_VER != "devel":
                f.write(f"[qubes-r{QUBES_VER}-current-testing]\n")
                f.write(f"Server = https://archlinux.qubes-os.org/r{QUBES_VER}/current-testing/vm/archlinux/pkgs\n")
        if ARCHLINUX_REPO in ("testing", "staging"):
            enable_archlinux_upstream_repos(ARCHLINUX_REPO)
        if UPDATE_REPO_DEVEL == "1" or (ENABLE_TESTING and QUBES_VER == "devel"):
            subprocess.check_call(["pacman", "--noconfirm", "-Sy", "qubes-repo-devel"])
    if Path('/usr/share/whonix/marker').exists():
        subprocess.check_call([
            "repository-dist",
            "--enable",
            "--repository", 
            WHONIX_REPO])
