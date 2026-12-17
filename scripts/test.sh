#!/bin/bash
# SPDX-License-Identifier: MIT
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/build/Tests/LidChest.app"
runner="$app/Contents/MacOS/LidChest"
codesign --verify --strict "$app"
[[ $(lipo -archs "$runner") == arm64 ]]
[[ $(wc -c < "$app/Contents/Resources/Timber.pcm") -eq 399360 ]]
[[ $(wc -c < "$app/Contents/Resources/Slides.pcm") -eq 138240 ]]
for file in Chord.wav Break.wav Hinge.metal LidChest.icns Audio-Credits.txt; do
  test -s "$app/Contents/Resources/$file"
done
shasum -a 256 -c Tests/Assets.sha256
"$runner" --check
if [[ ${1:-} == --ui ]]; then
  work=$(mktemp -d "$PWD/build/Interactive.XXXXXXXX")
  echo "Running interactive tests in $work"
  cd "$work"
  for command in --test-glide --test-fine --test-projection --test-hud --test-controls --verify-controls --test; do
    "$runner" "$command"
  done
fi
