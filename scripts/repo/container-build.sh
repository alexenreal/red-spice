#!/bin/sh
# container-build.sh - build every aports/* recipe. Runs INSIDE the Alpine
# container started by build.sh; the repo is mounted at /src.
#
# Env: ARCH, OUT (default public), ABUILD_KEY / ABUILD_KEY_PUB (optional)

set -eu

ARCH="${ARCH:?ARCH is required}"
OUT="${OUT:-public}"

apk add --no-cache alpine-sdk sudo openssl >/dev/null

adduser -D builder
addgroup builder abuild
echo "builder ALL=(ALL) NOPASSWD: ALL" >>/etc/sudoers

# signing key: provided, or throwaway. abuild runs as builder and reads
# PACKAGER_PRIVKEY from builder's abuild.conf, so the key lives in builder's home.
mkdir -p /home/builder/.abuild /home/builder/.config/abuild /etc/apk/keys
if [ -n "${ABUILD_KEY:-}" ]; then
	printf '%s\n' "$ABUILD_KEY" >/home/builder/.abuild/red-spice.rsa
else
	echo ">> no ABUILD_KEY provided, generating a throwaway key" >&2
	openssl genrsa -out /home/builder/.abuild/red-spice.rsa 2048 2>/dev/null
fi
if [ -n "${ABUILD_KEY_PUB:-}" ]; then
	printf '%s\n' "$ABUILD_KEY_PUB" >/home/builder/.abuild/red-spice.rsa.pub
else
	openssl rsa -in /home/builder/.abuild/red-spice.rsa -pubout \
		-out /home/builder/.abuild/red-spice.rsa.pub 2>/dev/null
fi
printf 'PACKAGER_PRIVKEY=%s\n' /home/builder/.abuild/red-spice.rsa \
	>/home/builder/.config/abuild/abuild.conf
cp /home/builder/.abuild/red-spice.rsa.pub /etc/apk/keys/
chown -R builder /home/builder

chown -R builder /src

su builder -c '
	set -eu
	export HOME=/home/builder
	cd /src
	for d in aports/*/; do
		echo ">> building $d"
		(
			cd "/src/$d"
			abuild -r
		)
	done
'

mkdir -p "/src/$OUT/$ARCH"
cp /home/builder/packages/*/*.apk "/src/$OUT/$ARCH/"
cp /home/builder/.abuild/*.rsa.pub "/src/$OUT/$ARCH/"
ls -l "/src/$OUT/$ARCH/"
