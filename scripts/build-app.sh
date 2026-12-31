#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="HeicDrop"
ICON_SRC="$ROOT_DIR/Assets/AppIcon-1024.png"
INFO_PLIST="$ROOT_DIR/Resources/Info.plist"
APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"

if [[ ! -f "$ICON_SRC" ]]; then
    echo "Error: App icon source not found at $ICON_SRC" >&2
    exit 1
fi

if [[ ! -f "$INFO_PLIST" ]]; then
    echo "Error: Info.plist not found at $INFO_PLIST" >&2
    exit 1
fi

# Build release binary (respecting optional SWIFT_BUILD_FLAGS)
SWIFT_ARGS=(-c release)
if [[ -n "${SWIFT_BUILD_FLAGS:-}" ]]; then
    read -r -a EXTRA_FLAGS <<< "$SWIFT_BUILD_FLAGS"
    SWIFT_ARGS+=("${EXTRA_FLAGS[@]}")
fi

echo "Building ${APP_NAME} (release)..."
swift build "${SWIFT_ARGS[@]}"

BIN_DIR="$(swift build "${SWIFT_ARGS[@]}" --show-bin-path)"
EXECUTABLE="$BIN_DIR/$APP_NAME"
if [[ ! -x "$EXECUTABLE" ]]; then
    echo "Error: Built executable not found at $EXECUTABLE" >&2
    exit 1
fi

# Generate AppIcon.icns in a temporary directory
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ICONSET_DIR="$TMP_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"

echo "Generating AppIcon.icns from $ICON_SRC..."
sips -z 16 16     "$ICON_SRC" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
sips -z 32 32     "$ICON_SRC" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$ICON_SRC" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
sips -z 64 64     "$ICON_SRC" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$ICON_SRC" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
sips -z 256 256   "$ICON_SRC" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$ICON_SRC" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
sips -z 512 512   "$ICON_SRC" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$ICON_SRC" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$ICON_SRC" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null

ICNS_OUT="$TMP_DIR/AppIcon.icns"
iconutil -c icns "$ICONSET_DIR" -o "$ICNS_OUT"

# Assemble .app bundle cleanly
echo "Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$EXECUTABLE" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ICNS_OUT" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$INFO_PLIST" "$APP_BUNDLE/Contents/Info.plist"

# Ad-hoc code sign and verify
echo "Signing $APP_BUNDLE (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Verifying code signature..."
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Done: $APP_BUNDLE"
