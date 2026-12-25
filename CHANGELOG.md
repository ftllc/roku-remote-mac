# Changelog

## [Unreleased]

- Power wakes a sleeping Roku TV: a Wake-on-LAN magic packet to the Wi-Fi and Ethernet MACs (UDP broadcast, ports 9 and 7), then keypress/PowerOn retried for about 10 seconds. The last IP and both MACs are remembered while the TV is awake, so a TV that doesn't answer discovery can still be woken. The same button still turns the TV off when it is already on; Power on and Power off are also in the Input menu.

## [0.1.2] · 2026-12-25 · *First Steps* 🧭
> The one TV setting it needs, said up front.

- First-run card: turn on Control by mobile apps (Home → Settings → System → Advanced system settings → Control by mobile apps → Network access → Default, or Permissive), with "Done, it's on"
- The same path in the empty state and in the 403 hint

## [0.1.1] · 2026-12-25 · *Plain Talk* 🔧
> Keypresses now go out exactly like curl's, and the app shows the TV's real answer.

- ECP requests use a raw HTTP/1.1 socket (Network.framework) instead of URLSession: exactly curl -d '' 's headers (Host IP:8060, Accept, Content-Length: 0, Content-Type form, Connection: close; no Accept-Language, Accept-Encoding, keep-alive, Origin or Referer), our own User-Agent
- Diagnostics: the last request and the TV's real status line and body (or the network error code), plus Copy diagnostics (versions, the TV, the last 40 requests)
- Only a real HTTP 403 shows the "Control by mobile apps" hint; macOS Local Network denial (EHOSTUNREACH) gets its own hint
- Hostnames typed into Add by IP are resolved to IPv4 (Roku refuses a non-IP Host header); SSDP ignores IPv6 LOCATIONs
- Strict mock ECP server in CI (411 without Content-Length, 403 on Origin/Referer or a non-IP Host, 400 on a body or chunked)

## [0.1.0] · 2026-12-25 · *First Light* 📺
> The first test build: find a Roku, drive it from the keyboard, and type into it.

- SSDP discovery (`roku:ecp`) plus add-by-IP; remembers the last TV and hand-added TVs
- Full ECP remote: D-pad, OK, Back, Home, media keys, volume, power, input switching on Roku TVs
- Keyboard control and Type mode (⌘K) sending `Lit_` keypresses; ⌘V pastes text to the TV
- Channel launcher with icons; menu bar remote
- "Control by mobile apps" 403 hint
- RokuRemoteSnapshots: offscreen PNGs of every screen for review without a Mac desktop
- CI: unit tests, mock ECP server tests, universal ad-hoc-signed .dmg and .zip on a macOS runner
