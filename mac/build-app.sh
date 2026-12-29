#!/bin/bash
# Builds build/Cuota.app, signed for this Mac only.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
APP=build/Cuota.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Cuota" "$APP/Contents/MacOS/Cuota"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Cuota</string>
  <key>CFBundleIdentifier</key><string>com.vernercodoceo.cuota</string>
  <key>CFBundleName</key><string>Cuota</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

# A development certificate keeps macOS permissions between builds; an ad hoc signature loses them.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Lista: $PWD/$APP"
