<div align="center">

<a href="https://customdev.co"><img src="docs/banner.png" alt="Roku Remote for Mac, a CustomDev Co. project" width="100%"></a>

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black) ![Universal](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-6d5ba3) ![License MIT](https://img.shields.io/badge/license-MIT-green) ![Free](https://img.shields.io/badge/price-free-c9a45c)

**[Download the latest release](../../releases/latest)** · [Project page](https://customdev.co/projects/) · [CustomDev Co.](https://customdev.co)

</div>

A small, native Mac app that finds the Roku TVs and players on your network and controls them, with your keyboard as the remote and a real **type on the TV** mode for search and sign-in boxes.

<p align="center">
  <img src="docs/remote-dark.png" alt="Roku Remote in dark mode: power, back, home, the direction pad, media and volume buttons, Type on the TV, and the keyboard shortcuts" width="360">
  &nbsp;&nbsp;
  <img src="docs/remote-light.png" alt="The same remote in light mode" width="360">
</p>

## ✨ Features
- **Finds your Roku by itself** on the local network (SSDP), or add one by IP address. It remembers your TVs.
- **The whole remote:** D-pad, OK, Back, Home, play/pause, rewind and fast-forward, instant replay, options, search, volume, power, and input switching on Roku TVs.
- **Your keyboard is the remote:** arrows, Return, Esc, Space and more (table below).
- **Type on the TV (⌘K):** everything you type goes straight into the TV's search or sign-in box. **⌘V** pastes a password or long text character by character.
- **Channels:** open any installed channel in one click.
- **Menu bar remote** for quick control without the window.
- **Diagnostics line** with the TV's real answer, plus "Copy diagnostics" for bug reports.
- Native SwiftUI, universal (Apple silicon + Intel), no account, no tracking, nothing leaves your network.

## 📦 Install
1. Download **RokuRemote-x.y.z.zip** (or the .dmg) from [Releases](../../releases/latest).
2. Unzip and drag **Roku Remote** into **Applications**.
3. **The first time, right-click the app and choose Open**, then **Open** again. The current builds aren't notarized yet, so macOS asks once. If it still refuses: System Settings → Privacy & Security → **Open Anyway**.
4. When macOS asks to find devices on your **local network**, click **Allow**. That's how it finds the TV.

### ⚠️ One setting on your Roku (required)
Roku only accepts commands from apps like this one when **Control by mobile apps** is on. On the TV, with its own remote:

**Home → Settings → System → Advanced system settings → Control by mobile apps → Network access → Default** (or **Permissive** if Default doesn't work).

Without it, the app finds the TV, but the TV ignores the buttons (HTTP 403).

## ⌨️ Keyboard shortcuts
| Key | Does |
|---|---|
| ← ↑ → ↓ | Move |
| Return | OK |
| Esc or Delete | Back |
| Space | Play / pause |
| H · I · S · R | Home · Options · Search · Instant replay |
| , or . | Rewind / fast-forward |
| + − M | Volume up / down / mute |
| ⌘K | Type on the TV (Esc stops) |
| ⌘V | Paste text to the TV |
| ⌘R | Find TVs |

## 🛠 Build from source
Xcode 15 or later (or the Swift 5.9+ toolchain) on macOS 13+:
```sh
git clone https://github.com/ftllc/roku-remote-mac.git && cd roku-remote-mac
swift test                    # unit tests: ECP URLs and encoding, SSDP + XML parsers, request bytes
scripts/package.sh            # universal app, ad-hoc signed → dist/RokuRemote-<version>.dmg and .zip
swift run RokuRemoteSnapshots # renders the screens to PNGs (no window needed)
```
Integration tests run against a strict mock Roku: `python3 scripts/mock_ecp.py 18060 & MOCK_ECP=http://127.0.0.1:18060/ swift test`. CI (GitHub Actions, macOS runner) runs all of it and builds the release files.

**Layout:** `Sources/RokuKit` (ECP client, SSDP, parsers; no UI) · `Sources/RokuRemoteUI` (SwiftUI views and model) · `Sources/RokuRemote` (the app) · `Sources/RokuRemoteSnapshots` · `Tests/` · `scripts/`.

## ❓ Troubleshooting
- **"The TV refused the command (HTTP 403)":** turn on *Control by mobile apps* (above).
- **"macOS is blocking local network access":** System Settings → Privacy & Security → Local Network → turn on Roku Remote.
- **No TVs found:** the Mac and the TV must be on the same network. Or add the TV by IP: on the TV, Settings → Network → About.
- **Anything else:** copy the diagnostics (bottom of the window) into an issue.

## 🙌 Credits
- Built by [CustomDev Co.](https://customdev.co), a project division of FT LLC.
- Uses Roku's documented [External Control Protocol (ECP)](https://developer.roku.com/docs/developer-program/dev-tools/external-control-api.md).
- Roku is a trademark of Roku, Inc. This app isn't made, sponsored or endorsed by Roku.

## 📄 License
[MIT](LICENSE) © 2026 FT LLC.
