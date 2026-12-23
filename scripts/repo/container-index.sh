#!/bin/sh
# container-index.sh - regenerate and sign APKINDEX for every arch directory
# under /feed. Runs INSIDE the Alpine container started by publish.sh.
#
# Env: ABUILD_KEY / ABUILD_KEY_PUB (optional, unsigned index when unset)

set -eu

apk add --no-cache alpine-sdk openssl >/dev/null

for dir in /feed/*/; do
	[ -d "$dir" ] || continue
	cd "$dir"

	set -- *.apk
	if [ ! -f "$1" ]; then
		continue
	fi

	# trust the public keys shipped with the feed so apk index accepts the packages
	for k in *.rsa.pub; do
		[ -e "$k" ] && cp "$k" /etc/apk/keys/
	done

	echo ">> indexing $dir"
	rm -f APKINDEX.tar.gz
	apk index -o APKINDEX.tar.gz "$@"

	if [ -n "${ABUILD_KEY:-}" ]; then
		printf '%s\n' "$ABUILD_KEY" >/tmp/red-spice.rsa
		if openssl rsa -in /tmp/red-spice.rsa -check -noout 2>/dev/null; then
			abuild-sign -k /tmp/red-spice.rsa APKINDEX.tar.gz
			printf '%s\n' "${ABUILD_KEY_PUB:-}" >red-spice.rsa.pub
		else
			echo "warning: ABUILD_KEY is invalid - $dir/APKINDEX left unsigned" >&2
		fi
	else
		echo "warning: ABUILD_KEY not set - $dir/APKINDEX is unsigned" >&2
	fi
done
