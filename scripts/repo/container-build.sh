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

key_ok=1
if [ -n "${ABUILD_KEY:-}" ]; then
	printf '%s\n' "$ABUILD_KEY" >"$KEY"
	# tolerate common paste damage: \r, surrounding quotes, literal \n
	tr -d '\r' <"$KEY" >"$KEY.tmp" && mv "$KEY.tmp" "$KEY"
	sed -i -e '1s/^"//' -e '$s/"$//' "$KEY"
	# backslash-n can never appear in a valid PEM, so convert it wherever found
	if grep -q '\\n' "$KEY"; then
		sed -i 's/\\n/\n/g' "$KEY"
	fi
	if ! grep -q 'PRIVATE KEY' "$KEY"; then
		echo "!! ABUILD_KEY does not contain a private key PEM (did the public key land in it?)" >&2
		key_ok=0
	elif ! openssl rsa -in "$KEY" -check -noout 2>/tmp/keyerr; then
		echo "!! ABUILD_KEY is not a valid RSA private key:" >&2
		cat /tmp/keyerr >&2
		key_ok=0
	fi
else
	key_ok=0
fi

if [ "$key_ok" = 0 ]; then
	echo ">> falling back to a throwaway signing key" >&2
	openssl genrsa -out "$KEY" 2048 2>/dev/null
fi

if [ -n "${ABUILD_KEY_PUB:-}" ] && [ "$key_ok" = 1 ]; then
	printf '%s\n' "$ABUILD_KEY_PUB" >"$KEY.pub"
else
	openssl rsa -in "$KEY" -pubout -out "$KEY.pub" 2>/dev/null
fi
echo ">> signing key ready: $(ls "$KEY" "$KEY.pub" | tr '\n' ' ')"
printf 'PACKAGER_PRIVKEY=%s\nPACKAGER_PUBKEY=%s\nREPODEST=%s\n' \
	"$KEY" "$KEY.pub" /home/builder/packages \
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
find /home/builder/packages -name '*.apk' -exec cp {} "/src/$OUT/$ARCH/" \;
cp /home/builder/.abuild/*.rsa.pub "/src/$OUT/$ARCH/"
ls -l "/src/$OUT/$ARCH/"
