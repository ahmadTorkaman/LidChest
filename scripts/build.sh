#!/bin/bash
# SPDX-License-Identifier: MIT
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-app}
case "$mode" in
  app) output=build/LidChest.app; flags=(-O2) ;;
  tests) output=build/Tests/LidChest.app; flags=(-O2 -DLIDCHEST_TESTS) ;;
  *) echo "Use app or tests" >&2; exit 2 ;;
esac
sdk=$(xcrun --sdk macosx --show-sdk-version)
if (( ${sdk%%.*} < 26 )); then
  echo "Install Xcode or Command Line Tools with the macOS 26 SDK or newer." >&2
  exit 1
fi
mkdir -p "$(dirname "$output")"
# Prepare a fresh bundle, leaving an existing build alone until signing succeeds.
work=$(mktemp -d build/.compile.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
app=$work/LidChest.app
contents=$app/Contents
res=$contents/Resources
mkdir -p "$contents/MacOS" "$res"
cp -X Resources/Info.plist "$contents/Info.plist"
if [[ $mode == tests ]]; then
  plutil -replace CFBundleIdentifier -string local.amadeo.LidChest.tests "$contents/Info.plist"
fi
plutil -lint "$contents/Info.plist"
for file in Hinge.metal Timber.pcm Slides.pcm Break.wav Chord.wav LidChest.icns; do
  cp -X "Resources/$file" "$res/"
done
cp -X LICENSE "$res/LICENSE.txt"
{ cat Resources/Sources.txt; echo; cat Resources/Guitar-Credits.txt; } > "$res/Audio-Credits.txt"
xcrun --sdk macosx clang -arch arm64 -mmacosx-version-min=26.0 -fobjc-arc -fblocks \
  -Werror=unguarded-availability-new "${flags[@]}" -fmacro-prefix-map="$PWD"=. \
  Sources/LidChest.m -o "$contents/MacOS/LidChest" \
  -framework Cocoa -framework AVFoundation -framework QuartzCore -framework ApplicationServices \
  -framework CoreGraphics -framework IOKit -framework ScreenCaptureKit \
  -framework Metal -framework CoreVideo -framework CoreMedia
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
if [[ -L $output ]]; then echo "Refusing to overwrite a symlink" >&2; exit 1; fi
if [[ -e $output ]]; then mv "$output" "$work/previous.app"; fi
mv "$app" "$output"
echo "Built $output for Apple silicon with macOS SDK $sdk"
