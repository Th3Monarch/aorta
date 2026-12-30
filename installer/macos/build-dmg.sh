#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-0.1.0}"
DIST_DIR="${2:-dist}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

CLIENT_BIN="$REPO_ROOT/$DIST_DIR/aorta"
SERVER_BIN="$REPO_ROOT/$DIST_DIR/aorta-server"

if [[ ! -f "$CLIENT_BIN" || ! -f "$SERVER_BIN" ]]; then
  echo "ERROR: Missing release binaries in $REPO_ROOT/$DIST_DIR (expected aorta and aorta-server)." >&2
  exit 1
fi

ARCH="$(uname -m)"
case "$ARCH" in
  arm64|aarch64) ARCH_TAG="arm64" ;;
  x86_64) ARCH_TAG="x86_64" ;;
  *) ARCH_TAG="$ARCH" ;;
esac

OUT_DMG="$REPO_ROOT/$DIST_DIR/Aorta-${VERSION}-macos-${ARCH_TAG}.dmg"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

APP_DIR="$WORK_DIR/Aorta.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
mkdir -p "$MACOS" "$RESOURCES/assets/pack" "$RESOURCES/assets/backgrounds" "$RESOURCES/fonts"

echo "[1/5] Assembling Aorta.app bundle..."
cp "$CLIENT_BIN" "$MACOS/aorta"
cp "$SERVER_BIN" "$MACOS/aorta-server"
chmod +x "$MACOS/aorta" "$MACOS/aorta-server"

cat > "$MACOS/aorta-local" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
APP_MACOS="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="${AORTA_DATA_DIR:-$HOME/Library/Application Support/Aorta}"
mkdir -p "$DATA_DIR/uploads"

export AORTA_HOST="${AORTA_HOST:-127.0.0.1}"
export AORTA_PORT="${AORTA_PORT:-8787}"
export AORTA_INVITE="${AORTA_INVITE:-aorta-dev}"
export AORTA_DB="${AORTA_DB:-$DATA_DIR/aorta.db}"
export AORTA_UPLOADS_DIR="${AORTA_UPLOADS_DIR:-$DATA_DIR/uploads}"

HEALTH_HOST="$AORTA_HOST"
if [[ "$HEALTH_HOST" == "0.0.0.0" ]]; then
  HEALTH_HOST="127.0.0.1"
fi

SRV_PID=""
cleanup() {
  if [[ -n "$SRV_PID" ]] && kill -0 "$SRV_PID" 2>/dev/null; then
    kill "$SRV_PID" 2>/dev/null || true
    wait "$SRV_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

if ! curl -fsS "http://${HEALTH_HOST}:${AORTA_PORT}/api/health" >/dev/null 2>&1; then
  "$APP_MACOS/aorta-server" >"$DATA_DIR/server.log" 2>&1 &
  SRV_PID=$!
  for _ in $(seq 1 34); do
    if ! kill -0 "$SRV_PID" 2>/dev/null; then
      echo "ERROR: aorta-server exited early. Check $DATA_DIR/server.log" >&2
      exit 1
    fi
    if curl -fsS "http://${HEALTH_HOST}:${AORTA_PORT}/api/health" >/dev/null 2>&1; then
      break
    fi
    sleep 0.15
  done
fi

"$APP_MACOS/aorta" "$@"
EOF
chmod +x "$MACOS/aorta-local"

for img in aorta-mark.png aorta-backdrop.png aorta-guild-banner.png; do
  cp "$REPO_ROOT/assets/$img" "$RESOURCES/assets/$img"
done
cp "$REPO_ROOT/assets/pack/"*.png "$RESOURCES/assets/pack/"
cp "$REPO_ROOT/assets/backgrounds/"*.png "$RESOURCES/assets/backgrounds/"
cp "$REPO_ROOT/fonts/"*.ttf "$RESOURCES/fonts/"
cp "$REPO_ROOT/fonts/"*-OFL.txt "$RESOURCES/fonts/"
cp "$REPO_ROOT/Caddyfile" "$RESOURCES/Caddyfile"

echo "[2/5] Generating Aorta.icns from aorta-mark.png..."
ICONSET="$WORK_DIR/Aorta.iconset"
mkdir -p "$ICONSET"
SRC_ICON="$REPO_ROOT/assets/aorta-mark.png"
sips -z 16 16     "$SRC_ICON" --out "$ICONSET/icon_16x16.png"      >/dev/null
sips -z 32 32     "$SRC_ICON" --out "$ICONSET/icon_16x16@2x.png"   >/dev/null
sips -z 32 32     "$SRC_ICON" --out "$ICONSET/icon_32x32.png"      >/dev/null
sips -z 64 64     "$SRC_ICON" --out "$ICONSET/icon_32x32@2x.png"   >/dev/null
sips -z 128 128   "$SRC_ICON" --out "$ICONSET/icon_128x128.png"    >/dev/null
sips -z 256 256   "$SRC_ICON" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$SRC_ICON" --out "$ICONSET/icon_256x256.png"    >/dev/null
sips -z 512 512   "$SRC_ICON" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$SRC_ICON" --out "$ICONSET/icon_512x512.png"    >/dev/null
sips -z 1024 1024 "$SRC_ICON" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$RESOURCES/Aorta.icns"

echo "[3/5] Writing Info.plist and ad-hoc signing..."
cat > "$CONTENTS/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>Aorta</string>
  <key>CFBundleDisplayName</key>
  <string>Aorta</string>
  <key>CFBundleIdentifier</key>
  <string>io.github.th3monarch.aorta</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleExecutable</key>
  <string>aorta</string>
  <key>CFBundleIconFile</key>
  <string>Aorta.icns</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSMicrophoneUsageDescription</key>
  <string>Aorta uses your microphone for voice chat channels.</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>Aorta Invite Link</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>aorta</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR"

echo "[4/5] Staging DMG contents..."
DMG_STAGE="$WORK_DIR/dmg-stage"
mkdir -p "$DMG_STAGE"
cp -R "$APP_DIR" "$DMG_STAGE/Aorta.app"
ln -s /Applications "$DMG_STAGE/Applications"
cp "$RESOURCES/Aorta.icns" "$DMG_STAGE/.VolumeIcon.icns"

cat > "$DMG_STAGE/Install Notes.txt" <<EOF
Aorta ${VERSION} for macOS (${ARCH_TAG})
========================================

1. Drag Aorta.app into the Applications folder.
2. First launch (unsigned open-source build):
   - Right-click Aorta.app -> Open, OR run:
     xattr -dr com.apple.quarantine /Applications/Aorta.app
3. Local self-hosted server + client launcher:
   /Applications/Aorta.app/Contents/MacOS/aorta-local
   Data is stored in: ~/Library/Application Support/Aorta/

Note: macOS currently compiles with a safe POSIX audio stub (no live voice I/O yet).
Source & docs: https://github.com/Th3Monarch/aorta
EOF

echo "[5/5] Building and verifying $OUT_DMG..."
rm -f "$OUT_DMG"
hdiutil create -volname "Aorta ${VERSION}" -srcfolder "$DMG_STAGE" -ov -format UDZO "$OUT_DMG"
hdiutil verify "$OUT_DMG"
ls -lh "$OUT_DMG"
