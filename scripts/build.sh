#!/bin/bash
# Builds build/Islet.app
set -e
cd "$(dirname "$0")/.."
swift build -c release
app=build/Islet.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/islet" "$app/Contents/MacOS/"
cp Resources/* "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.islet</string>
  <key>CFBundleName</key><string>Islet</string>
  <key>CFBundleExecutable</key><string>islet</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$app" 2>/dev/null
echo "built $app"
