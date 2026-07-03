#!/bin/zsh
set -eu

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
REPO_DIR="${PROJECT_DIR:h}"
DIST_DIR="$REPO_DIR/dist"
APP_NAME="Dasd Watchdog"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"

cd "$PROJECT_DIR"
swift build -c release

EXECUTABLE_PATH="$(swift build -c release --show-bin-path)/DasdWatchdogMenuBar"

rm -rf "$APP_BUNDLE"
mkdir -p "$DIST_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$EXECUTABLE_PATH" "$APP_BUNDLE/Contents/MacOS/DasdWatchdogMenuBar"
chmod 755 "$APP_BUNDLE/Contents/MacOS/DasdWatchdogMenuBar"

cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>DasdWatchdogMenuBar</string>
  <key>CFBundleIdentifier</key>
  <string>com.local.dasd-watchdog-menubar</string>
  <key>CFBundleName</key>
  <string>Dasd Watchdog</string>
  <key>CFBundleDisplayName</key>
  <string>Dasd Watchdog</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

/usr/bin/xattr -cr "$APP_BUNDLE" 2>/dev/null || true
/usr/bin/xattr -dr com.apple.provenance "$APP_BUNDLE" 2>/dev/null || true
/usr/bin/xattr -d com.apple.FinderInfo "$APP_BUNDLE" 2>/dev/null || true
/usr/bin/xattr -d "com.apple.fileprovider.fpfs#P" "$APP_BUNDLE" 2>/dev/null || true
/usr/bin/codesign --force --sign - "$APP_BUNDLE" >/dev/null
/usr/bin/xattr -dr com.apple.provenance "$APP_BUNDLE" 2>/dev/null || true
/usr/bin/xattr -d com.apple.FinderInfo "$APP_BUNDLE" 2>/dev/null || true
/usr/bin/xattr -d "com.apple.fileprovider.fpfs#P" "$APP_BUNDLE" 2>/dev/null || true
echo "$APP_BUNDLE"
