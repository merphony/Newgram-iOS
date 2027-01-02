#!/usr/bin/env bash
# Publishes a finished build as a GitHub release and tells installed copies about it.
# Usage: publish_release.sh <folder with Newgram-custom-unsigned.ipa> <build number>
set -euo pipefail
ARTIFACTS="$1"
BUILD="$2"
VERSION="$(python3 -c 'import json; print(json.load(open("versions.json"))["app"])')"
mkdir -p release
cp "$ARTIFACTS/Newgram-custom-unsigned.ipa" "release/Newgram-custom-$BUILD.ipa"
python3 ci/ayugram_integrity.py "release/Newgram-custom-$BUILD.ipa" "$BUILD" > "release/Newgram-custom-$BUILD.integrity.json"
gh release create "build-$BUILD" release/* --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" \
  --title "Newgram iOS $VERSION ($BUILD)" \
  --notes "Unsigned IPA. Sign and install it with Sideloadly, AltStore, SideStore, ESign or Feather."
# update.json tells installed copies about the new build.
python3 - "$BUILD" "$VERSION" <<'PY' > update.b64
import base64, json, os, sys
build, version = sys.argv[1:]
link = f"https://github.com/{os.environ['GITHUB_REPOSITORY']}/releases/download/build-{build}/Newgram-custom-{build}.ipa"
data = {"build": int(build), "version": f"{version} ({build})", "url": "https://t.me/NewgramDesktop", "ipa": {"standard": link, "custom": link}}
print(base64.b64encode((json.dumps(data, indent=2) + "\n").encode()).decode(), end="")
PY
SHA="$(gh api "repos/$GITHUB_REPOSITORY/contents/update.json?ref=main" --jq .sha)"
gh api -X PUT "repos/$GITHUB_REPOSITORY/contents/update.json" -f message="Newgram iOS build $BUILD" \
  -f branch=main -f sha="$SHA" -f content="$(cat update.b64)" > /dev/null
