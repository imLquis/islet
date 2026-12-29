#!/bin/bash
# Quits islet and starts SketchyBar again
cd "$(dirname "$0")/.." || exit 1
build/Islet.app/Contents/MacOS/islet quit
sleep 1 # it puts the window gaps back first
brew services start sketchybar
