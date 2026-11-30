<div align="center">

<img src="docs/img/icon.png" width="120" alt="ClaudeBar app icon: pixel Clawd">

# ClaudeBar: a Claude Code Touch Bar for MacBook Pro

**Turn your MacBook Pro Touch Bar into a Claude Code dashboard.** An 8-bit Clawd reacts to whatever Claude is doing. You get live prompt status and "done" alerts, token usage, and your real plan limits. On top of that there are 49 widgets: now playing with a spinning vinyl, CPU, battery, weather, a pomodoro timer and more. It's all configured from one file.

Free and open-source. A native Swift app that uses only a few percent of CPU. It's an alternative to MTMR, BetterTouchTool and Pock, built for people who code with Claude.

[Install](#install) · [Widgets](#widgets) · [Customize](#customize) · [FAQ](#faq) · [Website](https://danielibraev.github.io/claude-touch-bar/)

![ClaudeBar running on a MacBook Pro Touch Bar: pixel Clawd walking while Claude Code works, then celebrating when the prompt is done](docs/img/claudebar.gif)

</div>

## Why

You send Claude a prompt and switch to another window. With ClaudeBar you stop alt-tabbing back to check on it:

- **Clawd walks** while any Claude Code session is working, and the Claude Code spinner (`✳ ✶ ✻`) and a timer run beside it.
- **Clawd jumps and throws its arms up** when a prompt finishes, and the bar flashes green: `✓ Done · Refactor auth flow · finished in 1m 27s`.
- **Clawd waves a red `!`** when Claude needs your permission. Tap it to jump straight to that session (Terminal, iTerm, VS Code or the Claude app).
- **Usage at a glance:** tokens today, in the last 5 hours or the last 7 days, plus your real **5-hour and weekly plan limit %**.

It still does everything the stock Touch Bar does (brightness, volume, mute, Esc) and a lot more.

## Install

Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/DanielIbraev/claude-touch-bar/main/install.sh | bash
```

The installer:
- downloads the universal app (Apple Silicon and Intel) to `~/Applications`
- adds two tiny Claude Code hooks, after backing up your settings
- starts ClaudeBar now, and at every login

**Always on:** if macOS takes the Touch Bar back (after sleep, lock, or a TouchBarServer restart), ClaudeBar reclaims it within 2 seconds. If the app ever crashes, it restarts automatically.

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

**Requirements:** a MacBook Pro with a Touch Bar (2016–2022, Intel or Apple Silicon) on macOS 12 Monterey or later. Claude Code is optional; everything else works without it.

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

49 widgets, all functional. Each one accepts `width`, `priority` (`low`/`high`), `background`, and `tap` / `hold` [actions](#actions).

**Claude**

| Widget | What it does |
|---|---|
| `claude` | Pixel Clawd plus live status of all your Claude Code sessions: working timer, done, needs you. Tap the text to jump to the session; tap Clawd for a reaction |
| `claude-avatar` | Just Clawd, reacting to what Claude is doing |
| `claude-usage` | Tokens and prompts with a sparkline and plan-limit ring. Tap to cycle today / 5h / 7 days (`mode`) |
| `claude-limits` | Your real 5-hour and weekly plan limits as bars, with reset countdowns |
| `claude-sessions` | One dot per open session: orange = working, green = just finished, amber = needs you |
| `claude-new` | Start a new `claude` session in Terminal (`dir`, `command`, `app`) |

**Media**

| Widget | What it does |
|---|---|
| `now-playing` | Spinning vinyl with album art, scrolling title and progress bar. Tap to play/pause (or open your player when nothing's on), swipe for next/previous, hold to open the player. Works with Spotify and Apple Music (`player` sets which one opens) |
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
| `pomodoro` | Focus timer with a progress ring (`minutes`). Tap to start/pause, hold to reset |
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

Everything lives in **`~/.claudebar/config.json`** (menu bar Clawd → *Customize…*). Save the file and the Touch Bar reloads instantly. Comments and trailing commas are allowed.

```jsonc
{
  "accent": "#D97757",            // highlight color
  "escButton": "auto",            // auto | always | never
  "fps": 30,                      // animation frame rate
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
| Now playing | AppleScript to Spotify / Music (works on macOS 15.4+, where MediaRemote is locked down) |
| Full-width Touch Bar | The same private `DFRFoundation` API that MTMR and Pock use |

Nothing is sent anywhere. The only network calls come from the `weather` and `crypto` widgets, and only if you add them.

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

**Is this made by Anthropic?**
No. ClaudeBar is an independent fan project and isn't affiliated with or endorsed by Anthropic. Clawd and Claude are Anthropic's.

## Development

```bash
./build.sh --native                       # build for this Mac only (fast)
./build.sh                                # universal build
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --selftest      # renders every widget + tests every control, then restores them
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --list-widgets
scripts/make-assets.sh                    # regenerate README screenshots/GIFs from demo data
```

No Xcode project, no dependencies: about 3,800 lines of Swift in `Sources/`.

---

<sub>Keywords: MacBook Pro Touch Bar customization, custom Touch Bar app, Claude Code Touch Bar, Claude Code status, Clawd, Anthropic Claude, AI coding agent notifications, MTMR alternative, BetterTouchTool alternative, Pock alternative, Touch Bar widgets, now playing Touch Bar, Touch Bar Esc key, macOS Touch Bar app.</sub>

MIT License
