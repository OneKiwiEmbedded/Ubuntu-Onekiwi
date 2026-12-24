#!/bin/bash
# Runs in the Debian chroot after the Renesas files are copied: every library
# they need must exist in Debian.
export LC_ALL=C
ldconfig || exit 1

result=0
for f in /usr/lib/aarch64-linux-gnu/libtvm_runtime.so /usr/lib/aarch64-linux-gnu/libmmngr.so.1 \
	/usr/lib/aarch64-linux-gnu/libmmngrbuf.so.1 /usr/bin/mali_iv021_isp*.elf; do
	[ -e "$f" ] || continue
	if ! out=$(ldd "$f" 2>&1) || echo "$out" | grep -q "not found"; then
		echo "FAILED   $f"
		echo "$out"
		result=1
	else
		echo "OK       $f"
	fi
done

apt-get clean
rm -rf /var/lib/apt/lists/*
exit $result
