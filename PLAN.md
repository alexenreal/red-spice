# Red Spice - Project Plan

> A portable, kernel-less Linux userland for ARM64 and ARM32 Linux, and for mobile (Android) via proot or chroot.

## 1. What Red Spice is

Red Spice is a **userland**, not a kernel distribution. It ships a complete Linux userspace - libc, shell, coreutils, package manager, users, service tooling - and attaches to whatever kernel the host already runs:

- a real ARM Linux board (Raspberry Pi, SBC, postmarketOS phone)
- an Android phone, through **proot** (no root) or **chroot** (root)
- x86_64 dev machines through qemu-user, for testing only

Deliverables are rootfs tarballs per architecture plus a signed package repository you can add packages to.

## 2. Goals / non-goals

Goals

- Behave like a normal Linux userland: login shell, `/etc`, passwd, package manager, services.
- First-class `aarch64` (arm64-v8a), solid `armv7hf` (armeabi-v7a).
- One-command install on Android without root; chroot fast path when rooted.
- Own signed apk feed, extendable with APKBUILD recipes.
- Small base (< ~50 MB), usable on old phones.

Non-goals

- Shipping a kernel, bootloader or firmware.
- systemd.
- A desktop environment (packages may provide one, but it is not a goal).
- x86 as a supported runtime target (dev/CI only).

## 3. Platforms and architectures

| Architecture | ABI | Target devices | Tier |
| --- | --- | --- | --- |
| `aarch64` | arm64-v8a | Android 9+ phones, Pi 3+/4/5, modern SBCs | Primary |
| `armv7hf` | armeabi-v7a | Older 32-bit phones, Pi 2, cheap SBCs | Supported |
| `armv6` | arm1176 | Pi Zero/1, very old phones | Stretch |

Host environments:

1. **Android + proot** (rootless) - primary mobile path, ptrace-based fake root.
2. **Android + chroot** (rooted) - fast, full semantics.
3. **Native ARM Linux** - extract rootfs over an existing system or use it as a container-like environment.
4. **x86_64 + qemu-user** - CI and development only.

## 4. Technical foundation

- **libc: musl.** Small, static-friendly, and proot-friendly (no `ld.so.preload` games). Provide `gcompat` later for glibc-only binaries.
- **Base bootstrap: Alpine minirootfs**, then rebrand and overlay. Same ABI family (musl + apk), so recipes are reusable while Red Spice keeps its own keys, branding and feed.
- **Package manager: apk-tools.** Fast, multi-arch, signed indexes, works in a proot environment.
- **Coreutils: busybox** by default; GNU coreutils as an optional package. Default shell: busybox ash; bash/zsh/fish as packages.
- **Init/services:** none by default. In proot you don't get PID 1 semantics. For native/chroot use, `rs-svc` wraps runit-style supervision instead of systemd/OpenRC.

## 5. Packaging and repository

- **Format:** `.apk` (Alpine package format), built with `abuild`.
- **Recipes:** `aports/` overlay in this repo. Red Spice-specific packages use the `rs-` prefix (`rs-base`, `rs-svc`, `rs-installer`); upstream names stay untouched.
- **Signing:** repo RSA key made with `abuild-keygen`; the public key ships in the rootfs at `/etc/apk/keys/`.
- **Feed layout** (served from GitHub Pages):

```
https://alexenreal.github.io/red-spice/
├── aarch64/
│   ├── APKINDEX.tar.gz
│   └── *.apk
└── armv7/
    ├── APKINDEX.tar.gz
    └── *.apk
```

- **/etc/apk/repositories:** Red Spice feed first, pinned Alpine upstream second (for packages we don't override).

## 6. Distribution artifacts (per release)

- `red-spice-rootfs-aarch64.tar.zst` / `red-spice-rootfs-armv7.tar.zst`
- `install.sh` - detects host (Termux/Android -> proot; root -> chroot; native -> extract)
- `SHA256SUMS` + signature

## 7. Repo layout (this project)

```
red-spice/
├── README.md
├── PLAN.md
├── LICENSE            (MIT for scripts; per-package licenses in aports)
├── scripts/
│   ├── build-rootfs.sh
│   ├── install.sh
│   └── repo-sign.sh
├── aports/            # package recipes (rs-base, rs-svc, ...)
├── configs/           # rootfs skeleton: /etc overrides, motd, profile
├── docs/
│   ├── architecture.md
│   ├── android.md
│   └── packaging.md
└── .github/workflows/
    ├── build-apk.yml
    ├── build-rootfs.yml
    └── release.yml
```

## 8. CI/CD

- **GitHub Actions.** `ubuntu-24.04-arm` hosted runners build aarch64 natively (free on public repos); armv7 cross-builds with qemu-user-static on `ubuntu-latest`.
- **Jobs:** lint recipes -> build apks -> sign index -> build rootfs -> smoke test (proot + qemu) -> release on tag -> deploy feed to gh-pages.
- Signing keys stay offline; CI uses an encrypted secret for the feed, releases are signed locally.

## 9. Milestones

Status as of v0.2.0:

- **M0 (done):** plan and docs skeleton in `main`.
- **M1 Bootstrap (delivered, on-device check pending):** aarch64 rootfs builder with Red Spice branding, plus `install.sh` for proot/chroot/extract. Not yet verified: opening the shell under proot on a physical phone.
- **M2 Package feed (partial):** aports overlay, gh-pages feed and CI publishing are live; `apk add rs-base rs-svc` resolves from the feed. Index signing falls back to a throwaway key until `ABUILD_KEY`/`ABUILD_KEY_PUB` hold a valid key pair.
- **M3 armv7 (done):** armv7 builds in CI (qemu) and publishes next to aarch64.
- **M4 Services + chroot (partial):** `rs-svc` (runit wrapper) ships as a package; chroot launcher implemented but untested on a rooted device; native mode is extract-only.
- **M5 Hardening (in progress):** v0.1.0 and v0.2.0 released with rootfs tarballs; remaining: device matrix (Android 10-16, several vendors), signed feed, on-device proot verification.

Next up: on-device test, a valid signing key, then M5 hardening.

## 10. Risks and mitigations

| Risk | Mitigation |
| --- | --- |
| proot ptrace overhead | keep base minimal, document expectations |
| Android SELinux / W^X exec restrictions (10+) | rely on proot loader tricks, test on real devices early |
| armv7 being phased out (Android 15+ drops 32-bit) | armv7 targets old devices only, not emulation on new ones |
| musl vs prebuilt glibc binaries | `gcompat` package + docs |
| Store policy if shipped as an app | distribute via Termux, F-Droid, sideload |
| Signing key management | offline key, encrypted CI secret |

## 11. Branding

Name: **Red Spice**. Hostname `redspice`. Prompt `redspice:~#`. Version scheme `0.x` until stable.
