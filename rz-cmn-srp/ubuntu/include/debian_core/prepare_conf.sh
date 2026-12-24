#!/bin/bash
# --------------------------------------------------------------------------#
# Description:
# Configuration files of the Debian rootfs.
# --------------------------------------------------------------------------#

source "${SCRIPT_DIR}/include/common/prepare_env.sh"

# Before apt runs in the chroot
debian_set_config() {
	# DNS for apt, replaced by systemd-resolved in debian_set_config_final
	rm -f rootfs/etc/resolv.conf
	cp -L /etc/resolv.conf rootfs/etc/resolv.conf || return 1

	rm -f rootfs/etc/apt/sources.list
	cat > rootfs/etc/apt/sources.list.d/debian.sources <<EOF || return 1
Types: deb
URIs: ${DEBIAN_MIRROR}
Suites: ${DEBIAN_SUITE} ${DEBIAN_SUITE}-updates
Components: main contrib non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: http://security.debian.org/debian-security
Suites: ${DEBIAN_SUITE}-security
Components: main contrib non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF

	echo "${MACHINE}" > rootfs/etc/hostname
	printf '127.0.0.1\tlocalhost\n127.0.1.1\t%s\n::1\tlocalhost ip6-localhost ip6-loopback\n' "${MACHINE}" > rootfs/etc/hosts

	# Settings of config.ini needed by the scripts in the chroot
	mkdir -p rootfs/script
	{
		printf 'USERNAME=%q\n' "$USERNAME"
		printf 'PASSWORD=%q\n' "$PASSWORD"
		printf 'SSH_NO_PASS_LOGIN=%q\n' "$SSH_NO_PASS_LOGIN"
	} > rootfs/script/debian.env

	# Do not start services in the chroot
	printf '#!/bin/sh\nexit 101\n' > rootfs/usr/sbin/policy-rc.d
	chmod 755 rootfs/usr/sbin/policy-rc.d
}

# After all packages and board files are installed
debian_set_config_final() {
	copy_file_conf "debian_core" "10-ethernet.network" "rootfs/etc/systemd/network" "644" || return 1
	copy_file_conf "debian_core" "10-onekiwi-hostkeys.conf" "rootfs/etc/systemd/system/ssh.service.d" "644" || return 1

	if [ "$SSH_NO_PASS_LOGIN" -eq 1 ]; then
		copy_file_conf "debian_core" "10-onekiwi-login.conf" "rootfs/etc/ssh/sshd_config.d" "644" || return 1
	fi

	if [ -n "$TIME_ZONE" ] && [ -e "rootfs/usr/share/zoneinfo/${TIME_ZONE}" ]; then
		ln -sf "/usr/share/zoneinfo/${TIME_ZONE}" rootfs/etc/localtime
	fi

	# Every board must create its own SSH host keys and machine-id
	rm -f rootfs/etc/ssh/ssh_host_*
	: > rootfs/etc/machine-id
	# systemd takes the ID from this file when /etc/machine-id is empty
	rm -f rootfs/var/lib/dbus/machine-id

	rm -f rootfs/etc/resolv.conf
	ln -s ../run/systemd/resolve/stub-resolv.conf rootfs/etc/resolv.conf

	rm -rf rootfs/script rootfs/usr/sbin/policy-rc.d rootfs/usr/bin/qemu-aarch64-static
	chmod 1777 rootfs/tmp
	return 0
}
