dom0-packages:
  pkg.installed:
    - pkgs:
      - iucode-tool
      - rpm-sign
      - rpm-build
      - xdotool
      - haveged
      - grub2-xen
      - grub2-xen-pvh
      - qubes-usb-proxy-dom0
      - qubes-split-ssh-dom0
      - syslinux
      - genisoimage
      - grub2-pc-modules
      - grub2-efi-x64-modules
      # for mkefiboot
      - lorax
      - pulseaudio-utils
      - btrfs-progs
      - python3-nose2
      - python3-pytest
{% if grains['osrelease'] not in ('4.0', '4.1', '4.2', '4.3') %}
      - python3-pytest-asyncio
{% endif %}
      - python3-objgraph
{% if grains['osrelease'] != '4.2' %}
      - python3-deepmerge
{% endif %}
      - python3-numpy
      - python3-matplotlib
      - open-sans-fonts
      - patch
      - qubes-video-companion-dom0
      - split-gpg2-dom0
      - fio
      - openssh-server
{% if grains['osrelease'] != '4.1' %}
      - xinput
{% endif %}
      - openssl
{% if salt['pillar.get']('update:aem', '') %}
      - anti-evil-maid
{% endif %}

haveged:
  service.running:
    - enable: True
