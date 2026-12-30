#!/bin/bash
# Builds build/Islet.app
set -e
cd "$(dirname "$0")/.."
swift build -c release
app=build/Islet.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/islet" "$app/Contents/MacOS/"
cp -R Resources/* "$app/Contents/Resources/"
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
  <key>NSRemindersFullAccessUsageDescription</key>
  <string>islet shows your open reminders in the dashboard, and ticks them off when you click them.</string>
  <key>NSCalendarsFullAccessUsageDescription</key>
  <string>islet shows your current and next event, and today's events, in the bar.</string>
  <key>NSLocationUsageDescription</key>
  <string>macOS only shows the names of Wi-Fi networks to apps that may know your location. islet does not use the location itself.</string>
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>macOS only shows the names of Wi-Fi networks to apps that may know your location. islet does not use the location itself.</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>islet shows your Bluetooth devices in the control center, and connects them when you click them.</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>islet shows and controls the song that Music plays, and asks macOS to log out, restart or shut down when you choose so.</string>
</dict></plist>
P
# With a certificate, macOS remembers the Calendar and Music permissions from build to build.
# Without one (-) it asks again after each.
identity="$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/ { print $2; exit }')"
codesign --force --sign "${identity:--}" "$app"
echo "built $app"
