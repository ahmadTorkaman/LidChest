#!/bin/bash
# SPDX-License-Identifier: MIT
set -euo pipefail
cd "$(dirname "$0")/.."
to="$HOME/Applications/LidChest.app"
if [[ -e "$to" || -L "$to" || -e /Applications/LidChest.app ]]; then
  echo "An installed copy already exists. Quit LidChest and replace it manually with build/LidChest.app." >&2
  exit 1
fi
mkdir -p "$HOME/Applications"
ditto build/LidChest.app "$to"
codesign --verify --strict "$to"
echo "Installed $to. Open LidChest in Finder to start it."
