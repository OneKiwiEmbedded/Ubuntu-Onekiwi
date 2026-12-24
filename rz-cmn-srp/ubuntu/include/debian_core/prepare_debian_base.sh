#!/bin/bash
# --------------------------------------------------------------------------#
# Description:
# Create the Debian arm64 base system in ./rootfs with debootstrap.
# --------------------------------------------------------------------------#

# Refuse to continue when an interrupted build left /dev, /proc or /sys mounted
# in ./rootfs: "rm -rf rootfs" would then delete the /dev nodes of the host.
check_rootfs_not_mounted() {
	local dir
	dir="$(pwd -P)/rootfs"
	if grep -q " ${dir}/" /proc/mounts; then
		log_error "./rootfs still has mounts from an interrupted build:"
		grep " ${dir}/" /proc/mounts | awk '{print "  sudo umount " $2}' | sort -r
		log_error "Unmount them first, then build again."
		return 1
	fi
	return 0
}

# Download the Debian archive keys (Ubuntu hosts may only have older keys)
# and check the package against the checksum in config.ini.
download_debian_keyring() {
	DEBIAN_KEYRING="${WORK_DIR}/debian-keyring/usr/share/keyrings/debian-archive-keyring.gpg"
	local deb="${WORK_DIR}/debian-archive-keyring.deb"

	rm -rf "${WORK_DIR}/debian-keyring" "$deb"
	wget -q -O "$deb" "$DEBIAN_KEYRING_URL" || { echo "Failed to download $DEBIAN_KEYRING_URL"; return 1; }
	echo "${DEBIAN_KEYRING_SHA256}  ${deb}" | sha256sum -c - || {
		echo "Checksum of debian-archive-keyring does not match config.ini"
		return 1
	}
	dpkg-deb -x "$deb" "${WORK_DIR}/debian-keyring" || return 1
	rm -f "$deb"
	[ -s "$DEBIAN_KEYRING" ] || { echo "$DEBIAN_KEYRING not found"; return 1; }
}

debian_base_prepare() {
	# qemu-user-static + binfmt, same as the Ubuntu images
	install_qemu || return 1
	apt-get install -y debootstrap wget || return 1
	download_debian_keyring || return 1

	# Older debootstrap versions have no script named after the suite
	local suite_script=""
	[ -e "/usr/share/debootstrap/scripts/${DEBIAN_SUITE}" ] || suite_script="/usr/share/debootstrap/scripts/sid"

	echo "debootstrap ${DEBIAN_SUITE} arm64 from ${DEBIAN_MIRROR}..."
	debootstrap --arch=arm64 --foreign --variant=minbase \
		--keyring="$DEBIAN_KEYRING" --include=ca-certificates \
		"$DEBIAN_SUITE" rootfs "$DEBIAN_MIRROR" $suite_script || { echo "debootstrap (first stage) failed"; return 1; }

	cp /usr/bin/qemu-aarch64-static rootfs/usr/bin/ || return 1

	if ! LC_ALL=C DEBIAN_FRONTEND=noninteractive chroot rootfs /debootstrap/debootstrap --second-stage; then
		echo "debootstrap (second stage) failed, last lines of its log:"
		tail -n 30 rootfs/debootstrap/debootstrap.log
		return 1
	fi

	# The second stage may leave these mounted
	local m
	for m in proc sys; do
		if mountpoint -q "rootfs/$m"; then
			umount "rootfs/$m" || return 1
		fi
	done

	rm -rf "${WORK_DIR}/debian-keyring"
	return 0
}
