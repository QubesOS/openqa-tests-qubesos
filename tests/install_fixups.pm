# The Qubes OS Project, https://www.qubes-os.org/
#
# Copyright (C) 2018 Marek Marczykowski-Górecki <marmarek@invisiblethingslab.com>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

use base "basetest";
use strict;
use testapi;
use serial_terminal qw(add_serial_console select_root_console);

sub run {
    my ($self) = @_;

    if (check_var('SKIP_INSTALL', '1')) {
        return;
    }

    select_root_console();
    type_string "chroot /mnt/sysimage\n";
    # command echo
    wait_serial("chroot");
    # prompt
    wait_serial("root");
    if (check_var("BACKEND", "qemu")) {
        # include only absolutely necessary files to make the archive small, to be typed
        open EXTRA_TARBALL, "tar cz -C " . testapi::get_required_var('CASEDIR') .
            " extra-files/qubesteststub/__init__.py extra-files/setup.py" .
            "|base64 -w 0|" or die "failed to create tarball";
        my $tarball = do { local $/; <EXTRA_TARBALL> };
        close(EXTRA_TARBALL);
        type_string("tarball='$tarball'\n");
        assert_script_run('echo "$tarball" | base64 -d | tar xz -C /root');
        assert_script_run("cd /root/extra-files");
        assert_script_run("python3 ./setup.py install");
    }
    assert_script_run("echo '$testapi::password' | passwd --stdin root");
    assert_script_run("sed -i -e 's/^rootpw.*/rootpw --plaintext $testapi::password/' /root/anaconda-ks.cfg");
    script_run("gpasswd -a $testapi::username \$(stat -c %G /dev/$testapi::serialdev)");
    if (check_var('BACKEND', 'qemu')) {
        assert_script_run("systemctl enable serial-getty\@hvc1.service");
    }
    assert_script_run("echo 'KERNEL==\"hvc*|ttyS*\", GROUP=\"qubes\", MODE=\"0660\"' > /etc/udev/rules.d/90-openqa.rules");
    if (check_var('BACKEND', 'generalhw') and get_var('PARTITIONING', 'default') eq 'default') {
        # increase the pool to fit more snapshots; vm-pool is large enough already
        assert_script_run("lvextend -L 40g qubes_dom0/root-pool");
    }
    # maybe fix for #10236 ?
    assert_script_run("systemctl disable systemd-homed");
    type_string "exit\n";
    # command echo
    wait_serial("exit");
    # prompt
    wait_serial("root");
    # when changing here, update release_upgrade.pm too
    my $extra_xen_opts = 'loglvl=all guest_loglvl=all';
    if (check_var("BACKEND", "qemu")) {
        $extra_xen_opts .= ' spec-ctrl=no';
    }
    my $serial_console = "com1";
    if (check_var("MACHINE", "hw7")) {
        # not really AMT, but LPSS on PCI bus 0
        $extra_xen_opts .= ' com1=115200,8n1,amt';
    } elsif (check_var("MACHINE", "hw1")) {
        $extra_xen_opts .= ' com1=115200,8n1,pci,msi,04:00.0';
    } elsif (check_var("MACHINE", "hw2")) {
        $extra_xen_opts .= ' com1=115200,8n1';
    } elsif (check_var("MACHINE", "hw8")) {
        $extra_xen_opts .= ' dbgp=xhci@pci00:14.0,share=yes';
        $serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw9")) {
        $extra_xen_opts .= ' com1=115200,8n1';
    } elsif (check_var("MACHINE", "hw11")) {
        $extra_xen_opts .= ' com1=115200,8n1,pci';
    } elsif (check_var("MACHINE", "hw12")) {
        $extra_xen_opts .= ' dbgp=xhci@pcic1:00.3,share=yes';
        $serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw13")) {
        $extra_xen_opts .= ' com1=115200,8n1';
    } elsif (check_var("MACHINE", "hw15")) {
        $extra_xen_opts .= ' dbgp=xhci@pci00:14.0,share=yes';
        $serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw16")) {
        # not really AMT, but LPSS on PCI bus 0
        $extra_xen_opts .= ' com1=115200,8n1,amt';
    } elsif (check_var("MACHINE", "hw17")) {
        $extra_xen_opts .= ' com1=115200,8n1,pci';
        #$extra_xen_opts .= ' dbgp=xhci@pci00:14.0,share=yes';
        #$serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw18")) {
        $extra_xen_opts .= ' dbgp=xhci@pci00:14.0,share=yes';
        $serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw19")) {
        $extra_xen_opts .= ' dbgp=xhci@pci00:14.0,share=yes';
        $serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw20")) {
        $extra_xen_opts .= ' dbgp=xhci@pci00:14.0,share=yes';
        $serial_console = "xhci";
    } elsif (check_var("MACHINE", "hw21")) {
        $extra_xen_opts .= ' com2=115200,8n1,pci,msi';
        $serial_console = "com2";
    } elsif (check_var("MACHINE", "hw22")) {
        $extra_xen_opts .= ' com1=115200,8n1';
        $serial_console = "com1";
    } elsif (check_var("MACHINE", "hw23")) {
        # not really AMT, but LPSS on PCI bus 0
        $extra_xen_opts .= ' com1=115200,8n1,amt';
    } elsif (check_var("MACHINE", "hw24")) {
        # not really AMT, but LPSS on PCI bus 0
        $extra_xen_opts .= ' com1=115200,8n1,amt';
    }
    $extra_xen_opts .= ' noreboot sync_console';
    script_run "sed -i -e 's/console=none/console=vga,$serial_console $extra_xen_opts/' /mnt/sysimage/boot/grub2/grub.cfg";
    script_run "sed -i -e 's/console=none/console=vga,$serial_console $extra_xen_opts/' /mnt/sysimage/boot/efi/EFI/qubes/grub.cfg";
    script_run "sed -i -e 's:\\\${xen_rm_opts}::' /mnt/sysimage/boot/efi/EFI/qubes/grub.cfg";
    my $xen_cfg = '/mnt/sysimage/boot/efi/EFI/qubes/xen.cfg';
    if (!script_run("grep console= $xen_cfg")) {
        script_run "sed -i -e 's/console=none/console=vga,$serial_console $extra_xen_opts/' $xen_cfg";
    } else {
        script_run "sed -i -e 's/^options=/options=console=vga,$serial_console $extra_xen_opts /' $xen_cfg";
    }
    script_run "sed -i -e 's/console=none/console=vga,$serial_console $extra_xen_opts/' /mnt/sysimage/etc/default/grub";

    if (get_var('VERSION') eq '4.0') {
        # need to use explicit UUID to override (empty) options from /etc/crypttab,
        # rd.luks.options=discard works only for disks not mentioned in
        # /etc/crypttab; see systemd-cryptsetup-generator(8)
        my $sed_enable_discard = 'sed -i -e \'s:uuid=luks-\([^ ]*\) :\0rd.luks.options=\1=discard :g\'';
        script_run "$sed_enable_discard $xen_cfg";
        script_run "$sed_enable_discard /mnt/sysimage/boot/grub2/grub.cfg";
        script_run "$sed_enable_discard /mnt/sysimage/boot/efi/EFI/qubes/grub.cfg";
        script_run "$sed_enable_discard /mnt/sysimage/etc/default/grub";
    }

    # allow USB tablet, not only mouse
    my $policy_path = "/etc/qubes/policy.d/30-openqa.policy";
    #script_run "echo 'qubes.InputKeyboard * sys-usb dom0 allow' > /mnt/sysimage$policy_path";
    #script_run "echo 'qubes.InputMouse * sys-usb dom0 allow' >> /mnt/sysimage$policy_path";
    if (!check_var('HID', 'PS2')) {
        script_run "echo 'qubes.InputTablet * sys-usb dom0 allow' >> /mnt/sysimage$policy_path";
        script_run "echo 'qubes.InputTablet * sys-net dom0 allow' >> /mnt/sysimage$policy_path";
    }

    # simulate qvm.sys-usb-prioritize-autostart, even if USB keyboard is not enabled
    if (check_var("BACKEND", "qemu")) {
        my $dropin_dir = '/mnt/sysimage/etc/systemd/system/qubes-vm@sys-usb.service.d';
        assert_script_run "mkdir -p $dropin_dir";
        assert_script_run "printf '[Unit]\\nBefore=systemd-user-sessions.service\\n' > $dropin_dir/50_autostart-openqa.conf";
    }

    # when changing here, update release_upgrade.pm too
    my $sed_enable_dom0_console_log = 'sed -i -e \'s:quiet:console=hvc0 console=tty0:g\'';
    if (check_var("BACKEND", "qemu")) {
        $sed_enable_dom0_console_log = 'sed -i -e \'s:quiet:console=hvc0 console=tty0 qubes.enable_insecure_pv_passthrough:g\'';
    }
    script_run "$sed_enable_dom0_console_log $xen_cfg";
    script_run "$sed_enable_dom0_console_log /mnt/sysimage/boot/grub2/grub.cfg";
    script_run "$sed_enable_dom0_console_log /mnt/sysimage/boot/efi/EFI/qubes/grub.cfg";
    script_run "$sed_enable_dom0_console_log /mnt/sysimage/etc/default/grub";

    # log resulting bootloader configuration
    script_run "cat /mnt/sysimage/etc/default/grub $xen_cfg";
    script_run "cat /mnt/sysimage/boot/grub2/grub.cfg /mnt/sysimage/boot/efi/EFI/qubes/grub.cfg";

    if (open(my $fh, '<', 'kexec_rollback.txt')) {
        # restore kexec_rollback.txt saved before wiping the disk
        my $rollback = <$fh>;
        close($fh);
        chomp($rollback);
        script_run "echo '$rollback' > /mnt/sysimage/boot/kexec_rollback.txt";
    }

    if (open(my $fh, '<', 'kexec_hotp_counter')) {
        # restore kexec_rollback.txt saved before wiping the disk
        my $rollback = <$fh>;
        close($fh);
        chomp($rollback);
        script_run "echo '$rollback' > /mnt/sysimage/boot/kexec_hotp_counter";
    }

    # log kickstart file
    script_run "cat /mnt/sysimage/root/anaconda-ks.cfg";

    # log efi boot order
    script_run "efibootmgr -v";

    script_run "tail -n 30 /tmp/ks-*.log";

    # improve logging
    script_run "echo 'XENCONSOLED_ARGS=--timestamp=all' >> /mnt/sysimage/etc/sysconfig/xencommons";

    script_run("sha256sum /mnt/sysimage/var/lib/qubes/template-packages/*.rpm", timeout => 120);
    script_run("chroot /mnt/sysimage sh -c 'rpm -Kv /var/lib/qubes/template-packages/*.rpm'", timeout => 120);

    # some more debug logs
    script_run "cryptsetup luksDump /dev/nvme0n1p3";
    script_run "cat /tmp/storage.log";

    type_string "sync\n";
    select_console('installation');
    if (check_var("MACHINE", "hw3") || check_var("MACHINE", "hw19")) {
        eject_cd;
    }
    #power 'reset';
    assert_and_click 'installer-install-done-reboot';
    reset_consoles();
}

sub test_flags {
    # without anything - rollback to 'lastgood' snapshot if failed
    # 'fatal' - whole test suite is in danger if this fails
    # 'milestone' - after this test succeeds, update 'lastgood'
    # 'important' - if this fails, set the overall state to 'fail'
    return { important => 1 };
}

1;
# vim: set sw=4 et ts=4:
