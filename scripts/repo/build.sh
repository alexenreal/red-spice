#!/bin/sh
# build.sh - build every aports/* recipe for one architecture inside an
# Alpine container (needs docker).
#
# Env:
#   ARCH             aarch64 | armv7            (required)
#   PLATFORM         docker platform (default: linux/arm64 or linux/arm/v7)
#   ALPINE_VERSION   Alpine container tag       (default: 3.25)
#   ABUILD_KEY       private key contents      (optional, throwaway when unset)
#   ABUILD_KEY_PUB   public key contents       (optional)
#   OUT              output dir                (default: public)

set -eu

ARCH="${ARCH:?ARCH is required}"
case "$ARCH" in
aarch64) DEF_PLATFORM=linux/arm64 ;;
armv7) DEF_PLATFORM=linux/arm/v7 ;;
*)
	echo "unsupported ARCH: $ARCH" >&2
	exit 1
	;;
esac

PLATFORM="${PLATFORM:-$DEF_PLATFORM}"
ALPINE_VERSION="${ALPINE_VERSION:-3.25}"
OUT="${OUT:-public}"

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
mkdir -p "$ROOT/$OUT/$ARCH"

docker run --rm \
	--platform "$PLATFORM" \
	-v "$ROOT:/src" \
	-w /src \
	-e "ARCH=$ARCH" \
	-e "OUT=$OUT" \
	-e "ABUILD_KEY=${ABUILD_KEY:-}" \
	-e "ABUILD_KEY_PUB=${ABUILD_KEY_PUB:-}" \
	"alpine:$ALPINE_VERSION" \
	sh /src/scripts/repo/container-build.sh
