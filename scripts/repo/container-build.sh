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
# PACKAGER_PRIVKEY, so the key lives in builder's home and is exported explicitly.
KEY=/home/builder/.abuild/red-spice.rsa
mkdir -p /home/builder/.abuild /home/builder/.config/abuild /etc/apk/keys
if [ -n "${ABUILD_KEY:-}" ]; then
	printf '%s\n' "$ABUILD_KEY" >"$KEY"
else
	echo ">> no ABUILD_KEY provided, generating a throwaway key" >&2
	openssl genrsa -out "$KEY" 2048 2>/dev/null
fi
if [ -n "${ABUILD_KEY_PUB:-}" ]; then
	printf '%s\n' "$ABUILD_KEY_PUB" >"$KEY.pub"
else
	openssl rsa -in "$KEY" -pubout -out "$KEY.pub" 2>/dev/null
fi
if ! openssl rsa -in "$KEY" -check -noout 2>/tmp/keyerr; then
	echo "!! ABUILD_KEY is not a valid RSA private key:" >&2
	cat /tmp/keyerr >&2
	exit 1
fi
echo ">> signing key ready: $(ls "$KEY" "$KEY.pub" | tr '\n' ' ')"
printf 'PACKAGER_PRIVKEY=%s\nPACKAGER_PUBKEY=%s\n' "$KEY" "$KEY.pub" \
	>/home/builder/.config/abuild/abuild.conf
cp "$KEY.pub" /etc/apk/keys/
chown -R builder /home/builder

chown -R builder /src

su builder -c '
	set -eu
	export HOME=/home/builder
	export PACKAGER_PRIVKEY=/home/builder/.abuild/red-spice.rsa
	export PACKAGER_PUBKEY=/home/builder/.abuild/red-spice.rsa.pub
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
