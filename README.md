# Red Spice

A portable Linux userland for ARM64 and ARM32 - no kernel of its own, just a complete userspace that runs on any Linux kernel: native ARM Linux boards, and mobile devices (Android) via proot (rootless) or chroot (rooted).

- Own package feed you can extend (apk-based)
- One rootfs per architecture: `aarch64`, `armv7hf`
- Small, fast, musl-based, Termux-friendly

Status: planning. The full plan lives in [PLAN.md](./PLAN.md).

## Install (planned)

```sh
# on Android, inside Termux
pkg install proot
curl -fsSL https://alexenreal.github.io/red-spice/install.sh | sh
red-spice
```

## Repo layout (planned)

```
scripts/   rootfs builder, installer, repo signing
aports/    package recipes
configs/   rootfs skeleton and /etc overrides
docs/      architecture, Android notes, packaging guide
```
