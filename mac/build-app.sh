#!/bin/bash
# Builds build/Quota.app, signed for this Mac only.
#   --install  replaces the one in Applications and opens it
#   --zip      packs a universal, ad hoc signed build/Quota.zip to share
set -euo pipefail
cd "$(dirname "$0")"

BUILD=(swift build -c release)
[[ "${1:-}" == --zip ]] && BUILD+=(--arch arm64 --arch x86_64)
"${BUILD[@]}"
APP=build/Quota.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp AppIcon.icns "$APP/Contents/Resources/"
cp "$("${BUILD[@]}" --show-bin-path)/Quota" "$APP/Contents/MacOS/Quota"
# Debug symbols carry this Mac's folder names.
strip -S -x "$APP/Contents/MacOS/Quota"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Quota</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>com.vernercodoceo.quota</string>
  <key>CFBundleName</key><string>Quota</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.2.0</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

# A development certificate keeps macOS permissions between builds; an ad hoc signature loses them.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
[[ "${1:-}" == --zip ]] && IDENTITY=-
codesign --force --sign "${IDENTITY:--}" "$APP"
if [[ "${1:-}" == --install ]]; then
  pkill -x Quota || true
  rm -rf /Applications/Quota.app
  cp -R "$APP" /Applications/
  open /Applications/Quota.app
  echo "Instalada en /Applications/Quota.app"
elif [[ "${1:-}" == --zip ]]; then
  ditto -c -k --keepParent "$APP" build/Quota.zip
  echo "Lista: $PWD/build/Quota.zip"
else
  echo "Lista: $PWD/$APP"
fi
