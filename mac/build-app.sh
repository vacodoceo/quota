#!/bin/bash
# Builds build/Quota.app, signed for this Mac only.
#   --install  replaces the one in Applications and opens it
#   --zip      packs a universal, ad hoc signed build/Quota.zip to share, and the build/appcast.xml that announces it to
#              the installed apps. Upload both to a release named after the version.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=0.4.3
# Installed apps only update to a higher number.
BUILD_NUMBER=10
REPO=https://github.com/vacodoceo/quota

BUILD=(swift build -c release)
[[ "${1:-}" == --zip ]] && BUILD+=(--arch arm64 --arch x86_64)
"${BUILD[@]}"
APP=build/Quota.app
SPARKLE=.build/artifacts/sparkle/Sparkle
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp AppIcon.icns "$APP/Contents/Resources/"
cp "$("${BUILD[@]}" --show-bin-path)/Quota" "$APP/Contents/MacOS/Quota"
# Debug symbols carry this Mac's folder names.
strip -S -x "$APP/Contents/MacOS/Quota"

# The parts of Sparkle an app without a sandbox needs.
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
cp -R "$SPARKLE"/Sparkle.xcframework/macos-*/Sparkle.framework "$FRAMEWORK"
for part in XPCServices Headers PrivateHeaders Modules; do rm -rf "$FRAMEWORK/$part" "$FRAMEWORK/Versions/B/$part"; done
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>es</string>
  <key>CFBundleLocalizations</key><array><string>es</string></array>
  <key>CFBundleExecutable</key><string>Quota</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>com.vernercodoceo.quota</string>
  <key>CFBundleName</key><string>Quota</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>SUFeedURL</key><string>$REPO/releases/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key><string>OBAt7JsB19mJ0PewpkEzTstFqeXlZ6CZR97+27BmGe4=</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUAutomaticallyUpdate</key><true/>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>
</dict>
</plist>
PLIST

# A development certificate keeps macOS permissions between builds; an ad hoc signature loses them.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
[[ "${1:-}" == --zip ]] && IDENTITY=-
for part in "$FRAMEWORK/Versions/B/Autoupdate" "$FRAMEWORK/Versions/B/Updater.app" "$FRAMEWORK" "$APP"; do
  codesign --force --sign "${IDENTITY:--}" "$part"
done
if [[ "${1:-}" == --install ]]; then
  pkill -x Quota || true
  rm -rf /Applications/Quota.app
  cp -R "$APP" /Applications/
  open /Applications/Quota.app
  echo "Instalada en /Applications/Quota.app"
elif [[ "${1:-}" == --zip ]]; then
  rm -f build/Quota.zip
  ditto -c -k --keepParent "$APP" build/Quota.zip
  # Signs with the private key in this Mac's keychain, which `generate_keys --account quota` created.
  SIGNATURE=$("$SPARKLE/bin/sign_update" --account quota build/Quota.zip)
  cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Quota</title>
    <item>
      <title>$VERSION</title>
      <link>$REPO/releases/tag/v$VERSION</link>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="$REPO/releases/download/v$VERSION/Quota.zip" type="application/octet-stream" $SIGNATURE/>
    </item>
  </channel>
</rss>
XML
  echo "Listos: $PWD/build/Quota.zip y appcast.xml"
else
  echo "Lista: $PWD/$APP"
fi
