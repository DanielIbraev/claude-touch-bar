# Security & privacy

ClaudeBar is a small, open-source menu-bar app. This page lists everything it touches, so you can
check it before you install it.

## What it reads
| Data | Why |
|---|---|
| `~/.claude/sessions/*.json` | Live status of your Claude Code sessions (working / done) |
| `~/.claude/projects/**/*.jsonl` | Token counts for the usage widget (only the `usage` numbers and timestamps are kept). For the Claude panel, the end of each **open** session's transcript is read to show your last prompt and Claude's current step; it stays in memory, is never written anywhere, and is forgotten when the session closes |
| `~/Library/Application Support/Claude/Local Storage/leveldb` | **Read-only.** The Claude desktop app's own local storage, scanned only for its usage record (5-hour %, when it was seen, and reset times). Nothing else in it is kept, and nothing is sent anywhere |
| `~/Library/Application Support/Claude/plan-usage-history.json` | **Read-only.** The Claude app's own log of the 5-hour and weekly % it has seen (no messages, no account details). Used to show your weekly limit. Nothing is sent anywhere |
| IOKit battery registry (`AppleSmartBattery`) | Battery health, cycle count, temperature and charger watts in the clock & battery view |
| `~/.claudebar/*` | Its own config, hook events and caches |
| System "Now Playing" info | Song title / artist / artwork for the music widgets |
| CPU, memory, battery, disk, network counters, Wi-Fi signal | System widgets |

## What it changes
- `~/.claude/settings.json`: adds a `hook.sh` hook and a `statusLine`. A backup is saved as `settings.json.bak-claudebar`, and `./uninstall.sh` removes both.
- `~/Library/LaunchAgents/com.claudebar.touchbar.plist`: starts ClaudeBar at login and restarts it if it crashes. macOS shows it under *Login Items*.
- Brightness, volume, mic mute, Night Shift, keyboard light and Touch Bar dimming, but only when you use those controls (or turn on `keepAwake`).

## Network
**None.** ClaudeBar makes no network requests at all: no APIs, no API keys, no analytics, no telemetry, no accounts, no cost. Everything it shows comes from your own Mac. The only things that touch the internet are buttons you press yourself, like "Ask Claude", which opens claude.ai in your browser.

## Permissions it may ask for (only when you use the feature)
- **Accessibility**: to send keys (Esc, F-keys, shortcuts) and media keys.
- **Automation**: Dark Mode (System Events), the Spotify/Music fallback for now playing, and, only when you tap to jump there, selecting the browser tab that's playing your music or the Terminal/iTerm tab a Claude session runs in.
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
