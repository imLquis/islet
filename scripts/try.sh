#!/bin/bash
# Swaps SketchyBar for islet. Undo with scripts/back.sh.
cd "$(dirname "$0")/.." || exit 1
[ -d build/Islet.app ] || scripts/build.sh || exit 1
brew services stop sketchybar
open -g build/Islet.app
echo "Switch layouts: $PWD/build/Islet.app/Contents/MacOS/islet layout next"
