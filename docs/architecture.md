# Architecture

Red Spice is a userland: a root filesystem plus tooling, no kernel. It runs on
whatever Linux kernel the host provides.

```
┌─────────────────────────────────────────────┐
│ Red Spice userland (this project)           │
│   apk-tools, busybox, musl, rs-* packages    │
├─────────────────────────────────────────────┤
│ Host adapter                                │
│   proot (Android, rootless)                  │
│   chroot (Android rooted / native Linux)     │
│   plain extraction (native ARM Linux)        │
├─────────────────────────────────────────────┤
│ Host kernel                                 │
│   ARM64 / ARMv7 Linux, Android kernel        │
└─────────────────────────────────────────────┘
```

## Invariants

- No kernel, bootloader or firmware is shipped.
- No systemd. Services, when needed, run under `rs-svc` (runit-style).
- Everything must work in a proot environment: no setuid dependence, no
  hardlink-only layouts, no assumptions about PID 1.
- musl libc first; glibc-only binaries come through `gcompat`.

## Rootfs layout

Standard FHS, Alpine-derived base:

| Path | Contents |
| --- | --- |
| `/etc/apk` | repositories, keys, world |
| `/etc/profile.d` | Red Spice shell defaults |
| `/usr/local` | Red Spice tooling (`rs-*`) |
| `/home`, `/root` | user homes |

## Supported architectures

- `aarch64` - primary (arm64-v8a devices, modern SBCs)
- `armv7` - supported (armeabi-v7a devices, older boards)

## Build pipeline

1. `scripts/build-rootfs.sh <arch>` - bootstrap from Alpine minirootfs,
   overlay `configs/`, repack with root ownership.
2. `scripts/install.sh` - host detection and proot/chroot setup. - host detection and proot/chroot setup.
3. Package feed (planned) - abuild recipes in `aports/`, signed index on
   GitHub Pages.
