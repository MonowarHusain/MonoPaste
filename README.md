# MonoPaste

**Native macOS Clipboard History. Vibrancy, On-Device OCR, Sub-Millisecond FTS5.**

[![Platform](https://img.shields.io/badge/macOS-13.0%2B-007AFF?style=flat-square)](https://github.com/MonowarHusain/MonoPaste)
[![Architecture](https://img.shields.io/badge/Arch-Universal%20(arm64%20%2B%20x86__64)-141417?style=flat-square)](https://github.com/MonowarHusain/MonoPaste)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat-square)](LICENSE)

MonoPaste `v2.0.0` is a native macOS menu-bar clipboard manager built with **AppKit + SwiftUI**, **SQLite3 FTS5**, **Apple Vision OCR**, **Carbon HotKeys**, and **CoreGraphics**. Zero third-party dependencies, zero clipboard telemetry, and automatic password-manager protection.

---

## What's New in v2.0.0 (Flagship Apple Edition)

- **Native macOS Vibrancy HUD (`⌥V`)**: Borderless `NSPanel` backed by `NSVisualEffectView` (`.hudWindow`, `.behindWindow`) with `16pt` continuous corner curves and adaptive Light/Dark palettes.
- **On-Device Apple Vision OCR**: Automatically extracts text from copied screenshots at `.utility` QoS using `VNRecognizeTextRequest` and indexes it in SQLite FTS5.
- **SQLite3 FTS5 Search & `v1 → v2` Migration**: Sub-millisecond full-text search across clip text, OCR image text, and source app names with automatic schema upgrade.
- **Content Intelligence & `⌘K` Quick Actions**: Live circular swatches for Hex/RGB/HSL colors, language badges for JSON/SQL/Shell/Swift/Python/JS, JSON pretty-printing, URL tracking parameter removal (`utm_*`, `fbclid`, `gclid`, `si`), case conversion, OCR text copy, and Desktop image export.
- **Spacebar Quick Look (`Space`)**: Floating inspection popover for syntax-tinted code, full-resolution images + OCR text, color sRGB values, and URL component breakdowns.
- **Pin Boards & FIFO Paste Stack (`⌥⇧V`)**: Named collections (`General`, `Code`, `Prompts`, `Links`, + custom boards) and sequential FIFO Paste Stack queueing (`⌥V` / `⌃V`).
- **Apple Onboarding & Update Checker**: 3-step first-launch setup wizard with live `AXIsProcessTrusted()` polling, plus optional GitHub Releases update checks and JSON/AES-GCM backup & restore.

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Option + V` | Toggle vibrancy HUD (or paste next item in Paste Stack) |
| `Option + Shift + V` | Toggle FIFO Paste Stack queue mode |
| `↑` / `↓` | Navigate clipboard history |
| `Space` | Open/close Quick Look preview (when search is unfocused) |
| `Cmd + K` | Open context-aware Quick Actions palette |
| `Enter` | Paste selected clip into active app |
| `Cmd + Enter` | Paste selected clip as plain text |
| `Cmd + P` | Pin / unpin selected clip |
| `Cmd + Backspace` | Delete selected clip (and orphaned image files) |
| `Tab` / `Cmd + 1–7` | Switch filter tabs (`All`, `Pinned`, `Text`, `Code`, `Links`, `Images`, `Colors`) |
| `Cmd + [` / `Cmd + ]` | Cycle custom Pin Boards |
| `Esc` | Close Quick Look / Quick Actions, or dismiss HUD |

---

## Installation & SHA-256 Verification

1. Download `MonoPaste-v2.0.0-universal.dmg` and `MonoPaste-v2.0.0-universal.dmg.sha256` from [GitHub Releases](https://github.com/MonowarHusain/MonoPaste/releases/latest).
2. Verify the SHA-256 checksum:
   ```bash
   shasum -a 256 -c MonoPaste-v2.0.0-universal.dmg.sha256
   ```
3. Open the `.dmg` and drag **MonoPaste.app** into **Applications**.
4. **First Launch (Ad-Hoc Signed Open-Source Binary)**:
   Right-click `MonoPaste.app` → **Open** (or approve under **System Settings → Privacy & Security → Open Anyway**).
5. **Onboarding & Auto-Paste**:
   Follow the 3-step Welcome Guide to grant Accessibility permission so MonoPaste can inject `⌘V` automatically.

---

## Build From Source

Requires macOS 13.0+ with Swift 5.9+ (Xcode or Apple Command Line Tools).

```bash
# Run unit tests
swift test

# Build release Universal Binary + MonoPaste.app bundle
make app

# Build branded release .dmg + .sha256 checksum in dist/
make dmg
```

---

## Author & License

Built by **Monowar Husain** / **[iMono](https://imono.pro.bd)**.
Website: [monowarhusain.github.io/MonoPaste](https://monowarhusain.github.io/MonoPaste/) · Licensed under the [MIT License](LICENSE).
