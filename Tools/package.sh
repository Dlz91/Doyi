#!/bin/bash
set -euo pipefail

app="Doyi.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid app version: $version" >&2; exit 1; }
if [[ -n "${RELEASE_TAG:-}" && "$RELEASE_TAG" != "v$version" ]]; then
    echo "Tag $RELEASE_TAG does not match the app version v$version" >&2
    exit 1
fi

codesign --verify --strict "$app"
architectures=$(lipo -archs "$app/Contents/MacOS/Doyi")
for arch in arm64 x86_64; do
    [[ " $architectures " == *" $arch "* ]] || { echo "Missing architecture: $arch" >&2; exit 1; }
done
mkdir -p dist
stage=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$stage"' EXIT
name="Doyi-$version"
ditto "$app" "$stage/$app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname Doyi -srcfolder "$stage" -format UDZO "dist/$name.dmg"
ditto -c -k --keepParent "$app" "dist/$name.zip"
cd dist
shasum -a 256 "$name.dmg" "$name.zip" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
