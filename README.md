<div align="center">

<img src="Resources/AppIcon-1024.png" width="128" alt="Roku Remote app icon">

# Roku Remote for Mac

**Control your Roku from your Mac, keyboard included.**

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black) ![Universal](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-6d5ba3) ![License MIT](https://img.shields.io/badge/license-MIT-green)

</div>

## ✨ What it does
- **Finds your TVs** on the network by itself (SSDP), or add one by IP address.
- **A full remote:** the D-pad, OK, Back, Home, play/pause, rewind and fast-forward, replay, options, search, volume, power, and input switching on Roku TVs.
- **Your keyboard is the remote.** Arrows move, Return selects, Esc goes back, Space plays. Press **⌘K** to type straight into search and sign-in boxes on the TV, and **⌘V** to paste a password or long text.
- **Channels:** open any installed channel with one click.
- **Menu bar remote** for quick control without the window.

## ⌨️ Keyboard
| Key | Does |
|---|---|
| ← ↑ → ↓ | Move |
| Return | OK |
| Esc / Delete | Back |
| Space | Play / pause |
| H · I · S · R | Home · Options · Search · Instant replay |
| , / . | Rewind / fast-forward |
| + / − / M | Volume up / down / mute |
| ⌘K | Type on the TV (Esc to stop) |
| ⌘V | Paste text to the TV |
| ⌘R | Find TVs |

## 🛠 Build
On a Mac with Xcode 15+:
```sh
swift test                 # unit tests (ECP URLs, SSDP + XML parsers)
scripts/package.sh         # universal .app, ad-hoc signed → dist/*.dmg and *.zip
```
CI (`.github/workflows/build.yml`) runs the tests against a mock Roku (`scripts/mock_ecp.py`) and builds the .dmg and .zip on GitHub's macOS runner. Tags `v*` make a draft release.

## 🧭 Layout
- `Sources/RokuKit/`: the ECP client, SSDP discovery and parsers (no UI).
- `Sources/RokuRemote/`: the SwiftUI app.
- `Tests/RokuKitTests/`: unit tests plus mock-server tests.
- `scripts/`: packaging and the mock ECP server.

## ❓ Troubleshooting
- **"This TV is blocking remote control":** on the TV, go to Settings > System > Advanced system settings > Control by mobile apps, and set Network access to Default or Permissive.
- **No TVs found:** allow "Local Network" for Roku Remote (System Settings > Privacy & Security > Local Network), or add the TV by IP (TV: Settings > Network > About).

## 📄 License
MIT © 2026 FT LLC. Roku is a trademark of Roku, Inc. This app isn't made or endorsed by Roku.
