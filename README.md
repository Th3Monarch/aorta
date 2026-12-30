# Vein

Native GPU Discord-style chat & voice desktop app built 100% in **[Blood](https://github.com/anomalyco/blood)** (`v0.0.26`).

## Features
- Real-time HTTP/WebSocket messaging with SQLite persistence, DMs, servers, channels, roles, invites, audit log, and AutoMod.
- Native GPU UI (`D3D12` on Windows, `Metal` on macOS, `wgpu/Vulkan` on Linux) with custom shaders, smooth spring transitions, and Markdown/GFM rendering.
- Voice channels with WinMM low-latency audio on Windows (device selection, input/output gain, configurable VAD, and loopback mic test) and portable POSIX fallback stubs for macOS/Linux builds.
- Customizable backgrounds (7 built-in 16:9 artworks + local custom image) with real-time RGBA blur, contrast, brightness, saturation, scrim dimming, and panel opacity.
- Built-in internationalization (**i18n**) in **Español (`es`)**, **English (`en`)**, **Português (`pt`)**, **Français (`fr`)**, and **Deutsch (`de`)**.

## Build & Test

```bash
blood check
blood test --engine native
blood build --release server.main -o dist/vein-server
blood build --release client.main -o dist/vein
```

On Windows, use `.\package-vein.ps1` to produce the portable `dist\vein-windows-x64.zip` package (with GUI subsystem and V01 whitelist check).
