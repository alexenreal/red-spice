#!/bin/sh
# build-rootfs.sh - assemble a Red Spice rootfs tarball for one architecture.
#
# Usage: ./scripts/build-rootfs.sh [aarch64|armv7]
#
# Env:
#   ALPINE_VERSION  Alpine release to bootstrap from (default: 3.25.1)
#   MIRROR          Alpine mirror (default: https://dl-cdn.alpinelinux.org/alpine)
#   WORK            build directory (default: build/rootfs-<arch>)
#   OUTDIR          output directory (default: dist)
#   COMPRESS        auto | zstd | xz | gz (default: auto)
#   EXTRA_PKGS      packages baked into the rootfs (default: Debian-feel set, empty to skip)

set -eu

ARCH="${1:-aarch64}"
case "$ARCH" in
	aarch64 | armv7) ;;
	*)
		echo "unsupported arch: $ARCH (use aarch64 or armv7)" >&2
		exit 1
		;;
esac

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
MIRROR="${MIRROR:-https://dl-cdn.alpinelinux.org/alpine}"
ALPINE_VERSION="${ALPINE_VERSION:-3.25.1}"
ALPINE_BRANCH="${ALPINE_BRANCH:-${ALPINE_VERSION%.*}}"
WORK="${WORK:-$ROOT/build/rootfs-$ARCH}"
OUTDIR="${OUTDIR:-$ROOT/dist}"
COMPRESS="${COMPRESS:-auto}"
CACHE="$ROOT/build/cache"

MINI="alpine-minirootfs-$ALPINE_VERSION-$ARCH.tar.gz"
URL="$MIRROR/v$ALPINE_BRANCH/releases/$ARCH/$MINI"

mkdir -p "$CACHE" "$OUTDIR"

host_arch() {
	case "$(uname -m)" in
	aarch64 | arm64) echo aarch64 ;;
	armv7l | armv8l | armv6l) echo armv7 ;;
	x86_64) echo x86_64 ;;
	x86) echo x86 ;;
	*) return 1 ;;
	esac
}

install_packages() {
	hostarch="$(host_arch)" ||
		{ echo "!! cannot map host arch, skipping packages" >&2; return 0; }
	SUDO=""
	if [ "$(id -u)" != 0 ]; then
		if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
			SUDO=sudo
		else
			echo "!! need root or passwordless sudo to install packages, skipping: $EXTRA_PKGS" >&2
			return 0
		fi
	fi

	APKSTATIC="$CACHE/apk.static-$hostarch"
	if [ ! -x "$APKSTATIC" ]; then
		echo ">> fetching apk.static ($hostarch)"
		idx="$CACHE/APKINDEX-$hostarch.tar.gz"
		curl -fsL -o "$idx" "$MIRROR/v$ALPINE_BRANCH/main/$hostarch/APKINDEX.tar.gz"
		ver=$(tar -xzO -f "$idx" APKINDEX |
			awk 'BEGIN{RS=""} /P:apk-tools-static/ {for(i=1;i<=NF;i++) if ($i ~ /^V:/) {sub(/^V:/,"",$i); print $i}}' |
			head -n1)
		[ -n "$ver" ] || { echo "!! could not resolve apk-tools-static version" >&2; return 0; }
		curl -fsL -o "$CACHE/apk-tools-static.apk" \
			"$MIRROR/v$ALPINE_BRANCH/main/$hostarch/apk-tools-static-$ver.apk"
		tar -xzf "$CACHE/apk-tools-static.apk" -C "$CACHE" sbin/apk.static
		mv "$CACHE/sbin/apk.static" "$APKSTATIC"
		chmod +x "$APKSTATIC"
		rm -rf "$CACHE/sbin"
	fi

	echo ">> installing packages: $EXTRA_PKGS"
	if ! $SUDO "$APKSTATIC" --root "$WORK" --arch "$ARCH" \
		--keys-dir "$WORK/etc/apk/keys" \
		--repository "https://alexenreal.github.io/red-spice" \
		--repository "$MIRROR/v$ALPINE_BRANCH/main" \
		--repository "$MIRROR/v$ALPINE_BRANCH/community" \
		--no-cache --allow-untrusted --no-scripts \
		add $EXTRA_PKGS; then
		echo "!! could not install $EXTRA_PKGS (continuing with the base rootfs)" >&2
	fi
	$SUDO chown -R "$(id -u):$(id -g)" "$WORK"
}

# 1. fetch the Alpine minirootfs
if [ ! -f "$CACHE/$MINI" ]; then
	echo ">> fetching $URL"
	curl -fL --retry 3 -o "$CACHE/$MINI.part" "$URL"
	mv "$CACHE/$MINI.part" "$CACHE/$MINI"
fi

# 2. verify the checksum when the mirror publishes one
echo ">> verifying sha256"
if curl -fsL -o "$CACHE/$MINI.sha256" "$URL.sha256"; then
	(cd "$CACHE" && sha256sum -c "$MINI.sha256")
else
	echo "!! no .sha256 published for $MINI, skipping verification" >&2
fi

# 3. extract fresh
echo ">> extracting into $WORK"
rm -rf "$WORK"
mkdir -p "$WORK"
tar -xzf "$CACHE/$MINI" -C "$WORK"

# 4. overlay Red Spice branding and defaults
echo ">> overlaying configs"
cp -a "$ROOT/configs/." "$WORK/"
echo redspice >"$WORK/etc/hostname"

# 5. bake in Red Spice packages from the feed
# Debian-feel default: bash + GNU userland on top of the musl base.
EXTRA_PKGS="${EXTRA_PKGS-rs-base rs-svc bash coreutils findutils grep sed gawk less which tar gzip xz bzip2 curl wget nano git}"
if [ -n "$EXTRA_PKGS" ]; then
	install_packages
fi

# make bash the login shell when it made it in
if [ -x "$WORK/bin/bash" ]; then
	sed -i '/^root:/s|:/bin/sh$|:/bin/bash|; /^root:/s|:/bin/ash$|:/bin/bash|' "$WORK/etc/passwd"
fi

# 6. repack, normalizing ownership to root (build may run unprivileged)
case "$COMPRESS" in
	zstd) EXT="tar.zst"; TAROPT="--zstd" ;;
	xz) EXT="tar.xz"; TAROPT="-J" ;;
	gz) EXT="tar.gz"; TAROPT="-z" ;;
	auto)
		if command -v zstd >/dev/null 2>&1; then
			EXT="tar.zst"; TAROPT="--zstd"
		else
			EXT="tar.xz"; TAROPT="-J"
		fi
		;;
	*)
		echo "unknown COMPRESS: $COMPRESS" >&2
		exit 1
		;;
esac

OUT="red-spice-rootfs-$ARCH.$EXT"
echo ">> packing $OUTDIR/$OUT"
tar -C "$WORK" --owner=0 --group=0 --numeric-owner $TAROPT -cf "$OUTDIR/$OUT" .
(cd "$OUTDIR" && sha256sum "$OUT" >"$OUT.sha256")

echo ">> done: $OUTDIR/$OUT"
