# Running Red Spice on Android

Android is a Linux kernel with a locked-down userland, so Red Spice runs there as a guest userland - no kernel involved.

## Requirements

- ARM64 or ARMv7 device (Android 7+; older proot may need `--link2symlink`, which the installer always passes)
- [Termux](https://f-droid.org/packages/com.termux/) (the F-Droid build, not the outdated Play build)
- `proot` for the rootless mode: `pkg install proot`
- Optional: storage permission in Termux (`termux-setup-storage`) to bind `/sdcard`

## Rootless install (proot)

```sh
pkg install proot curl

# get the rootfs: from a release, or build it yourself
#   release:  curl -fLO https://github.com/alexenreal/red-spice/releases/latest/download/red-spice-rootfs-aarch64.tar.zst
#   local:    ./scripts/build-rootfs.sh aarch64

./scripts/install.sh          # auto-detects proot
red-spice                    # opens the userland shell
```

The installer creates `~/bin/red-spice`, which runs:

```sh
proot --link2symlink --kill-on-exit --kernel-release=6.1.0-redspice \
  --rootfs="$HOME/.red-spice/$ARCH" --cwd=/root \
  --bind=/dev --bind=/proc --bind=/sys --bind=/dev/urandom:/dev/random \
  --env HOME=/root --env PATH=/usr/local/sbin:...  /bin/sh -l
```

Run a single command instead of a shell: `red-spice apk add git`.

## Rooted install (chroot)

With root (e.g. `su` in Termux):

```sh
./scripts/install.sh -m chroot
red-spice
```

The launcher mounts `/proc`, `/sys` and `/dev` into the rootfs, chroots, and unmounts on exit. Faster than proot, but needs root.

## What works, what doesn't

| Works | Doesn't |
| --- | --- |
| shells, coreutils, apk packages | kernel modules, `mount` beyond proot fakes |
| networking (inherits the host's) | systemd/openrc service management |
| most CLI/TUI apps, compilers | setuid semantics (proot fakes uid 0) |
| services via `rs-svc` (runit-style, planned) | anything assuming PID 1 |

## Notes

- **Storage**: when `/sdcard` exists at install time the launcher binds it in, so files are shared with the device.
- **DNS**: the installer copies `/etc/resolv.conf` into the rootfs.
- **SELinux / W^X**: Android 10+ restricts executing files from app data dirs; proot works around it, but some device firmware is stricter - test there first.
- **Performance**: proot is ptrace-based; every syscall is intercepted. Keep the userland small and expect a noticeable overhead for heavy builds.
- **Package feed**: `/etc/apk/repositories` points at the Red Spice feed first, then pinned Alpine upstream.
