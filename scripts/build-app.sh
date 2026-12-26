#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building VoloDock (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/VoloDock"
BUILD_DIR="$ROOT_DIR/.build/app-assets"
APP_BUNDLE="$ROOT_DIR/dist/VoloDock.app"

mkdir -p "$BUILD_DIR"

echo "==> Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$BUILD_DIR"

echo "==> Assembling dist/VoloDock.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/VoloDock"
chmod +x "$APP_BUNDLE/Contents/MacOS/VoloDock"
cp "$BUILD_DIR/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.volodock.app</string>
    <key>CFBundleName</key>
    <string>VoloDock</string>
    <key>CFBundleDisplayName</key>
    <string>VoloDock</string>
    <key>CFBundleExecutable</key>
    <string>VoloDock</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.2</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAudioCaptureUsageDescription</key>
    <string>VoloDock uses Core Audio Process Taps to control per-app volume, mute, solo, boost, and audio routing without installing a virtual driver.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>VoloDock reads connected Bluetooth audio device battery levels and supports Multi-Bluetooth Sync Listening.</string>
</dict>
</plist>
EOF

echo "==> Ad-hoc signing dist/VoloDock.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Done! App bundle ready at: $APP_BUNDLE"
