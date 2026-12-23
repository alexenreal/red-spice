#!/bin/sh
# container-build.sh - build every aports/* recipe. Runs INSIDE the Alpine
# container started by build.sh; the repo is mounted at /src.
#
# Env: ARCH, OUT (default public), ABUILD_KEY / ABUILD_KEY_PUB (optional)

set -eu

ARCH="${ARCH:?ARCH is required}"
OUT="${OUT:-public}"

apk add --no-cache alpine-sdk sudo >/dev/null

adduser -D builder
addgroup builder abuild
echo "builder ALL=(ALL) NOPASSWD: ALL" >>/etc/sudoers

# signing key: use the provided one, or a throwaway key per build
mkdir -p /root/.abuild /etc/apk/keys
if [ -n "${ABUILD_KEY:-}" ]; then
	printf '%s\n' "$ABUILD_KEY" >/root/.abuild/red-spice.rsa
	if [ -n "${ABUILD_KEY_PUB:-}" ]; then
		printf '%s\n' "$ABUILD_KEY_PUB" >/root/.abuild/red-spice.rsa.pub
	fi
else
	echo ">> no ABUILD_KEY provided, generating a throwaway key" >&2
	abuild-keygen -a -n -q
fi
cp /root/.abuild/*.rsa.pub /etc/apk/keys/

chown -R builder /src

su builder -c '
	set -eu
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
cp ~builder/packages/*/*.apk "/src/$OUT/$ARCH/"
cp /root/.abuild/*.rsa.pub "/src/$OUT/$ARCH/"
ls -l "/src/$OUT/$ARCH/"
