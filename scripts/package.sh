#!/bin/bash
# SPDX-License-Identifier: MIT
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/LidChest.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="LidChest-$version-arm64"
codesign --verify --strict "$app"
mkdir -p dist
work=$(mktemp -d build/.image.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
mkdir "$work/volume"
ditto --noextattr "$app" "$work/volume/LidChest.app"
ln -s /Applications "$work/volume/Applications"
cp -X docs/Install.txt "$work/volume/Read Me.txt"
cp -X "$app/Contents/Resources/Audio-Credits.txt" "$work/volume/Audio Credits.txt"
cp -X LICENSE "$work/volume/LICENSE.txt"
hdiutil create -quiet -volname LidChest -fs HFS+ -srcfolder "$work/volume" -format UDZO "$work/$name.dmg"
hdiutil verify -quiet "$work/$name.dmg"
mv "$work/$name.dmg" dist/
cd dist
shasum -a 256 "$name.dmg" > SHA256SUMS
echo "Created dist/$name.dmg"
