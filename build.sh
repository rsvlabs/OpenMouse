#!/bin/bash
# Builds OpenMouse.app from source and signs it locally (ad-hoc, no Apple account).
# Usage: ./build.sh            -> builds ./build/OpenMouse.app
#        ./build.sh install    -> also copies it to ~/Applications
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/OpenMouse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/OpenMouse "$APP/Contents/MacOS/OpenMouse"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.openmouse</string>
  <key>CFBundleName</key><string>OpenMouse</string>
  <key>CFBundleExecutable</key><string>OpenMouse</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - --identifier local.openmouse "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
  mkdir -p ~/Applications
  rm -rf ~/Applications/OpenMouse.app
  cp -R "$APP" ~/Applications/
  echo "Installed to ~/Applications/OpenMouse.app"
fi
