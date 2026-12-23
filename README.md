# Red Spice

A portable Linux userland for ARM64 and ARM32 - no kernel of its own, just a complete userspace that runs on any Linux kernel: native ARM Linux boards, and mobile devices (Android) via proot (rootless) or chroot (rooted).

- Own package feed you can extend (apk-based)
- One rootfs per architecture: `aarch64`, `armv7hf`
- Small, fast, musl-based, Termux-friendly

Status: v0.2.0 - rootfs, installer and package feed live. The full plan and milestone status live in [PLAN.md](./PLAN.md).

## Install

On Android (Termux) or any Linux ARM host:

```sh
# on Termux, rootless install needs proot
pkg install proot

./scripts/build-rootfs.sh aarch64   # or use a release tarball
./scripts/install.sh                # auto: proot / chroot / extract
red-spice                          # open the userland shell
```

`install.sh` detects the host: chroot when root, proot when available, plain extraction otherwise. See `./scripts/install.sh --help`.

## Repo layout

```
scripts/   rootfs builder, installer, repo signing
aports/    package recipes
configs/   rootfs skeleton and /etc overrides
docs/      architecture, Android notes, packaging guide
```
