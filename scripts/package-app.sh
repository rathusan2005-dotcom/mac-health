#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$HOME/Applications/Mac Health.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

RAW_VERSION="$(sed -nE 's/.*APP_VERSION[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' Sources/MacHealthApp/AppVersion.swift | head -n 1)"
SHORT_VERSION="${RAW_VERSION#v}"
SHORT_VERSION="${SHORT_VERSION%% *}"
SHORT_VERSION="${SHORT_VERSION:-1.0.0}"

swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)/MacHealthApp"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/MacHealthApp"
chmod +x "$MACOS_DIR/MacHealthApp"
if [ -f "Resources/AppIcon.icns" ]; then
  cp "Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>MacHealthApp</string>
  <key>CFBundleIdentifier</key>
  <string>com.rath.MacHealth</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Mac Health</string>
  <key>CFBundleDisplayName</key>
  <string>Mac Health</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${SHORT_VERSION}</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>Mac Health asks Finder to move admin-owned items to Trash using macOS authentication.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
echo "Packaged: $APP_DIR"
