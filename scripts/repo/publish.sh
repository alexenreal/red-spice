#!/bin/sh
# publish.sh - merge built packages into the gh-pages package feed and push.
#
# Env:
#   ARTIFACTS        downloaded artifact dir      (default: artifacts)
#   ABUILD_KEY       private key contents        (optional, unsigned when unset)
#   ABUILD_KEY_PUB   public key contents         (optional)
#   GITHUB_TOKEN     token with contents:write   (required)
#   REPO             owner/name                 (required)
#   ALPINE_VERSION   Alpine container tag        (default: 3.25)

set -eu

ARTIFACTS="${ARTIFACTS:-artifacts}"
ALPINE_VERSION="${ALPINE_VERSION:-3.25}"
: "${GITHUB_TOKEN:?GITHUB_TOKEN is required}"
: "${REPO:?REPO is required}"

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
cd "$ROOT"

FEED="$(mktemp -d)"
cleanup() {
	rm -rf "$FEED" 2>/dev/null || sudo -n rm -rf "$FEED" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# start from what is already published
if git fetch -q origin gh-pages --depth=1 2>/dev/null; then
	git archive FETCH_HEAD | tar -x -C "$FEED"
	echo ">> merged existing gh-pages feed"
fi
touch "$FEED/.nojekyll"

# merge freshly built packages, one directory per arch
for d in "$ARTIFACTS"/apks-*; do
	[ -d "$d" ] || continue
	arch="${d##*/apks-}"
	mkdir -p "$FEED/$arch"
	cp "$d"/*.apk "$FEED/$arch/"
	for k in "$d"/*.rsa.pub; do
		[ -e "$k" ] && cp "$k" "$FEED/$arch/"
	done
	echo ">> $arch: added $(ls "$d"/*.apk | wc -l) package(s)"
done

# regenerate and sign indexes
docker run --rm \
	-v "$FEED:/feed" \
	-v "$ROOT/scripts/repo/container-index.sh:/index.sh:ro" \
	-e "ABUILD_KEY=${ABUILD_KEY:-}" \
	-e "ABUILD_KEY_PUB=${ABUILD_KEY_PUB:-}" \
	"alpine:$ALPINE_VERSION" \
	sh /index.sh

# push the feed
cd "$FEED"
git init -q
git checkout -q -b gh-pages
git add -A
git -c user.name="red-spice ci" \
	-c user.email="345626684+alexenreal@users.noreply.github.com" \
	commit -q -m "packages: update feed"
git push -q --force "https://x-access-token:${GITHUB_TOKEN}@github.com/${REPO}.git" gh-pages
echo ">> published to gh-pages"
