#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP_DIR="$ROOT/build/Meniscus.app"

cd "$ROOT"
echo "Building Meniscus ($CONFIG)..."
swift build -c "$CONFIG"

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_DIR/Meniscus" "$APP_DIR/Contents/MacOS/Meniscus"
cp "$BIN_DIR/meniscus-notify" "$APP_DIR/Contents/MacOS/meniscus-notify"
chmod +x "$APP_DIR/Contents/MacOS/Meniscus" "$APP_DIR/Contents/MacOS/meniscus-notify"

# Bundle unified custom icon pack
if [[ -d "$ROOT/Sources/Meniscus/Resources/Icons" ]]; then
    mkdir -p "$APP_DIR/Contents/Resources/Icons"
    cp "$ROOT/Sources/Meniscus/Resources/Icons/"*.png "$APP_DIR/Contents/Resources/Icons/" 2>/dev/null || true
fi

# Generate macOS AppIcon.icns from custom meniscus.png if present
ICON_SRC="$ROOT/Sources/Meniscus/Resources/Icons/meniscus.png"
if [[ -f "$ICON_SRC" ]] && command -v iconutil >/dev/null 2>&1; then
    ICONSET="$(mktemp -d)/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for sz in 16 32 128 256 512; do
        sips -z "$sz" "$sz" "$ICON_SRC" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null 2>&1 || true
        sz2=$((sz * 2))
        sips -z "$sz2" "$sz2" "$ICON_SRC" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null 2>&1 || true
    done
    iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns" 2>/dev/null || true
    rm -rf "$(dirname "$ICONSET")"
fi

cat > "$APP_DIR/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>Meniscus</string>
    <key>CFBundleIdentifier</key>
    <string>dev.meniscus.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Meniscus</string>
    <key>CFBundleDisplayName</key>
    <string>Meniscus</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

# Sign with stable local "Meniscus Dev" certificate if present (preserves macOS Accessibility TCC across rebuilds);
# fall back to ad-hoc signing if no local certificate exists.
SIGN_ID="$(security find-identity -p codesigning ~/Library/Keychains/login.keychain-db 2>/dev/null | awk '/"Meniscus Dev"/ {print $2; exit}' || true)"
if [[ -n "$SIGN_ID" ]]; then
    codesign --force --deep --sign "$SIGN_ID" "$APP_DIR"
    echo "Signed with stable certificate: Meniscus Dev ($SIGN_ID)"
else
    codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true
    echo "Signed ad-hoc (no 'Meniscus Dev' cert found)"
fi

echo "Built: $APP_DIR"
