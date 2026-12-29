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
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
mount="$stage/mount"
mounted=false
cleanup() {
    if $mounted; then
        hdiutil detach -quiet "$mount" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT

# Use the same filtered bundle for both archives.
zip="Doyi-$version.zip"
mkdir "$stage/root" "$mount"
rsync -a --exclude='.*' --exclude='__MACOSX' "$app" "$stage/root/"
ditto -c -k --norsrc --noextattr --noacl --keepParent "$stage/root/$app" "$stage/$zip"
ln -s /Applications "$stage/root/Applications"

# Build HFS+ without copying host provenance, then clear Finder info before compression.
hdiutil makehybrid -quiet -hfs -hfs-volume-name Doyi -o "$stage/image.dmg" "$stage/root"
hdiutil attach -quiet -readwrite -nobrowse -noautoopen -mountpoint "$mount" "$stage/image.dmg"
mounted=true
xattr -crs "$mount"
codesign --verify --strict "$mount/$app"
hdiutil detach -quiet "$mount"
mounted=false
hdiutil convert -quiet "$stage/image.dmg" -format UDZO -o "$stage/Doyi.dmg"

mv "$stage/Doyi.dmg" "$stage/$zip" dist/
cd dist
shasum -a 256 Doyi.dmg "$zip" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
