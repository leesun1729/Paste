#!/bin/bash
set -e

APP_NAME="Paste"
BUNDLE_ID="com.paste.clipboard"
VERSION="2.0.0"
BUILD_DIR="desktop-native/.build/release"
APP_BUNDLE="$APP_NAME.app"
RESOURCES="desktop-native/Sources/Paste/Resources"
SDKS_DIR="$(xcode-select -p)/SDKs"

# The macOS 27 SDK exposes SwiftUI property wrappers as macros that are not shipped
# with the Command Line Tools. Build against the macOS 26.5 SDK when available
# (it still contains the Liquid Glass APIs, introduced in macOS 26).
SDK_ARG=""
if [ -d "$SDKS_DIR/MacOSX26.5.sdk" ]; then
  SDK_ARG="--sdk $SDKS_DIR/MacOSX26.5.sdk"
fi

# Verify resources exist
for f in AppIcon.icns AppIcon.png StatusBarIcon.png; do
  if [ ! -f "$RESOURCES/$f" ]; then
    echo "❌ Missing resource: $RESOURCES/$f"
    exit 1
  fi
done

echo "🔨 Building $APP_NAME..."
cd desktop-native
swift build -c release $SDK_ARG
cd ..

echo "📦 Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Binary
cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/"

# Info.plist
cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Icons & resources
cp "$RESOURCES/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/"
cp "$RESOURCES/AppIcon.png" "$APP_BUNDLE/Contents/Resources/"
cp "$RESOURCES/StatusBarIcon.png" "$APP_BUNDLE/Contents/Resources/"

# Code sign (ad-hoc, prevents "damaged" error on download)
echo "🔏 Signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✅ $APP_BUNDLE created ($(du -sh "$APP_BUNDLE" | cut -f1))"

# DMG
echo "💿 Creating $APP_NAME.dmg..."
STAGING=$(mktemp -d)
RW_DMG="$STAGING.rw.dmg"
cp -R "$APP_BUNDLE" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
# Build a read-write image first so the custom volume icon attribute can be set
# on the mounted volume root, then convert to a compressed DMG.
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDRW "$RW_DMG" >/dev/null
MOUNT_DIR=$(hdiutil attach -nobrowse -readwrite -noverify -noautoopen "$RW_DMG" | grep -o '/Volumes/.*' | tail -1)
if [ -n "$MOUNT_DIR" ] && [ -d "$MOUNT_DIR" ]; then
  cp "$RESOURCES/AppIcon.icns" "$MOUNT_DIR/.VolumeIcon.icns"
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$MOUNT_DIR"
  fi
  sync
  hdiutil detach "$MOUNT_DIR" -quiet
fi
hdiutil convert "$RW_DMG" -format UDZO -o "$APP_NAME.dmg" -ov >/dev/null
rm -rf "$STAGING" "$RW_DMG"

echo "✅ $APP_NAME.dmg created ($(du -sh "$APP_NAME.dmg" | cut -f1))"
echo ""
echo "To install: open $APP_NAME.dmg, drag Paste to Applications"
echo "Then grant Accessibility permission in System Settings → Privacy & Security → Accessibility"
