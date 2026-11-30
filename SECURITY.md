# Security & privacy

ClaudeBar is a small, open-source menu-bar app. This page lists everything it touches, so you can
check it before you install it.

## What it reads
| Data | Why |
|---|---|
| `~/.claude/sessions/*.json` | Live status of your Claude Code sessions (working / done) |
| `~/.claude/projects/**/*.jsonl` | Token counts for the usage widget (only the `usage` numbers and timestamps are kept) |
| `~/.claudebar/*` | Its own config, hook events and caches |
| System "Now Playing" info | Song title / artist / artwork for the music widgets |
| CPU, memory, battery, disk, network counters, Wi-Fi signal | System widgets |

## What it changes
- `~/.claude/settings.json`: adds a `hook.sh` hook and a `statusLine`. A backup is saved as `settings.json.bak-claudebar`, and `./uninstall.sh` removes both.
- `~/Library/LaunchAgents/com.claudebar.touchbar.plist`: starts ClaudeBar at login and restarts it if it crashes. macOS shows it under *Login Items*.
- Brightness, volume, mic mute, Night Shift, keyboard light and Touch Bar dimming, but only when you use those controls (or turn on `keepAwake`).

## Network
None by default. Only the optional `weather` (Open-Meteo) and `crypto` (Coinbase public price API) widgets make requests, and only if you add them. No analytics, no telemetry, no accounts.

## Permissions it may ask for (only when you use the feature)
- **Accessibility**: to send keys (Esc, F-keys, shortcuts) and media keys.
- **Automation**: Dark Mode (System Events), and the Spotify/Music fallback for now playing.
- **Calendar**: only if you add the `calendar` widget.

## Private macOS APIs
ClaudeBar uses a few undocumented macOS frameworks:
- `DFRFoundation`: full-width Touch Bar
- `DisplayServices`: brightness
- `CoreBrightness`: Night Shift and keyboard light
- `DFRBrightness`: Touch Bar dimming
- `MediaRemote`: now playing

macOS 15.4+ only lets Apple-signed processes read Now Playing. ClaudeBar therefore runs a 150-line helper (`Helper/NowPlayingAdapter.m`) inside Apple's own `/usr/bin/perl`, the same approach other open-source now-playing tools use. The helper only reads now-playing info and forwards play/pause/next commands, and it exits as soon as ClaudeBar does.

## Signing & verifying
- Releases are **ad-hoc signed, not notarized**. Notarization needs a paid Apple Developer ID.
  - **Curl installer:** curl doesn't attach macOS's quarantine flag, so there are no Gatekeeper prompts.
  - **Browser download:** right-click the app → **Open** the first time.
- Every release ships `ClaudeBar.zip.sha256`, and the installer checks it before installing.
- To trust nothing but the source, build it yourself:
  ```bash
  git clone https://github.com/DanielIbraev/claude-touch-bar && cd claude-touch-bar && ./install.sh --from-source
  ```
- `~/Applications/ClaudeBar.app/Contents/MacOS/ClaudeBar --selftest` shows exactly what it can access on your Mac.

## Reporting a problem
Open an issue, or for anything sensitive use GitHub's private vulnerability reporting on this repo.
