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
sed -i "s|@ARCH@|$ARCH|g" "$WORK/etc/apk/repositories"
echo redspice >"$WORK/etc/hostname"

# 5. repack, normalizing ownership to root (build may run unprivileged)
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
