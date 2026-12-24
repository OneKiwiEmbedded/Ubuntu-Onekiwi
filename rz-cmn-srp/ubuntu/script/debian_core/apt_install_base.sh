#!/bin/bash
# Runs in the Debian chroot: install the packages of the minimal image (no GUI).
set -e
export LC_ALL=C DEBIAN_FRONTEND=noninteractive

PACKAGES=(
	# system
	systemd systemd-sysv systemd-timesyncd systemd-resolved udev dbus libpam-systemd kmod sudo tzdata
	bash-completion nano vim-tiny less tree htop procps psmisc lrzsz
	# network (Ethernet)
	openssh-server iproute2 iputils-ping net-tools ethtool curl wget ca-certificates
	# storage and buses
	fdisk parted e2fsprogs dosfstools mmc-utils usbutils pciutils i2c-tools spi-tools can-utils gpiod memtester
	# DRP-AI runtime dependencies, setcap is used by install_renesas_library.sh
	libstdc++6 libgomp1 libcap2-bin python3
	# USB camera and ISP camera
	v4l-utils gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good
)

apt-get update
apt-get -y upgrade
# One single install: systemd-resolved replaces /etc/resolv.conf, so nothing may
# be downloaded after it.
apt-get install -y --no-install-recommends "${PACKAGES[@]}"

systemctl enable systemd-networkd systemd-resolved systemd-timesyncd ssh
# Do not delay the boot when no cable is plugged in
systemctl disable systemd-networkd-wait-online.service
systemctl set-default multi-user.target
