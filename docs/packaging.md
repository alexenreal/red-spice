# Packaging

Red Spice uses the Alpine package format (`.apk`) and `apk-tools` as the
package manager. Recipes live in `aports/`, one directory per package with an
`APKBUILD`.

## Feed layout

Published on the `gh-pages` branch, served at
`https://alexenreal.github.io/red-spice/`:

```
/
├── aarch64/
│   ├── APKINDEX.tar.gz      (signed)
│   ├── red-spice.rsa.pub    (repo key)
│   └── *.apk
├── armv7/
│   ├── APKINDEX.tar.gz
│   ├── red-spice.rsa.pub
│   └── *.apk
└── noarch/
    └── *.apk               (arch-independent packages, mirrored here)
```

apk appends the architecture to the repository URL itself, so
`/etc/apk/repositories` lists the base URL only:
`https://alexenreal.github.io/red-spice`. Arch-independent packages are
requested from `<base>/noarch/`, which is why the index job mirrors them
there.

The rootfs ships `/etc/apk/repositories` pointing at this feed first, then the
pinned Alpine upstream repositories. `scripts/build-rootfs.sh` also bakes
`rs-base` and `rs-svc` in by default (`EXTRA_PKGS` to change or empty it).

## Adding a package

1. Create `aports/<name>/APKBUILD` (copy `aports/rs-base/APKBUILD` as a start).
2. Build locally:
   ```sh
   ARCH=aarch64 ./scripts/repo/build.sh
   ```
   This runs an Alpine container (docker required), builds every recipe, and
   drops the `.apk` files in `public/<arch>/`.
3. Push. CI rebuilds and publishes the feed.

Red Spice-specific packages use the `rs-` prefix; upstream names stay
untouched.

## Signing key

The feed key signs `APKINDEX.tar.gz`; clients trust it because the public half
ships in the rootfs at `/etc/apk/keys/`.

```sh
# once, on a trusted machine
mkdir -p ~/.abuild && cd ~/.abuild
openssl genrsa -out red-spice.rsa 2048
openssl rsa -in red-spice.rsa -pubout -out red-spice.rsa.pub

# give CI the key pair as repository secrets
gh secret set ABUILD_KEY < red-spice.rsa
gh secret set ABUILD_KEY_PUB < red-spice.rsa.pub
```

Keep `red-spice.rsa` offline. Without the secrets, CI still builds packages
but publishes an unsigned index (installable only with
`--allow-untrusted`).

## Installing from the feed

```sh
apk update
apk add rs-base
```

## One-time repo setup

- Settings -> Pages -> deploy from branch `gh-pages`.
- Add the `ABUILD_KEY` / `ABUILD_KEY_PUB` secrets (see above).

## CI

`.github/workflows/packages.yml` builds `aarch64` natively on
`ubuntu-24.04-arm` and `armv7` under qemu on `ubuntu-latest`, then merges both
into `gh-pages` with regenerated indexes.
