<div align="center">

<img src="docs/banner.jpg" alt="Aorta — native chat &amp; voice built with Blood" width="100%" />

# Aorta

**Native GPU Discord-style chat & voice desktop app built 100% in [Blood](https://github.com/anomalyco/blood).**

[![CI](https://github.com/Th3Monarch/aorta/actions/workflows/ci.yml/badge.svg)](https://github.com/Th3Monarch/aorta/actions/workflows/ci.yml)
![Blood](https://img.shields.io/badge/Blood-v0.0.26-C52B4A?style=flat&logoColor=white)
![Platforms](https://img.shields.io/badge/Platforms-Windows%20%7C%20macOS%20%7C%20Linux-1A1015?style=flat)
![i18n](https://img.shields.io/badge/i18n-ES%20%7C%20EN%20%7C%20PT%20%7C%20FR%20%7C%20DE-E8B4A0?style=flat)

No Electron. No browser runtime. Native GPU rendering (`D3D12` · `Metal` · `wgpu/Vulkan`), SQLite persistence, WebSockets, real-time voice audio, and 5-language i18n.

</div>

---

## Preview

| Workspace, Voice Participants & Hover Actions | Appearance, 7 Wallpapers & Live Language Switcher |
| :---: | :---: |
| ![Aorta Workspace Preview](docs/preview-workspace.png) | ![Aorta Appearance & i18n Preview](docs/preview-appearance.png) |

---

## Download & Install

Grab the latest custom installers for your platform from **[GitHub Releases](https://github.com/Th3Monarch/aorta/releases/latest)**:

| Platform | Installer | Details |
| :--- | :--- | :--- |
| **Windows x64** | `Aorta-*-windows-x64-setup.exe` | Branded Inno Setup wizard (5 languages, desktop/Start Menu icons, `aorta://` links, local server shortcut) |
| **Windows x64** | `Aorta-*-windows-x64-portable.zip` | Extract and run `Start-Aorta.bat` (no installation needed) |
| **macOS arm64** | `Aorta-*-macos-arm64.dmg` | Drag-to-Applications `Aorta.app` bundle with `.icns` icon & `aorta-local` helper *(unsigned: run `xattr -dr com.apple.quarantine /Applications/Aorta.app` on first launch)* |
| **Linux x86_64** | `Aorta-*-linux-x86_64.deb` | Debian/Ubuntu package (`sudo apt install ./Aorta-*-linux-x86_64.deb`) |
| **Linux x86_64** | `Aorta-*-linux-x86_64.tar.gz` | Universal tarball with branded `./install.sh` (`--user`, `--system`, `--prefix`) & `./uninstall.sh` |

---

## Highlights

- **Native GPU UI (`ui` + `motion`)**: Smooth spring animations, custom GPU-drawn vector icons, translucent obsidian-crimson panels, and zero-DLL rendering via D3D12 (Windows), Metal (macOS), and wgpu/Vulkan (Linux).
- **Rich Real-Time Messaging**:
  - HTTP + WebSocket sync with SQLite (`aorta.db`) and offline-safe pending message queue.
  - Full **Markdown / GFM** rendering, syntax-styled code blocks with one-click copy, image/file attachments (up to 10 MB), date dividers, replies, edits, pins, forwarding, and search.
  - Comfortable hover reaction/action bar (`30×28 px` hit targets), emoji picker with category tabs and search, and Discord-style right/more context menu.
- **Servers, DMs & Moderation**:
  - Multi-server rail with custom emblems, organic banners, server tags, and instant DM switching.
  - Full server settings panel: profile customization, custom roles with colors, invite links, member management (admin/ban), AutoMod word filtering, and filterable audit log.
  - Full user profiles with avatar frames, organic banners, badges, accent hex colors, custom status, presence modes, username/password changes, and active-session revocation.
- **Voice & Audio Suite (`client/aorta_audio.c`)**:
  - Low-latency WinMM voice chat on Windows (`16 kHz` mono PCM, 20 ms frames) with real device enumeration (UTF-8), live device switching, input gain (`0–200%`), output volume (`0–200%`), configurable VAD threshold (`1–40`), and loopback mic test with a 24-bar RMS meter.
  - Voice channel participant avatars with glowing emerald speaking rings when actively transmitting.
- **Background Gallery & Real-Time Filter Engine (`client/aorta_imgfx.c`)**:
  - 7 built-in high-resolution 16:9 wallpapers (`Aorta Obsidiana`, `Seda Obsidiana`, `Terciopelo Carmesí`, `Catedral Nocturna`, `Eclipse Esmeralda`, `Niebla Amatista`, `Horizonte Brasas`) plus custom local image support.
  - Fast native C RGBA filter processor: 3-pass separable box **Blur** (`0–24 px`), **Contrast** (`50–180%`), **Brightness** (`40–150%`), **Saturation** (`0–180%`), plus live **Scrim Dim** (`0–90%`), **Panel Opacity** (`55–100%`), and optional arterial canopy overlay.
- **5-Language Internationalization (`client/i18n.blood`)**:
  - Instant UI & date switching across **Español (`es`)**, **English (`en`)**, **Português (`pt`)**, **Français (`fr`)**, and **Deutsch (`de`)** from Onboarding or **Settings → Appearance**, persisted in `prefs.json`.
- **Keyboard-First Modals**:
  - Physical `Escape` key and clickable `[ESC]` pills close every modal (even with focused text fields).

---

## Platform Compatibility

All three targets are built and tested automatically on every push via [GitHub Actions CI](.github/workflows/ci.yml) using **Blood `v0.0.26`**.

| Platform | GPU Backend | Check & Native Tests | Release Build | Voice Audio | Config Path |
| :--- | :--- | :---: | :---: | :--- | :--- |
| **Windows x64** | Direct3D 12 + DirectWrite | ✅ Passed | ✅ Passed | ✅ Native WinMM | `%APPDATA%\Aorta\` |
| **macOS arm64** | Metal + CoreText | ✅ Passed | ✅ Passed | ⏳ POSIX stub | `~/Library/Application Support/Aorta/` |
| **Linux x86_64** | wgpu/Vulkan + HarfBuzz/FreeType | ✅ Passed | ✅ Passed | ⏳ POSIX stub | `$XDG_CONFIG_HOME/aorta/` |

> **Note:** On macOS and Linux, `client/aorta_audio_posix.c` provides safe no-op stubs so compilation, tests, chat, customization, and UI run cleanly without requiring extra audio dependencies. Native CoreAudio/ALSA backends are not yet implemented.

---

## Architecture

```text
aorta/
├── workspace.blood            # Blood workspace manifest (shared, server, client)
├── shared/
│   └── protocol.blood         # Shared wire types, validation, emoji catalog, asset IDs
├── server/
│   ├── main.blood             # HTTP/WebSocket server entrypoint
│   ├── api.blood              # REST API (auth, profiles, guilds, roles, invites, uploads, audit)
│   ├── ws.blood               # WebSocket event & binary voice relay
│   ├── hub.blood              # Live rooms, presence & broadcast hub
│   ├── db.blood               # SQLite schema & queries
│   └── security.blood         # Argon2id password hashing & session tokens
├── client/
│   ├── main.blood             # Window host, asset loader & backdrop filter hook
│   ├── state.blood            # AppState, Msg, optimistic updates & event reconciliation
│   ├── net.blood              # Background HTTP/WS worker, UserPrefs & cross-platform paths
│   ├── view.blood             # Retained GPU UI (workspace, modals, voice, settings)
│   ├── serum_fx.blood         # Atmospheric overlays, ECG pulse, border beams & badges
│   ├── markdown.blood         # Markdown/GFM parser
│   ├── i18n.blood             # 5-language translations (es, en, pt, fr, de)
│   ├── theme.blood            # Color tokens, font slots & backdrop GPU texture pipeline
│   ├── audio.blood            # FFI service declarations (AortaAudioSys, AortaImgFxSys)
│   ├── aorta_audio.c           # Windows WinMM audio capture/playback/mixing/VAD/loopback
│   ├── aorta_audio_posix.c     # Safe POSIX audio stub for macOS/Linux
│   └── aorta_imgfx.c           # Portable C RGBA blur/contrast/brightness/saturation filter
├── assets/
│   ├── pack/                  # 32 organic UI textures, banners, emblems, frames & badges
│   └── backgrounds/           # 7 1600×900 wallpapers + 320×180 gallery thumbnails
├── fonts/                     # Geist, Instrument Serif, Cinzel Decorative, JetBrains Mono
├── installer/
│   ├── windows/               # Inno Setup script (aorta.iss) + custom .ico & wizard .bmp art
│   ├── macos/build-dmg.sh     # Aorta.app bundle + .icns + ad-hoc sign + .dmg builder
│   └── linux/build-linux.sh   # .deb package + universal .tar.gz with custom install.sh
├── Caddyfile                  # HTTPS/WSS reverse-proxy template for self-hosting
├── package-aorta.ps1           # Windows portable builder + V01 anti-leak whitelist + SHA256SUMS
└── .github/workflows/         # Matrix CI (ci.yml) & automated Release installers (release.yml)
```

---

## Quick Start

### Windows Portable Launch
If you have the packaged `aorta-windows-x64.zip` release:
1. Extract the folder and run **`Start-Aorta.bat`** — it starts a local `aorta-server.exe` (if the port is free) and launches the GUI client `aorta.exe`.
2. To run a standalone server for LAN or reverse proxy hosting, configure environment variables and run **`Start-Server.bat`**.

### Server Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `AORTA_HOST` | `127.0.0.1` | Bind address (`0.0.0.0` for LAN) |
| `AORTA_PORT` | `8787` | HTTP / WebSocket port |
| `AORTA_INVITE` | `aorta-dev` | Initial registration invite code *(change before sharing!)* |
| `AORTA_DB` | `aorta.db` | SQLite database path |
| `AORTA_UPLOADS_DIR` | `uploads` | Directory for uploaded attachments/avatars/banners |

For public HTTPS/WSS deployment, see the included [Caddyfile](Caddyfile).

---

## Building from Source

Requires **[Blood `v0.0.26`](https://github.com/anomalyco/blood/releases/tag/v0.0.26)**.

### Linux (Ubuntu/Debian) optional UI libraries
```bash
sudo apt-get update && sudo apt-get install -y \
  libfreetype-dev libharfbuzz-dev libfontconfig1-dev \
  libwayland-dev libxkbcommon-dev libxcb1-dev libxcb-randr0-dev \
  libdbus-1-dev pkg-config
```

### Check, Test & Build (All Platforms)
```bash
blood check
blood test --engine native            # Runs all 40 unit & headless UI tests
blood build --release server.main -o dist/aorta-server
blood build --release client.main -o dist/aorta
```

### Package Windows Portable Release
```powershell
.\package-aorta.ps1
```
Produces `dist\aorta-windows-x64.zip` (GUI subsystem, V01 anti-leak whitelist verified) and `dist\SHA256SUMS.txt`.

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl + K` | Quick channel / server / DM switcher |
| `Ctrl + F` | Search messages |
| `Enter` | Send message / confirm modal action |
| `Esc` | Close active modal, popover, menu, reply, or edit |

---

## Notes & Known Limitations

- macOS and Linux voice audio currently uses a compile-safe POSIX stub (`aorta_audio_posix.c`).
- A few secondary labels (e.g., `"Editar perfiles"`, member status headers, and some server-returned error strings) remain in Spanish when switching languages.
- Windows `WinMM` truncates long audio device names to 31 characters.

---

<div align="center">

Forged with **[Blood `v0.0.26`](https://github.com/anomalyco/blood)** · Bundled fonts licensed under SIL OFL (`fonts/*-OFL.txt`).

</div>
