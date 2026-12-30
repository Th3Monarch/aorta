#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-0.2.0}"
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
DEB_ARCH="amd64"
if [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]]; then
  DEB_ARCH="arm64"
fi

OUT_DEB="$REPO_ROOT/$DIST_DIR/Aorta-${VERSION}-linux-${ARCH}.deb"
OUT_TAR="$REPO_ROOT/$DIST_DIR/Aorta-${VERSION}-linux-${ARCH}.tar.gz"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# Helper script content shared between .deb and .tar.gz
write_local_launcher() {
  local dest="$1"
  cat > "$dest" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="${AORTA_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aorta}"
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

HEALTH_OK=0
if command -v curl >/dev/null 2>&1; then
  if curl -fsS "http://${HEALTH_HOST}:${AORTA_PORT}/api/health" >/dev/null 2>&1; then
    HEALTH_OK=1
  fi
fi

if [[ "$HEALTH_OK" -eq 0 ]]; then
  "$SELF_DIR/aorta-server" >"$DATA_DIR/server.log" 2>&1 &
  SRV_PID=$!
  for _ in $(seq 1 34); do
    if ! kill -0 "$SRV_PID" 2>/dev/null; then
      echo "ERROR: aorta-server exited early. Check $DATA_DIR/server.log" >&2
      exit 1
    fi
    if command -v curl >/dev/null 2>&1; then
      if curl -fsS "http://${HEALTH_HOST}:${AORTA_PORT}/api/health" >/dev/null 2>&1; then
        break
      fi
    fi
    sleep 0.15
  done
fi

"$SELF_DIR/aorta" "$@"
EOF
  chmod 0755 "$dest"
}

copy_resources() {
  local res_dir="$1"
  mkdir -p "$res_dir/assets/pack" "$res_dir/assets/backgrounds" "$res_dir/fonts"
  for img in aorta-mark.png aorta-backdrop.png aorta-guild-banner.png; do
    cp "$REPO_ROOT/assets/$img" "$res_dir/assets/$img"
  done
  cp "$REPO_ROOT/assets/pack/"*.png "$res_dir/assets/pack/"
  cp "$REPO_ROOT/assets/backgrounds/"*.png "$res_dir/assets/backgrounds/"
  cp "$REPO_ROOT/fonts/"*.ttf "$res_dir/fonts/"
  cp "$REPO_ROOT/fonts/"*-OFL.txt "$res_dir/fonts/"
  cp "$REPO_ROOT/Caddyfile" "$res_dir/Caddyfile"
}

# 1. Build .deb package
echo "[1/3] Building Debian package $OUT_DEB..."
DEB_ROOT="$WORK_DIR/deb-pkg"
mkdir -p \
  "$DEB_ROOT/DEBIAN" \
  "$DEB_ROOT/usr/bin" \
  "$DEB_ROOT/usr/share/aorta" \
  "$DEB_ROOT/usr/share/applications" \
  "$DEB_ROOT/usr/share/icons/hicolor/256x256/apps"

cp "$CLIENT_BIN" "$DEB_ROOT/usr/bin/aorta"
cp "$SERVER_BIN" "$DEB_ROOT/usr/bin/aorta-server"
chmod 0755 "$DEB_ROOT/usr/bin/aorta" "$DEB_ROOT/usr/bin/aorta-server"
write_local_launcher "$DEB_ROOT/usr/bin/aorta-local"
copy_resources "$DEB_ROOT/usr/share/aorta"
cp "$REPO_ROOT/assets/aorta-mark.png" "$DEB_ROOT/usr/share/icons/hicolor/256x256/apps/aorta.png"

cat > "$DEB_ROOT/usr/share/applications/aorta.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Aorta
Comment=Native GPU chat and voice desktop app built 100% in Blood
Exec=/usr/bin/aorta %u
Icon=aorta
Terminal=false
Categories=Network;Chat;InstantMessaging;
MimeType=x-scheme-handler/aorta;
Actions=LocalServer;

[Desktop Action LocalServer]
Name=Start Local Server + Aorta
Exec=/usr/bin/aorta-local %u
EOF

cat > "$DEB_ROOT/DEBIAN/control" <<EOF
Package: aorta
Version: ${VERSION}
Section: net
Priority: optional
Architecture: ${DEB_ARCH}
Maintainer: Th3Monarch <th3k1ng5487@gmail.com>
Homepage: https://github.com/Th3Monarch/aorta
Depends: libc6, libfreetype6, libharfbuzz0b, libfontconfig1, libxkbcommon0, libdbus-1-3
Description: Native GPU chat and voice desktop app built 100% in Blood
 Aorta is a lightweight, self-hosted Discord-style chat and voice client
 rendered directly on the GPU (wgpu/Vulkan on Linux) with zero Electron
 and zero JavaScript runtime.
EOF

cat > "$DEB_ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
chmod 0755 /usr/bin/aorta /usr/bin/aorta-server /usr/bin/aorta-local || true
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
exit 0
EOF
chmod 0755 "$DEB_ROOT/DEBIAN/postinst"

cat > "$DEB_ROOT/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
exit 0
EOF
chmod 0755 "$DEB_ROOT/DEBIAN/postrm"

rm -f "$OUT_DEB"
dpkg-deb --root-owner-group --build "$DEB_ROOT" "$OUT_DEB"
dpkg-deb --info "$OUT_DEB"

# 2. Build universal tarball with branded interactive installer
echo "[2/3] Building universal tarball $OUT_TAR..."
TAR_NAME="aorta-${VERSION}-linux-${ARCH}"
TAR_ROOT="$WORK_DIR/$TAR_NAME"
mkdir -p "$TAR_ROOT/bin" "$TAR_ROOT/share/aorta" "$TAR_ROOT/icons"

cp "$CLIENT_BIN" "$TAR_ROOT/bin/aorta"
cp "$SERVER_BIN" "$TAR_ROOT/bin/aorta-server"
chmod 0755 "$TAR_ROOT/bin/aorta" "$TAR_ROOT/bin/aorta-server"
write_local_launcher "$TAR_ROOT/bin/aorta-local"
copy_resources "$TAR_ROOT/share/aorta"
cp "$REPO_ROOT/assets/aorta-mark.png" "$TAR_ROOT/icons/aorta.png"

cat > "$TAR_ROOT/aorta.desktop.in" <<'EOF'
[Desktop Entry]
Type=Application
Name=Aorta
Comment=Native GPU chat and voice desktop app built 100% in Blood
Exec=@PREFIX@/bin/aorta %u
Icon=aorta
Terminal=false
Categories=Network;Chat;InstantMessaging;
MimeType=x-scheme-handler/aorta;
Actions=LocalServer;

[Desktop Action LocalServer]
Name=Start Local Server + Aorta
Exec=@PREFIX@/bin/aorta-local %u
EOF

cat > "$TAR_ROOT/install.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

RED='\033[1;38;2;255;45;85m'
ROSE='\033[0;38;2;232;180;160m'
MUTED='\033[0;37m'
GREEN='\033[1;32m'
RESET='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="user"
PREFIX=""
UNINSTALL=0

usage() {
  cat <<USAGE
Aorta Linux Installer
Usage: ./install.sh [--user | --system | --prefix <DIR>] [--uninstall]
  --user         Install for current user into \$HOME/.local (default)
  --system       Install system-wide into /usr/local (requires sudo/root)
  --prefix DIR   Install into custom prefix directory
  --uninstall    Remove installed Aorta files from target prefix
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) MODE="user"; shift ;;
    --system) MODE="system"; shift ;;
    --prefix) PREFIX="${2:-}"; shift 2 ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$PREFIX" ]]; then
  if [[ "$MODE" == "system" ]]; then
    PREFIX="/usr/local"
  else
    PREFIX="$HOME/.local"
  fi
fi

if [[ "$MODE" == "system" && "$PREFIX" == "/usr/local" ]]; then
  DESKTOP_DIR="/usr/share/applications"
  ICON_DIR="/usr/share/icons/hicolor/256x256/apps"
else
  DESKTOP_DIR="$PREFIX/share/applications"
  ICON_DIR="$PREFIX/share/icons/hicolor/256x256/apps"
fi

echo -e "${RED}"
cat <<'ART'
    ___    ____  ____  _________ 
   /   |  / __ \/ __ \/_  __/   |
  / /| | / / / / /_/ / / / / /| |
 / ___ |/ /_/ / _, _/ / / / ___ |
/_/  |_|\____/_/ |_| /_/ /_/  |_|
ART
echo -e "${ROSE}  Native GPU Chat & Voice — Built 100% in Blood${RESET}"
echo ""

if [[ "$UNINSTALL" -eq 1 ]]; then
  echo -e "${MUTED}Removing Aorta from ${PREFIX}...${RESET}"
  rm -f "$PREFIX/bin/aorta" "$PREFIX/bin/aorta-server" "$PREFIX/bin/aorta-local"
  rm -rf "$PREFIX/share/aorta"
  rm -f "$DESKTOP_DIR/aorta.desktop"
  rm -f "$ICON_DIR/aorta.png"
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true
  fi
  echo -e "${GREEN}✓ Aorta uninstalled cleanly.${RESET}"
  exit 0
fi

echo -e "${MUTED}Installing Aorta into ${PREFIX}...${RESET}"
mkdir -p "$PREFIX/bin" "$PREFIX/share/aorta" "$DESKTOP_DIR" "$ICON_DIR"

cp "$SCRIPT_DIR/bin/aorta" "$PREFIX/bin/aorta"
cp "$SCRIPT_DIR/bin/aorta-server" "$PREFIX/bin/aorta-server"
cp "$SCRIPT_DIR/bin/aorta-local" "$PREFIX/bin/aorta-local"
chmod 0755 "$PREFIX/bin/aorta" "$PREFIX/bin/aorta-server" "$PREFIX/bin/aorta-local"

rm -rf "$PREFIX/share/aorta"
cp -R "$SCRIPT_DIR/share/aorta" "$PREFIX/share/aorta"
cp "$SCRIPT_DIR/icons/aorta.png" "$ICON_DIR/aorta.png"

sed "s|@PREFIX@|$PREFIX|g" "$SCRIPT_DIR/aorta.desktop.in" > "$DESKTOP_DIR/aorta.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true
fi
if command -v xdg-mime >/dev/null 2>&1; then
  xdg-mime default aorta.desktop x-scheme-handler/aorta >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f "$(dirname "$(dirname "$ICON_DIR")")" >/dev/null 2>&1 || true
fi

echo -e "${GREEN}✓ Installed successfully!${RESET}"
echo "  Run client:          $PREFIX/bin/aorta"
echo "  Run local + server:  $PREFIX/bin/aorta-local"
echo "  Run server only:     $PREFIX/bin/aorta-server"
echo "  Uninstall:           $SCRIPT_DIR/uninstall.sh --prefix \"$PREFIX\""

case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *) echo -e "${ROSE}Note:${RESET} Add $PREFIX/bin to your PATH to launch 'aorta' from any terminal." ;;
esac
EOF
chmod 0755 "$TAR_ROOT/install.sh"

cat > "$TAR_ROOT/uninstall.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/install.sh" --uninstall "$@"
EOF
chmod 0755 "$TAR_ROOT/uninstall.sh"

cat > "$TAR_ROOT/README.txt" <<EOF
Aorta ${VERSION} for Linux (${ARCH})
====================================

Install for current user (~/.local):
  ./install.sh

Install system-wide (/usr/local):
  sudo ./install.sh --system

Custom prefix:
  ./install.sh --prefix /opt/aorta

Uninstall:
  ./uninstall.sh

Note: Linux currently compiles with a safe POSIX audio stub (no live voice I/O yet).
Source & docs: https://github.com/Th3Monarch/aorta
EOF

rm -f "$OUT_TAR"
tar -C "$WORK_DIR" -czf "$OUT_TAR" "$TAR_NAME"

# 3. Smoke-test install.sh & uninstall.sh
echo "[3/3] Smoke-testing install.sh and uninstall.sh..."
SMOKE_DIR="$WORK_DIR/smoke-prefix"
bash "$TAR_ROOT/install.sh" --prefix "$SMOKE_DIR"
test -x "$SMOKE_DIR/bin/aorta"
test -x "$SMOKE_DIR/bin/aorta-server"
test -x "$SMOKE_DIR/bin/aorta-local"
test -f "$SMOKE_DIR/share/aorta/assets/aorta-mark.png"
test -f "$SMOKE_DIR/share/aorta/fonts/geist-regular.ttf"
test -f "$SMOKE_DIR/share/applications/aorta.desktop"
test -f "$SMOKE_DIR/share/icons/hicolor/256x256/apps/aorta.png"
bash "$TAR_ROOT/uninstall.sh" --prefix "$SMOKE_DIR"
test ! -e "$SMOKE_DIR/bin/aorta"
test ! -e "$SMOKE_DIR/share/aorta"
ls -lh "$OUT_DEB" "$OUT_TAR"
