#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Nailong Cursor"
EXECUTABLE_NAME="NailongCursor"
BUNDLE_ID="com.nailong.cursor"
VERSION="${VERSION:-1.0.0}"
MIN_MACOS="12.0"

BUILD_DIR="$ROOT_DIR/build"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

MAKE_DMG=false
MAKE_ZIP=false
INSTALL_APP=false

for arg in "$@"; do
    case "$arg" in
        --dmg) MAKE_DMG=true ;;
        --zip) MAKE_ZIP=true ;;
        --install) INSTALL_APP=true ;;
        --all) MAKE_DMG=true; MAKE_ZIP=true ;;
        -h|--help)
            cat <<EOF
Usage: ./scripts/build.sh [options]

Options:
  --dmg       Package dist/Nailong-Cursor-macOS-Universal.dmg
  --zip       Package dist/Nailong-Cursor-macOS-Universal.zip
  --all       Build .app, .dmg, and .zip
  --install   Copy built .app into /Applications/

Environment:
  VERSION     App version string (default: 1.0.0)
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

echo "==> Building ${APP_NAME} v${VERSION} (Universal: arm64 + x86_64)..."

rm -rf "$BUILD_DIR" "$APP_BUNDLE"
mkdir -p "$BUILD_DIR" "$MACOS_DIR" "$RESOURCES_DIR"

SWIFT_SOURCES=(
    "$ROOT_DIR/Sources/NailongCursor/CGSBridge.swift"
    "$ROOT_DIR/Sources/NailongCursor/WindowsCursorParser.swift"
    "$ROOT_DIR/Sources/NailongCursor/CursorMapping.swift"
    "$ROOT_DIR/Sources/NailongCursor/CursorEngine.swift"
    "$ROOT_DIR/Sources/NailongCursor/LoginItemManager.swift"
    "$ROOT_DIR/Sources/NailongCursor/AppDelegate.swift"
    "$ROOT_DIR/Sources/NailongCursor/main.swift"
)

SDK_PATH="$(xcrun --show-sdk-path)"
COMPILE_FLAGS=(
    -O
    -sdk "$SDK_PATH"
    -framework AppKit
    -framework CoreGraphics
    -framework ImageIO
    -framework Foundation
)

echo "  -> Compiling arm64..."
swiftc -target "arm64-apple-macosx${MIN_MACOS}" "${COMPILE_FLAGS[@]}" "${SWIFT_SOURCES[@]}" -o "$BUILD_DIR/${EXECUTABLE_NAME}-arm64"

echo "  -> Compiling x86_64..."
swiftc -target "x86_64-apple-macosx${MIN_MACOS}" "${COMPILE_FLAGS[@]}" "${SWIFT_SOURCES[@]}" -o "$BUILD_DIR/${EXECUTABLE_NAME}-x86_64"

echo "  -> Creating Universal binary via lipo..."
lipo -create \
    "$BUILD_DIR/${EXECUTABLE_NAME}-arm64" \
    "$BUILD_DIR/${EXECUTABLE_NAME}-x86_64" \
    -output "$MACOS_DIR/${EXECUTABLE_NAME}"
chmod +x "$MACOS_DIR/${EXECUTABLE_NAME}"

echo "  -> Bundling Cursors assets..."
cp -R "$ROOT_DIR/Cursors" "$RESOURCES_DIR/Cursors"

echo "  -> Generating AppIcon.icns..."
python3 "$ROOT_DIR/scripts/make_icon.py" "$ROOT_DIR/Cursors/Arrow.cur" "$RESOURCES_DIR/AppIcon.icns"

echo "  -> Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${EXECUTABLE_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>${MIN_MACOS}</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License</string>
</dict>
</plist>
EOF

echo "  -> Ad-hoc signing app bundle..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Built: $APP_BUNDLE"
file "$MACOS_DIR/${EXECUTABLE_NAME}"

if $MAKE_ZIP; then
    ZIP_PATH="$DIST_DIR/Nailong-Cursor-v${VERSION}-macOS-Universal.zip"
    rm -f "$ZIP_PATH"
    echo "==> Packaging ZIP: $ZIP_PATH"
    ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
fi

if $MAKE_DMG; then
    DMG_PATH="$DIST_DIR/Nailong-Cursor-v${VERSION}-macOS-Universal.dmg"
    DMG_STAGE="$BUILD_DIR/dmg_stage"
    rm -rf "$DMG_STAGE" "$DMG_PATH"
    mkdir -p "$DMG_STAGE"
    cp -R "$APP_BUNDLE" "$DMG_STAGE/"
    ln -s /Applications "$DMG_STAGE/Applications"
    echo "==> Packaging DMG: $DMG_PATH"
    hdiutil create \
        -volname "$APP_NAME" \
        -srcfolder "$DMG_STAGE" \
        -ov -format UDZO \
        "$DMG_PATH"
fi

if $INSTALL_APP; then
    echo "==> Installing to /Applications/${APP_NAME}.app"
    rm -rf "/Applications/${APP_NAME}.app"
    cp -R "$APP_BUNDLE" "/Applications/${APP_NAME}.app"
    echo "Installed! Launch via Spotlight or: open \"/Applications/${APP_NAME}.app\""
fi

echo "==> Done!"
