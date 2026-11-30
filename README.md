<div align="center">

<img src="docs/img/icon.png" width="120" alt="ClaudeBar app icon: pixel Clawd">

# ClaudeBar: Claude on your Touch Bar (or your notch)

**Turn your MacBook's Touch Bar, or the notch on newer MacBooks, into a Claude dashboard.** An 8-bit Clawd reacts to whatever Claude is doing. You get live prompt status and "done" alerts, your real Claude plan limits, and a one-tap "Ask Claude" button. On top of that there are 50 widgets: now playing for **any** app (YouTube Music, YouTube, Spotify…) with a spinning vinyl, CPU, battery, weather, a focus timer and more. Customize it all in a visual editor.

Free and open-source. A native Swift app that uses only a few percent of CPU. It's an alternative to MTMR, BetterTouchTool and Pock, built for people who code with Claude.

[Install](#install) · [Notch Macs](#no-touch-bar-the-notch-becomes-a-dynamic-island) · [Widgets](#widgets) · [Customize](#customize) · [Security](SECURITY.md) · [FAQ](#faq) · [Website](https://danielibraev.github.io/claude-touch-bar/)

![ClaudeBar running on a MacBook Pro Touch Bar: pixel Clawd walking while Claude Code works, then celebrating when the prompt is done](docs/img/claudebar.gif)

</div>

## Why

You send Claude a prompt and switch to another window. With ClaudeBar you stop alt-tabbing back to check on it:

- **Clawd walks** while any Claude Code session is working, and the Claude Code spinner (`✳ ✶ ✻`) and a timer run beside it.
- **Clawd jumps and throws its arms up** when a prompt finishes, and the bar flashes green: `✓ Done · Refactor auth flow · finished in 1m 27s`.
- **Clawd waves a red `!`** when Claude needs your permission. Tap it to jump straight to that session (Terminal, iTerm, VS Code or the Claude app).
- **Usage at a glance:** tokens today, in the last 5 hours or the last 7 days, plus your real **5-hour and weekly plan limit %**.

It still does everything the stock Touch Bar does (brightness, volume, mute, Esc) and a lot more.

**Claude, not just Claude Code:**
- Your plan limits are account-wide, so they count your Claude chats too.
- `claude-app` opens the Claude app (or claude.ai) in one tap.
- The live working / done / needs-you status covers every Claude Code session: terminal, VS Code, JetBrains, and the Claude desktop app's Code tab.

## No Touch Bar? The notch becomes a Dynamic Island

On 2021+ MacBooks with a notch (or any Mac without a Touch Bar), ClaudeBar runs as a **Dynamic Island** around the notch. It uses the same widgets and the same config.

![ClaudeBar Dynamic Island on a notch MacBook: collapsed, prompt done, now playing, and expanded on hover](docs/img/island.png)

- **Collapsed:** small wings either side of the notch show Clawd and the Claude spinner, a ✓ or a "!", or music bars.
- **Peek:** it drops down for a few seconds when a prompt finishes, when Claude needs you, or when the song changes.
- **Hover:** it expands into clickable rows of widgets (Claude status, now playing, output switcher, stats, focus timer, battery, toggles). Edit the rows in **Customize…**.

It's on automatically on Macs without a Touch Bar; set `"island": {"mode": "on"}` to use both.

## Install

Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/DanielIbraev/claude-touch-bar/main/install.sh | bash
```

The installer:
- downloads the universal app (Apple Silicon and Intel) to `~/Applications`
- adds two tiny Claude Code hooks, after backing up your settings
- starts ClaudeBar now, and at every login

**Always on:**
- If macOS takes the Touch Bar back (after sleep, lock, or a TouchBarServer restart), ClaudeBar reclaims it within 2 seconds.
- If the app ever crashes, it restarts automatically.
- Turn on **Keep the Touch Bar awake** and macOS stops dimming it after a minute of not typing. It still sleeps with your screen.

**Light:**

| | |
|---|---|
| Download | ~1 MB |
| On disk | 2.2 MB app + ~50 KB of data |
| Memory | ~13 MB (music helper: 2 MB) |
| CPU (2020 Intel i5) | ~5–6% of one core while Clawd animates; less on Apple Silicon. Set `"fps": 12` for even less |

Animations pause whenever the bar isn't on screen. Music updates are pushed to it instead of polled.

<details>
<summary>Other ways to install</summary>

- **Download:** grab `ClaudeBar.zip` from [Releases](https://github.com/DanielIbraev/claude-touch-bar/releases/latest) and move `ClaudeBar.app` to Applications. The app is unsigned, so right-click it and choose **Open** the first time.
- **From source** (needs only the Xcode Command Line Tools):
  ```bash
  git clone https://github.com/DanielIbraev/claude-touch-bar && cd claude-touch-bar && ./install.sh
  ```
- **Without Claude Code hooks:** `./install.sh --no-hooks`. Clawd still tracks sessions, but you lose "needs your permission" alerts and plan limits.
- **Uninstall:** `./uninstall.sh` (or `curl -fsSL …/uninstall.sh | bash`). This restores the stock Touch Bar.

</details>

**Requirements:** macOS 12 Monterey or later, Intel or Apple Silicon. It uses the Touch Bar on MacBook Pros that have one (2016–2022) and the notch / Dynamic Island everywhere else. Claude Code is optional; everything else works without it.

## Pages

Tap ▦ to switch pages. Every page is defined in your config, so you can rearrange, add or delete them.

| | |
|---|---|
| **Main** | ![main page](docs/img/main.png) |
| **Tools** | ![tools page](docs/img/tools.png) |
| **System** | ![system page](docs/img/system.png) |
| **F-keys** | ![function keys page](docs/img/fkeys.png) |
| **Tap ☀︎** | ![brightness panel with Night Shift and keyboard backlight](docs/img/panel-brightness.png) |
| **Tap 🔊** | ![volume panel with mute and output device switcher](docs/img/panel-volume.png) |

### More widgets

![now playing with a spinning vinyl record and album art](docs/img/music.gif)

![media, focus and custom widgets](docs/img/gallery-media.png)
![pomodoro, stopwatch, calendar, weather, crypto, date, world clock](docs/img/gallery-focus.png)
![app launchers, custom buttons, shell script output, keys, wifi, network](docs/img/gallery-custom.png)

## Widgets

50 widgets, all functional. Each one accepts `width`, `priority` (`low`/`high`), `background`, and `tap` / `hold` [actions](#actions).

**Claude**

| Widget | What it does |
|---|---|
| `claude` | Pixel Clawd plus live status of all your Claude Code sessions: working timer, done, needs you. Tap the text to jump to the session; tap Clawd for a reaction |
| `claude-avatar` | Just Clawd, reacting to what Claude is doing |
| `claude-usage` | Tokens and prompts with a sparkline and plan-limit ring. Tap to cycle today / 5h / 7 days (`mode`) |
| `claude-limits` | Your real 5-hour and weekly plan limits as bars, with reset countdowns |
| `claude-sessions` | One dot per open session: orange = working, green = just finished, amber = needs you |
| `claude-app` | **Ask Claude**: opens the Claude desktop app (or claude.ai). Hold for a new chat in the browser |
| `claude-new` | Start a new `claude` session in Terminal (`dir`, `command`, `app`) |

**Media**

| Widget | What it does |
|---|---|
| `now-playing` | Spinning vinyl with album art, scrolling title and progress bar for **any app**: YouTube Music (web or desktop), YouTube in any browser, Spotify, Apple Music, Podcasts, VLC… Tap to play/pause, swipe for next/previous, hold to open the app that's playing |
| `media-controls` | Previous / play-pause / next |
| `visualizer` | Equalizer bars that dance while music plays |

**System**

| Widget | What it does |
|---|---|
| `stats` | CPU and memory bars |
| `cpu` | Ring gauge plus the busiest process right now |
| `memory` · `disk` | Ring gauges |
| `cpu-graph` | Scrolling CPU history |
| `network` | Live download and upload speed. Tap to show your local IP, hold to copy it |
| `battery` | Percentage, time left, animated charging. Tap for Battery settings |
| `uptime` · `wifi` | Time since boot · signal strength |

**Time and focus**

| Widget | What it does |
|---|---|
| `clock` | Time, date and battery (`format`, e.g. `"HH:mm:ss"`). Hold to show seconds |
| `date` | A tiny calendar page |
| `world-clock` | Another city's time with day/night icon (`timezone`, `label`) |
| `pomodoro` | Focus timer (25 min by default, `minutes`). Tap to start/pause, hold to reset. Shows "Done! 🎉" and chimes at the end |
| `stopwatch` | Tap to start/stop, hold to reset |
| `calendar` | Your next event and a countdown, turning amber 5 min before |

**Controls**

| Widget | What it does |
|---|---|
| `brightness` · `volume` | Work like the stock Control Strip. **Tap** opens a full-width slider panel: brightness gets Night Shift and keyboard light; volume gets mute and an output switcher. **Press and slide** adjusts in place. **Hold** toggles Night Shift / mute. With `style: "slider"` you drag directly |
| `keyboard-light` | Keyboard backlight slider |
| `night-shift` | Toggle Night Shift (warmer screen at night) |
| `output-device` | Current speakers / headphones / AirPods. Tap to switch output, hold for Sound settings |
| `mute` · `mic-mute` | Speaker / microphone mute (great for calls) |
| `caffeinate` | Tap: stay awake until turned off. Hold: stay awake for 1 hour, with a countdown (`holdMinutes`) |
| `dark-mode` · `screenshot` · `lock` · `sleep-display` | One-tap toggles |
| `esc` · `fkeys` · `key` | Esc (added automatically on Macs without a physical key), F1–F12, or any shortcut (`keys: "cmd+shift+4"`) |
| `app-keys` | Show the current app's own Touch Bar buttons until you switch apps |

**Launchers and DIY**

| Widget | What it does |
|---|---|
| `dock` | Your running apps; tap to switch |
| `app` | Launch an app (`app`: bundle id, name or path) |
| `button` | Anything: `symbol` (any [SF Symbol](https://developer.apple.com/sf-symbols/)), `label`, `emoji`, `color`, `tap` |
| `script` | Shows the output of any shell command (`command`, `interval`, `symbol`, `label`) |
| `text` | Static text or emoji |
| `weather` | Current weather from Open-Meteo, no API key needed (`location` or `lat`/`lon`, `unit`) |
| `crypto` | Live price with a sparkline (`symbol`, `currency`) |
| `page` · `spacer` | Page switcher · empty or flexible space |

## Customize

**The easy way:** click the Clawd in your menu bar → **Customize…**. A window opens where you:
1. Pick a page (or a row of the notch island).
2. **+ Add widget** from the catalog; drag to reorder; ✕ to remove.
3. Click a widget to change its options (width, what tap / hold does, city for weather…).
4. Set the general options: accent color, keep-awake, chime, Esc key, island mode.
5. Watch the **live preview**, then hit **Save**. Your Touch Bar updates instantly.

**The power-user way:** everything lives in **`~/.claudebar/config.json`** (menu → *Edit config.json*). Save the file and the bar reloads instantly. Comments and trailing commas are allowed. You can share your config file with friends.

```jsonc
{
  "accent": "#D97757",            // highlight color
  "escButton": "auto",            // auto | always | never
  "fps": 20,                      // animation frame rate (12 = lightest)
  "keepAwake": true,              // stop macOS dimming the Touch Bar while you use the Mac
  "island": { "mode": "auto" },   // notch island: auto (no Touch Bar) | on | off
  "pages": [
    {
      "name": "main",
      "items": [
        "page:tools",                                   // shorthand: type:target
        { "type": "claude", "width": 286 },
        { "type": "now-playing", "width": 178 },
        { "type": "weather", "location": "Berlin", "unit": "c" },
        { "type": "script", "command": "git -C ~/code/app branch --show-current",
          "symbol": "arrow.triangle.branch", "interval": 15 },
        { "type": "button", "emoji": "🚀", "label": "Deploy", "tap": "shell:cd ~/code/app && make deploy" },
        "spacer",
        { "type": "brightness", "style": "compact" },
        { "type": "volume", "style": "compact" }
      ]
    }
  ]
}
```

The Touch Bar is 1004 points wide on 2019+ models; widgets that don't fit are dropped, `priority: "low"` ones first.

### Actions

Use these on any widget's `tap` / `hold`, or on a `button`:

| Action | Example |
|---|---|
| `open:` | `open:/Applications/Safari.app`, `open:com.apple.Notes`, `open:~/Downloads` |
| `url:` | `url:https://claude.ai`, `url:raycast://extensions/...` |
| `shell:` | `shell:say "build done"` (runs in a login zsh) |
| `keys:` | `keys:cmd+shift+4`, `keys:ctrl+left` |
| `page:` | `page:tools`, `page:next` |
| `present` / `app-keys` | Show ClaudeBar / show the app's own Touch Bar |

### Automate it

ClaudeBar responds to the `claudebar://` URL scheme, so scripts, Shortcuts and Raycast can drive it:

```bash
open claudebar://page/system   # switch page
open claudebar://reload        # reload config
open claudebar://present       # bring ClaudeBar back
open claudebar://app-keys      # show the app's own keys
open claudebar://panel/volume  # open the volume (or brightness) panel
open claudebar://brightness/60 # set brightness / volume (0–100)
```

### Write your own widget

A widget is one small Swift class. Subclass `Widget`, draw in `draw(_:)`, and register it in `Sources/Core/Widget.swift`. See [CONTRIBUTING.md](CONTRIBUTING.md). PRs with new widgets are very welcome.

## How it works

| Feature | Source |
|---|---|
| Session status (working / done) | `~/.claude/sessions/*.json`, which Claude Code keeps for every CLI and desktop-app session |
| "Needs your permission" | A tiny hook (`~/.claudebar/hook.sh`) on Claude Code's `Notification` event |
| Plan limits | Claude Code's statusline feed (`rate_limits`), saved by `~/.claudebar/statusline.sh`, which also gives terminal sessions a status line like `Opus · 5h 23% · 7d 41%` |
| Token usage | Your local transcripts in `~/.claude/projects`, read incrementally |
| Now playing | The system's Now Playing info (what Control Center shows), read by a tiny helper running inside Apple's `/usr/bin/perl`. On macOS 15.4+ only Apple-signed processes may read it. Falls back to AppleScript for Spotify / Music |
| Keep awake | Reads the Touch Bar's dim level via `DFRBrightness` and restores it, only while your screen is on, unlocked and the lid is open |
| Full-width Touch Bar | The same private `DFRFoundation` API that MTMR and Pock use |

Nothing is sent anywhere. The only network calls come from the `weather` and `crypto` widgets, and only if you add them. See [SECURITY.md](SECURITY.md) for exactly what it reads and changes, and how to verify downloads.

## FAQ

**How do I customize the Touch Bar on my MacBook Pro?**
Install ClaudeBar with the one-liner above, then edit `~/.claudebar/config.json`. Every widget, page and button is defined there.

**Is it an MTMR / BetterTouchTool / Pock alternative?**
Yes. Like MTMR it's free, open-source and JSON-configured, and like Pock it's widget-based. It adds deep Claude Code integration, animated widgets and live hot-reload. BetterTouchTool does a lot more beyond the Touch Bar, but it's paid.

**How do I get the normal Touch Bar back?**
Menu bar Clawd → *Quit ClaudeBar*. To get the app's own controls back temporarily, use the `app-keys` button. To remove everything, run `./uninstall.sh`.

**Esc key?**
2019 16" and 2020+ 13" models have a physical Esc. On older models, ClaudeBar adds an on-screen Esc automatically.

**Something not working?**
Run `~/Applications/ClaudeBar.app/Contents/MacOS/ClaudeBar --selftest`. It checks your config, renders every widget, tests brightness, volume, mic, audio outputs, CPU, battery, network and the Claude hooks, then puts everything back how it was.

**Why does it ask for Accessibility / Automation permission?**
- Esc, F-keys, `keys:` actions and media keys post keystrokes, which needs Accessibility permission.
- Now playing asks Spotify/Music what's playing, and the Dark mode button asks System Events. Both need Automation permission.

You'll only see each prompt if you use that widget.

**Does it work without Claude Code?**
Yes. Leave out the `claude*` widgets and it's a general-purpose Touch Bar customizer.

**Will my Mac warn me it's malware?**
No if you use the curl installer: curl downloads don't carry macOS's quarantine flag, and the installer checks the release's SHA-256 before installing. If you download the zip in a browser, macOS will say it's from an unidentified developer, because the app isn't notarized (that needs a paid Apple account). Right-click → **Open** once. It's MIT-licensed source you can read or build yourself; see [SECURITY.md](SECURITY.md).

**Does it work for Claude chat or only Claude Code?**
Both. The plan-limit ring and the `claude-app` button cover Claude as a whole. Live working / done / needs-you status tracks Claude Code sessions (terminal, IDEs and the desktop app's Code tab), because that's what exposes per-session status.

**Is this made by Anthropic?**
No. ClaudeBar is an independent fan project and isn't affiliated with or endorsed by Anthropic. Clawd and Claude are Anthropic's.

## Development

```bash
./build.sh --native                       # build for this Mac only (fast)
./build.sh                                # universal build
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --selftest      # renders every widget + tests every control, then restores them
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --list-widgets
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --island-demo    # try the notch island on any Mac
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --contact-sheet /tmp/all.png   # every widget, live data
scripts/make-assets.sh                    # regenerate README screenshots/GIFs from demo data
```

No Xcode project, no dependencies: about 5,500 lines of Swift in `Sources/` plus a small Objective-C now-playing helper in `Helper/`.

---

<sub>Keywords: MacBook Pro Touch Bar customization, MacBook notch Dynamic Island app, NotchNook alternative, custom Touch Bar app, Claude Code Touch Bar, Claude Code status, Clawd, Anthropic Claude, AI coding agent notifications, MTMR alternative, BetterTouchTool alternative, Pock alternative, Touch Bar widgets, now playing Touch Bar, Touch Bar Esc key, macOS Touch Bar app.</sub>

MIT License
