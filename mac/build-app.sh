#!/bin/bash
# Builds build/Quota.app, signed for this Mac only. With --install, replaces the one in Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
APP=build/Quota.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Quota" "$APP/Contents/MacOS/Quota"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Quota</string>
  <key>CFBundleIdentifier</key><string>com.vernercodoceo.quota</string>
  <key>CFBundleName</key><string>Quota</string>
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
if [[ "${1:-}" == --install ]]; then
  pkill -x Quota || true
  rm -rf /Applications/Quota.app
  cp -R "$APP" /Applications/
  open /Applications/Quota.app
  echo "Instalada en /Applications/Quota.app"
else
  echo "Lista: $PWD/$APP"
fi
