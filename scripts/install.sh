#!/bin/sh
# install.sh - install the Red Spice userland on this host.
#
# Usage: ./scripts/install.sh [options]
#
# Options:
#   -a, --arch <aarch64|armv7>   target architecture (default: detect)
#   -m, --mode <auto|proot|chroot|extract>
#                               how to run the userland (default: auto)
#   -d, --dir <path>            install directory (default: ~/.red-spice/<arch>)
#   -r, --rootfs <tarball>       local rootfs tarball (default: dist/ or latest release)
#       --no-launcher           don't write the red-spice launcher
#   -h, --help                  this help
#
# Mode auto: chroot when root, else proot when available, else extract only.

set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
RELEASE_URL="https://github.com/alexenreal/red-spice/releases/latest/download"

ARCH=""
MODE="auto"
DIR=""
TARBALL=""
LAUNCHER=1

usage() {
	sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
}

die() {
	echo "error: $*" >&2
	exit 1
}

while [ $# -gt 0 ]; do
	case "$1" in
	-a | --arch) ARCH="${2:?missing value}"; shift 2 ;;
	-m | --mode) MODE="${2:?missing value}"; shift 2 ;;
	-d | --dir) DIR="${2:?missing value}"; shift 2 ;;
	-r | --rootfs) TARBALL="${2:?missing value}"; shift 2 ;;
	--no-launcher) LAUNCHER=0; shift ;;
	-h | --help) usage; exit 0 ;;
	*) die "unknown option: $1 (try --help)" ;;
	esac
done

# --- host detection ---------------------------------------------------------

detect_arch() {
	# Android reports the ABI it can actually run.
	if [ -x /system/bin/getprop ] || command -v getprop >/dev/null 2>&1; then
		abi="$(getprop ro.product.cpu.abi 2>/dev/null || true)"
		case "$abi" in
		arm64*) echo aarch64; return ;;
		armeabi-v7a | armeabi) echo armv7; return ;;
		esac
	fi
	case "$(uname -m)" in
	aarch64 | arm64) echo aarch64 ;;
	armv7l | armv8l | armv6l | arm) echo armv7 ;;
	*) die "unsupported host architecture: $(uname -m) (use -a to override)" ;;
	esac
}

is_android() {
	[ -e /system/build.prop ] || [ -n "${ANDROID_ROOT:-}" ]
}

fetch() { # fetch <url> <dest>
	if command -v curl >/dev/null 2>&1; then
		curl -fL --retry 3 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -O "$2" "$1"
	else
		die "need curl or wget to download"
	fi
}

extract() { # extract <tarball> <dir>
	case "$1" in
	*.tar.gz | *.tgz) tar -xz -f "$1" -C "$2" $TAROPT ;;
	*.tar.xz) tar -xJ -f "$1" -C "$2" $TAROPT ;;
	*.tar.zst) tar --zstd -x -f "$1" -C "$2" $TAROPT ;;
	*) tar -x -f "$1" -C "$2" $TAROPT ;;
	esac
}

[ -n "$ARCH" ] || ARCH="$(detect_arch)"

case "$ARCH" in
aarch64 | armv7) ;;
*) die "unsupported arch: $ARCH (use aarch64 or armv7)" ;;
esac

[ -n "$DIR" ] || DIR="${RS_DIR:-$HOME/.red-spice/$ARCH}"

if [ "$MODE" = auto ]; then
	if [ "$(id -u)" = 0 ]; then
		MODE=chroot
	elif command -v proot >/dev/null 2>&1; then
		MODE=proot
	else
		MODE=extract
	fi
fi
case "$MODE" in
proot | chroot | extract) ;;
*) die "unknown mode: $MODE (auto|proot|chroot|extract)" ;;
esac
if [ "$MODE" = proot ] && ! command -v proot >/dev/null 2>&1; then
	die "proot not found - install it first (Termux: pkg install proot; Debian: apt install proot)"
fi
if [ "$MODE" = chroot ] && [ "$(id -u)" != 0 ]; then
	die "chroot mode needs root - run as root or use -m proot"
fi

# --- rootfs tarball ---------------------------------------------------------

if [ -z "$TARBALL" ]; then
	for f in "$ROOT/dist/red-spice-rootfs-$ARCH.tar.xz" \
		"$ROOT/dist/red-spice-rootfs-$ARCH.tar.zst" \
		"$ROOT/dist/red-spice-rootfs-$ARCH.tar.gz"; do
		if [ -e "$f" ]; then
			TARBALL="$f"
			break
		fi
	done
fi
if [ -z "$TARBALL" ]; then
	mkdir -p "$ROOT/dist"
	for ext in tar.zst tar.xz tar.gz; do
		url="$RELEASE_URL/red-spice-rootfs-$ARCH.$ext"
		echo ">> no local rootfs, trying $url"
		if fetch "$url" "$ROOT/dist/red-spice-rootfs-$ARCH.$ext" 2>/dev/null; then
			TARBALL="$ROOT/dist/red-spice-rootfs-$ARCH.$ext"
			fetch "$url.sha256" "$TARBALL.sha256" 2>/dev/null || true
			break
		fi
		rm -f "$ROOT/dist/red-spice-rootfs-$ARCH.$ext"
	done
	[ -n "$TARBALL" ] ||
		die "no local rootfs and no release available - build one first: scripts/build-rootfs.sh $ARCH"
fi
[ -f "$TARBALL" ] || die "rootfs tarball not found: $TARBALL"
if [ -f "$TARBALL.sha256" ]; then
	echo ">> verifying checksum"
	(cd "$(dirname "$TARBALL")" && sha256sum -c "$(basename "$TARBALL").sha256")
fi

# --- extract ----------------------------------------------------------------

if [ "$(id -u)" = 0 ]; then TAROPT="--numeric-owner"; else TAROPT="--no-same-owner"; fi

echo ">> extracting $TARBALL into $DIR"
mkdir -p "$DIR"
extract "$TARBALL" "$DIR"

# DNS works out of the box
if [ -f /etc/resolv.conf ]; then
	cp /etc/resolv.conf "$DIR/etc/resolv.conf"
fi

# --- launcher ---------------------------------------------------------------

BIN="${BIN:-$HOME/bin}"
if [ "$LAUNCHER" = 1 ]; then
	mkdir -p "$BIN"
	echo ">> writing launcher $BIN/red-spice"

	case "$MODE" in
	proot)
		SHM_BIND=""
		[ -d /dev/shm ] && SHM_BIND="--bind=/dev/shm"
		SDCARD_BIND=""
		[ -d /sdcard ] && SDCARD_BIND="--bind=/sdcard"
		cat >"$BIN/red-spice" <<EOF
#!/bin/sh
# Red Spice launcher (proot mode) - generated by install.sh
if [ \$# -eq 0 ]; then
	if [ -x "$DIR/bin/bash" ]; then
		set -- /bin/bash -l
	else
		set -- /bin/sh -l
	fi
fi
exec proot \\
	--link2symlink \\
	--kill-on-exit \\
	--kernel-release=6.1.0-redspice \\
	--rootfs="$DIR" \\
	--cwd=/root \\
	--bind=/dev \\
	--bind=/proc \\
	--bind=/sys \\
	--bind=/dev/urandom:/dev/random \\
	$SHM_BIND \\
	$SDCARD_BIND \\
	--env HOME=/root \\
	--env USER=root \\
	--env TMPDIR=/tmp \\
	--env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \\
	--env TERM="\${TERM:-xterm-256color}" \\
	--env LANG="\${LANG:-C.UTF-8}" \\
	"\$@"
EOF
		;;
	chroot)
		[ "$(id -u)" = 0 ] || die "chroot mode needs root - run as root or use -m proot"
		cat >"$BIN/red-spice" <<EOF
#!/bin/sh
# Red Spice launcher (chroot mode) - generated by install.sh
DIR="$DIR"
[ "\$(id -u)" = 0 ] || { echo "red-spice: chroot mode needs root" >&2; exit 1; }
mkdir -p "\$DIR/proc" "\$DIR/sys" "\$DIR/dev"
grep -qs " \$DIR/proc " /proc/mounts || mount -t proc proc "\$DIR/proc"
grep -qs " \$DIR/sys " /proc/mounts || mount -t sysfs sysfs "\$DIR/sys"
grep -qs " \$DIR/dev " /proc/mounts || mount --bind /dev "\$DIR/dev"
trap 'for d in dev sys proc; do
	grep -qs " \$DIR/\$d " /proc/mounts && umount "\$DIR/\$d"
done' EXIT INT TERM
SH=/bin/sh
[ -x "\$DIR/bin/bash" ] && SH=/bin/bash
chroot "\$DIR" "\$SH" -l "\$@"
EOF
		;;
	extract)
		cat >"$BIN/red-spice" <<EOF
#!/bin/sh
# Red Spice launcher (extract mode) - generated by install.sh
echo "Red Spice rootfs is at $DIR"
echo "no proot or root here - enter it manually, e.g. chroot or proot"
EOF
		;;
	esac
	chmod +x "$BIN/red-spice"
fi

# --- summary ----------------------------------------------------------------

echo
echo "Red Spice $ARCH installed to $DIR"
echo "mode: $MODE"
if [ "$LAUNCHER" = 1 ]; then
	echo "launcher: $BIN/red-spice"
	case ":$PATH:" in
	*":$BIN:"*) ;;
	*) echo "note: add $BIN to PATH to run 'red-spice' from anywhere" ;;
	esac
fi
