#!/bin/bash
# --------------------------------------------------------------------------#
# Description:
# Board files taken from the Yocto rootfs (renesas-ubuntu.tar.bz2): kernel,
# device tree, modules, DRP-AI / mmngr and ISP. Nothing of the Yocto userspace
# is copied over Debian packages.
# --------------------------------------------------------------------------#

YOCTO_ROOTFS="artifacts_rootfs_source"

# Extract the Yocto rootfs and check it belongs to this board, before the long
# apt steps.
debian_check_yocto_rootfs() {
	extract_renesas_ubuntu_input || return 1

	local dtb="${YOCTO_ROOTFS}/boot/${MACHINE}.dtb"
	if [ ! -f "$dtb" ]; then
		log_error "${dtb} not found: this Yocto rootfs is not for MACHINE=${MACHINE}. It has:"
		ls "${YOCTO_ROOTFS}/boot"
		return 1
	fi

	echo "==== Yocto rootfs used for this image ===="
	echo "Kernel : $(ls "${YOCTO_ROOTFS}/lib/modules" 2>/dev/null | tr '\n' ' ')"
	echo "Camera : $(grep -aoE 'imx[0-9]+@[0-9a-f]+' "$dtb" | sort -u | tr '\n' ' ') (Arducam IMX415 = imx415@37)"
	md5sum "${YOCTO_ROOTFS}/boot/Image"
	echo "=========================================="
	return 0
}

debian_install_drp() {
	# DRP-AI + mmngr libraries, headers and udev rules, same function as Ubuntu
	mkdir -p rootfs/usr/include/linux rootfs/etc/modules-load.d
	rm -f libtvm_runtime.so
	install_renesas_library "rootfs" "$YOCTO_ROOTFS"
}

debian_install_isp() {
	local elf found=0

	for elf in "${YOCTO_ROOTFS}"/usr/bin/mali_iv021_isp*.elf; do
		[ -e "$elf" ] || continue
		install -m 755 "$elf" rootfs/usr/bin/ || return 1
		found=1
	done
	if [ "$found" -eq 0 ] || [ ! -f "${YOCTO_ROOTFS}/root/v4l2-init.sh" ]; then
		log_warning "WARNING: ISP files not found in the Yocto rootfs, only USB cameras will work"
		return 0
	fi

	# The script needs bash ([[ ]]) and lists processes of all terminals to stop
	# the previous ISP process ("ps" of procps only lists the current terminal).
	install -m 755 "${YOCTO_ROOTFS}/root/v4l2-init.sh" rootfs/root/v4l2-init.sh || return 1
	sed -i -e '1s|^#!.*|#!/bin/bash|' -e 's/ps | grep mali_iv021/ps ax | grep mali_iv021/' rootfs/root/v4l2-init.sh

	# ELF interpreter of mali_iv021_isp*.elf is /lib64/ld-linux-aarch64.so.1
	mkdir -p rootfs/lib64
	[ -e rootfs/lib64/ld-linux-aarch64.so.1 ] || \
		ln -s /lib/aarch64-linux-gnu/ld-linux-aarch64.so.1 rootfs/lib64/ld-linux-aarch64.so.1
	return 0
}

# Stop the build when a required file is missing instead of making an image
# that fails on the board.
debian_verify_rootfs() {
	local f kernel missing=0

	kernel=$(ls rootfs/lib/modules 2>/dev/null | head -n 1)
	for f in boot/Image "boot/${MACHINE}.dtb" "lib/modules/${kernel:-none}/modules.dep" \
		usr/lib/systemd/systemd usr/sbin/sshd usr/bin/v4l2-ctl usr/bin/media-ctl usr/bin/gst-launch-1.0 \
		usr/lib/aarch64-linux-gnu/libtvm_runtime.so \
		usr/lib/aarch64-linux-gnu/libmmngr.so.1 usr/lib/aarch64-linux-gnu/libmmngrbuf.so.1 \
		etc/udev/rules.d/99-drpai.rules etc/systemd/network/10-ethernet.network; do
		if [ -s "rootfs/$f" ]; then
			echo "OK       $f"
		else
			echo "MISSING  $f"
			missing=1
		fi
	done
	for f in usr/bin/mali_iv021_isp-single.elf root/v4l2-init.sh; do
		[ -s "rootfs/$f" ] && echo "OK       $f" || echo "WARNING  $f missing (ISP camera will not work)"
	done
	# Only needed to compile DRP-AI programs on the board, core-image-weston does not ship it
	[ -s rootfs/usr/include/linux/drpai.h ] || echo "NOTE     usr/include/linux/drpai.h missing (not needed to run DRP-AI programs)"
	return $missing
}
