#!/bin/bash
# Runs in the Debian chroot: root and default user, same rules as ubuntu-core
# (USERNAME, PASSWORD and SSH_NO_PASS_LOGIN of config.ini).
set -e
. /script/debian.env

passwd -d root

if ! id "$USERNAME" > /dev/null 2>&1; then
	useradd -m -s /bin/bash "$USERNAME"
fi
if [ "$SSH_NO_PASS_LOGIN" -eq 1 ]; then
	passwd -d "$USERNAME"
else
	echo "${USERNAME}:${PASSWORD}" | chpasswd
fi

for group in sudo video render dialout plugdev i2c; do
	if getent group "$group" > /dev/null; then
		usermod -aG "$group" "$USERNAME"
	fi
done
