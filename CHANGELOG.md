# Changelog

## [Unreleased]

## [0.1.0] · 2026-12-25 · *First Light* 📺
> The first test build: find a Roku, drive it from the keyboard, and type into it.

- SSDP discovery (`roku:ecp`) plus add-by-IP; remembers the last TV and hand-added TVs
- Full ECP remote: D-pad, OK, Back, Home, media keys, volume, power, input switching on Roku TVs
- Keyboard control and Type mode (⌘K) sending `Lit_` keypresses; ⌘V pastes text to the TV
- Channel launcher with icons; menu bar remote
- "Control by mobile apps" 403 hint
- RokuRemoteSnapshots: offscreen PNGs of every screen for review without a Mac desktop
- CI: unit tests, mock ECP server tests, universal ad-hoc-signed .dmg and .zip on a macOS runner
