import os
import subprocess
import time
import fcntl

def get_packages(dist, version):
    packages = [
        "ethtool",
        "createrepo_c" if dist != "Debian" else "createrepo-c",
        "dnsmasq",
        "python3-pip" if dist != "ArchLinux" else "python-pip",
        "python3-uinput",
        "qubes-gpg-split-tests",
        "split-gpg2-tests",
        "xdotool",
        "gcc",
        "pulseaudio-utils" if dist != "ArchLinux" else "libpulse",
        "git",
        "alsa-utils",
        "qubes-input-proxy-sender" if dist != "ArchLinux" else "qubes-input-proxy",
        "qubes-usb-proxy",
        "qubes-split-ssh",
        "usbutils",
        "qubes-core-admin-client",
        "qubes-audio-daemon",
        "qubes-video-companion",
        "fio",
        "PackageKit" if dist == "RedHat" else "packagekit",
        "xclip",
        "thunderbird",
        "evolution",
        "glx-utils" if dist == "RedHat" else "mesa-utils",
    ]
    if dist == "RedHat":
        packages += [
            "redhat-rpm-config",
            "python3-devel", # TODO: CentOS: python38-devel, python36-devel
            "nmap-ncat",
            "pipewire-utils",
        ]
    if dist == "ArchLinux":
        packages += ("qubes-vm-dom0-updates",)
        packages += ("pipewire-audio",)  # pipewire-utils on Fedora
        # FIXME: include in default template
        packages += ("qubes-vm-thunar",)
        packages.remove("qubes-gpg-split-tests") # not a separate package
        packages.remove("split-gpg2-tests") # not a separate package
        #packages.remove("qubes-core-admin-client") # not packaged yet
        packages.remove("python3-uinput") # removed?
    return packages

def zsystemtests(os_data, log, **kwargs):
    pkgs = get_packages(os_data["os_family"], None)
    environ = os.environ.copy()
    environ['DEBIAN_FRONTEND'] = 'noninteractive'
    if os_data["os_family"] == "Debian":
        for _ in range(5):
            try:
                if os.path.exists("/var/lib/apt/lists/lock"):
                    with open("/var/lib/apt/lists/lock", "rb+") as lock_f:
                        fcntl.lockf(lock_f.fileno(), fcntl.LOCK_EX)
                subprocess.check_call(["apt-get", "update"],
                                      stdin=subprocess.DEVNULL,
                                      env=environ)
                break
            except subprocess.CalledProcessError as e:
                if e.returncode != 100:
                    raise
                time.sleep(5)
        else:
            raise Exception("Failed to 'apt-get update'")
        subprocess.check_call(["apt-get", "-y", "install"] + pkgs,
                              stdin=subprocess.DEVNULL,
                              env=environ)
    elif os_data["os_family"] == "RedHat":
        subprocess.check_call(["dnf", "-y", "install"] + pkgs,
                              stdin=subprocess.DEVNULL,
                              env=environ)
    elif os_data["os_family"] == "ArchLinux":
        subprocess.check_call(["pacman", "--noconfirm", "-Syu"] + pkgs,
                              stdin=subprocess.DEVNULL,
                              env=environ)
    elif os_data["os_family"] == "Guix":
        with open("/etc/config.scm") as f:
            config = f.read().splitlines()
        minimal = any("variant 'minimal" in line for line in config)
        # place where to add modules
        modules_index = [index for index, line in enumerate(config)
                         if "use-modules" in line][0]

        packages = "dnsmasq xdotool usbutils gcc pulseaudio"
        modules = [
            "(gnu packages dns)",
            "(gnu packages xdisorg)",
            "(gnu packages linux)",
            "(gnu packages gcc)",
            "(gnu packages pulseaudio)",
        ]
        if not minimal:
            packages += " icecat"
            modules += ["(gnu packages gnuzilla)"]

        # deduplicate already included
        modules = [mod for mod in modules
                   if mod not in config[modules_index]]
        config[modules_index] = (
            config[modules_index][:-1] + f" {' '.join(modules)})"
        )
        if "qubes-operating-system" in config[-1]:
            # first time
            config[-1] = f"(define %qubes-os {config[-1]})"
            config.extend([
                "(operating-system",
                "  (inherit %qubes-os)",
                f"  (packages (append (list {packages})",
                "                    (operating-system-packages %qubes-os)))",
                ")"
            ])
        else:
            # already edited, find packages line
            packages_index = [index for index, line in enumerate(config)
                             if "packages (append" in line][0]
            config[packages_index] = f"  (packages (append (list {packages})"
        with open("/etc/config.scm", "w") as f:
            f.write("\n".join(config) + "\n")
    else:
        assert False

    # workaround for https://github.com/QubesOS/qubes-issues/issues/9581
    try:
        with open("/etc/udev/rules.d/99-network-workaround.rules", "w") as f:
            f.write('SUBSYSTEM=="net", DRIVERS=="e1000e", RUN+="/usr/bin/ethtool -K $name sg off"\n')
    except OSError as e:
        log.error(str(e))
        # pass

    setup_dist_dir = "/usr/share/setup-dist/status-files"
    if os.path.exists(setup_dist_dir):
        with open(setup_dist_dir + "/setup-dist.skip", "w"):
            pass
    if os.path.exists("/etc/systemcheck.d/30_default.conf"):
        with open("/etc/systemcheck.d/50_tests.conf", "w") as f:
            f.write('systemcheck_unwanted_package="$(echo "$systemcheck_unwanted_package" | sed \'s/ python3-pip //g\')"\n')
            for pattern in (
                "kernel: RETBleed: WARNING:",
                # Apr 15 19:13:11 host dovecot[1284]: master: Warning: Time moved forwards by 3394423.774836 seconds - adjusting timeouts.
                "dovecot.*Time moved",
                # test-only, actual issues
                "augenrules.*failure 1",
                "auditd.*: Error receiving audit netlink packet",
                # Mar 14 05:36:03 host systemd-fsck[377]: Ignoring error.
                "systemd-fsck.* Ignoring error.",
                # Mar 14 05:36:03 host systemd-fsck[377]: fsck failed with exit status 8.
                # https://github.com/QubesOS/qubes-issues/issues/9840
                "fsck failed with exit status 8",
                "Failed to read /qubes-netvm-gateway6",
                "'qubesdb-read /qubes-netvm-gateway6' failed",
                "Direct firmware load for regulatory.db failed",
                "Failed to read /qubes-ip6",
                "'qubesdb-read /qubes-ip6' or 'qubesdb-read /qubes-gateway6' failed",
                # Nov 05 16:03:11 host memlockd[927]: Mapped file /lib/x86_64-linux-gnu/libgpg-error.so.0
                "memlockd.*libgpg-error.so.0",
                "qubes.VMShell",
                # Mar 12 04:59:24 host pulseaudio[1050]: Failed to load authentication key '/home/sysmaint/.pulse-cookie': No such file or directory
                # normally pulseaudio is not installed at all, it appears here
                # only because of extra test-related packages
                "pulseaudio",
                # May 21 13:57:01 host kernel: Failed to set sysctl parameter 'vm.mem_profiling=1': parameter not found
                "vm.mem_profiling=1",
                # Jun 17 21:35:07 host qrexec-client-vm[1227]: Error reading from stdin: Kind(UnexpectedEof)
                "Error reading from stdin: Kind\\(UnexpectedEof\\)",
                # Nov 06 20:07:48 host xsession-errors[1039]: tail: '/home/user/.xsession-errors' has appeared;  following new file
                "xsession-errors",
            ):
                f.write(f'journal_ignore_pattern_add "{pattern}" 2>/dev/null || journal_ignore_patterns_list+=( "{pattern}" )\n')
            # having updates available isn't really a reason to fail a test
            f.write('systemcheck_skip_functions+=" check_operating_system "\n')

    try:
        subprocess.call(["systemctl", "disable", "dnsmasq"],
                        stdin=subprocess.DEVNULL)
        # Dovecot quite often stalls VM shutdown. Since it's used only for
        # split-gpg tests (which will start it manually anyway), disable it by
        # default.
        subprocess.call(["systemctl", "disable", "dovecot"],
                        stdin=subprocess.DEVNULL)
    except FileNotFoundError:
        pass
