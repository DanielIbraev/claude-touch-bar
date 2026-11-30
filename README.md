<div align="center">

<img src="docs/img/icon.png" width="120" alt="ClaudeBar app icon: pixel Clawd">

# ClaudeBar: Claude on your Touch Bar (or your notch)

**Make your MacBook's Touch Bar, or the notch on newer MacBooks, look cool and actually useful.**
An 8-bit Clawd (Claude Code's mascot) lives on it and reacts to what Claude is doing. Around him sit your music, battery, brightness, volume and more.

Free · open source · 100% local (no accounts, no API keys, no internet) · about 1 MB

[Install](#install) · [Make it yours](#make-it-yours) · [Notch Macs](#no-touch-bar-the-notch-becomes-a-dynamic-island) · [Widgets](#all-48-widgets) · [Privacy](#private-by-design) · [FAQ](#faq) · [Website](https://danielibraev.github.io/claude-touch-bar/)

**🎬 Watch it in 30 seconds** (sound on)

</div>

https://github.com/user-attachments/assets/8fe369e1-4729-4900-88a1-a01bbc2bdb3f

<div align="center">

<sub>Rendered frame by frame from the real app and its real editor, with an original chiptune made in code. Download it (plus a 4:5 cut) from the [latest release](https://github.com/DanielIbraev/claude-touch-bar/releases/latest), or see how it's made in [`video/`](video/).</sub>

![When your Mac starts, Clawd puts on a hard hat and hammers your widgets into place](docs/img/intro.gif)
<br><sub>Every time your Mac starts, Clawd puts on his hard hat and builds <i>your</i> layout: hammer, sparks, a little glow, then he hops into his seat (about 5 seconds; tap to skip).</sub>

![ClaudeBar on a MacBook Pro Touch Bar: Clawd working, then celebrating when Claude finishes](docs/img/claudebar.gif)

</div>

## What it does

- 🟧 **Clawd shows what Claude is doing:**
  - He walks while Claude works.
  - He jumps and cheers when your answer is ready.
  - He waves a red **!** when Claude needs your OK.
  - He naps when things are quiet.
- ✅ **Know the moment Claude is done.** The bar flashes green: `✓ Done · your task · 1m 27s`. Tap it to jump back.
- 📊 **See your Claude plan limits all the time**: how full your 5-hour window is and when it resets, plus the week. The numbers are exact when Claude Code reports them, and otherwise worked out on your Mac from your own history (marked ≈).
- 🎵 **Now playing, from any app:** YouTube Music, YouTube in your browser, Spotify, Apple Music, Podcasts. It's shown on a spinning record; swipe to skip.
- ☀️ 🔊 **Brightness and volume work like they always did.** Tap for a big slider, or press and slide.
- 🔋 **Battery that says what it's doing:** "⚡ Charging", "Plugged in" or "3h 12m left".
- ✨ **48 widgets in all:** a focus timer, world clock, next calendar event, CPU, Wi-Fi, dark mode, mic mute and more.
- 🔒 **Always on.** It starts with your Mac, stays lit while you use it, and fixes itself if anything goes wrong.

## Install

Open **Terminal** (press ⌘ Space, type *Terminal*), paste this and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/DanielIbraev/claude-touch-bar/main/install.sh | bash
```

That's it. Watch your Touch Bar (or your notch) 👀

<details>
<summary>Other ways to install, and how to uninstall</summary>

- **Download:** get `ClaudeBar.zip` from [Releases](https://github.com/DanielIbraev/claude-touch-bar/releases/latest) and drag the app to Applications. The first time, right-click it and choose **Open**.
- **Uninstall** (your normal Touch Bar comes right back):
  ```bash
  curl -fsSL https://raw.githubusercontent.com/DanielIbraev/claude-touch-bar/main/uninstall.sh | bash
  ```

</details>

**Works on:** any Mac with macOS 12 or newer. MacBook Pros with a Touch Bar (2016–2022) use the Touch Bar; every other Mac gets a [notch island](#no-touch-bar-the-notch-becomes-a-dynamic-island). Claude is optional; it's a great Touch Bar without it too.

## Make it yours

Click **Clawd in your menu bar → Customize…**

![The Customize window: your bar at the top, starter looks, and a gallery of widgets to add](docs/img/customize.png)

It works like editing widgets on an iPhone:

1. **Your bar is at the top.** Drag widgets to move them, click **−** to remove one, or click a widget for its few options (size, city, timer length…).
2. **Starter looks:** one click for a ready-made layout: *Claude Focus*, *Music Lover*, *Minimal* or *Everything*.
3. **Add widgets:** browse the gallery (Claude, Music, Controls, Info, Shortcuts) and click **+**.
4. **Settings:** startup animation, keep the Touch Bar on, a chime when Claude finishes, and your favorite color.

Everything updates on your Touch Bar instantly. There's no Save button, and **Undo** is always there.

| Pages | |
|---|---|
| **Main** | ![main page](docs/img/main.png) |
| **Tools** (tap ▦) | ![tools page](docs/img/tools.png) |
| **System** | ![system page](docs/img/system.png) |
| **Tap ☀︎** | ![brightness panel](docs/img/panel-brightness.png) |
| **Tap 🔊** | ![volume panel](docs/img/panel-volume.png) |

## No Touch Bar? The notch becomes a Dynamic Island

On newer MacBooks with a notch, ClaudeBar lives around the notch, like the iPhone's Dynamic Island:

![ClaudeBar's notch island: collapsed, prompt done, now playing, and expanded on hover](docs/img/island.png)

- **Resting:** Clawd and a small status sit either side of the notch.
- **Pops down** for a few seconds when Claude finishes, needs you, or a new song starts.
- **Hover** the notch to open your widgets. Click anything.

You pick the widgets in the same Customize window (the **Notch** tab).

## All 48 widgets

![Music widgets](docs/img/music.gif)
![Widgets](docs/img/gallery-media.png)
![Widgets](docs/img/gallery-focus.png)
![Widgets](docs/img/gallery-custom.png)

| | |
|---|---|
| **Claude** | Claude status · Clawd · Plan limits · Claude usage · Sessions · Ask Claude · New Claude Code |
| **Music** | Now playing (any app) · Music controls · Equalizer · Sound output (speakers ↔ AirPods) |
| **Controls** | Brightness · Volume · Mute · Mic mute · Night Shift · Keyboard light · Stay awake · Dark mode · Lock · Screenshot · Screen off |
| **Info** | Clock · Battery · CPU & memory · Focus timer · World clock · Next event · Date · Stopwatch · Internet speed · Storage · CPU graph · Wi-Fi · Uptime |
| **Shortcuts** | Open apps · App shortcut · App controls · Esc · F-keys · Shortcut keys · Custom buttons · Text · Page switch · Space · Script output |

## Private by design

- **100% local.** ClaudeBar never connects to the internet: no APIs, no API keys, no accounts, no tracking, no cost. Everything comes from your own Mac.
- **Light:**

  | | |
  |---|---|
  | Download | ~1 MB |
  | Memory | ~13 MB |
  | CPU | a few percent of one core while animating |

  Animations run on the Mac's graphics hardware and pause when the bar isn't visible.
- **Open source** (MIT). [SECURITY.md](SECURITY.md) lists exactly what it reads and changes.

## FAQ

**How do I change what's on my bar?**
Click Clawd in your menu bar → **Customize…** See [Make it yours](#make-it-yours).

**How do I get my normal Touch Bar back?**
Click Clawd in the menu bar → **Quit ClaudeBar**. To see an app's own buttons for a moment, tap **App keys** on the Tools page.

**Is it safe? Will my Mac warn me?**
With the Terminal install, there's no warning: the installer checks the download's fingerprint before installing. If you download the zip in a browser, macOS says it's from an "unidentified developer", because notarizing needs a paid Apple account. Right-click → **Open** once. The code is open for anyone to read.

**Does it cost anything or use my Claude account?**
No. It's free, and it only reads files Claude already keeps on your Mac.

**My Touch Bar used to go dark after a minute.**
Turn on **Keep Touch Bar on** in Customize. When macOS starts to dim it, ClaudeBar re-lights it within a quarter second. It still sleeps with your screen.

**After closing the lid, my Touch Bar went back to normal.**
Fixed in 1.4: after sleep, wake or unlock, ClaudeBar rebuilds its Touch Bar from scratch, because macOS drops the old one. Clicking **Show ClaudeBar** in the menu does the same.

**How does it know my plan limits without going online?**
1. Claude Code's terminal status line reports exact numbers; ClaudeBar uses them when they're fresh.
2. Otherwise it reads your local transcripts: the 5-hour window starts with your first message and resets 5 hours later. The fill level is calibrated from the moments you actually hit your limit before.

If there's no history yet, it shows usage and the reset time instead of a guess.

**Does it work with Claude chat or only Claude Code?**
Both. Plan limits and the "Ask Claude" button cover Claude as a whole. The live "working / done / needs you" status comes from Claude Code (terminal, VS Code, or the Claude app's Code tab).

**Is this made by Anthropic?**
No. It's an independent fan project, not affiliated with or endorsed by Anthropic. Claude and Clawd belong to Anthropic.

<details>
<summary><b>For developers</b>: settings file, automation, writing widgets, building</summary>

### Settings file
Everything Customize does is saved in `~/.claudebar/config.json` (menu → Customize → Advanced → *Open settings file*). Every widget accepts `width`, `priority`, `tap` and `hold`. Actions:
- `open:Safari`
- `url:https://…`
- `shell:say hi`
- `keys:cmd+shift+4`
- `page:tools`

```jsonc
{
  "accent": "#D97757", "keepAwake": true, "bootAnimation": true, "fps": 20,
  "island": { "mode": "auto" },             // auto | on | off
  "pages": [{ "name": "main", "items": [
    "page:tools", { "type": "claude", "width": 286 }, { "type": "now-playing", "width": 170 },
    { "type": "script", "command": "git -C ~/code/app branch --show-current", "symbol": "arrow.triangle.branch" },
    "spacer", { "type": "brightness", "style": "compact" }, { "type": "volume", "style": "compact" }
  ]}]
}
```

### Automation
```bash
open claudebar://customize     # open the editor
open claudebar://page/system   # switch page
open claudebar://panel/volume  # open the volume panel
open claudebar://brightness/60 # set brightness / volume (0–100)
open claudebar://intro         # replay the startup animation
```

### How it works
| Feature | Source |
|---|---|
| Claude status | `~/.claude/sessions/*.json`, plus a tiny hook for "needs your OK" |
| Plan limits | Claude Code's statusline data when present; otherwise the 5-hour window and fill level worked out from your local transcripts and past limit events |
| Usage | Your local transcripts |
| Now playing | The system Now Playing feed, read by a small helper inside Apple's `/usr/bin/perl` (needed on macOS 15.4+) |
| Full-width Touch Bar, brightness, dimming | Private macOS frameworks, the same ones MTMR and Pock use |

See [SECURITY.md](SECURITY.md).

### Build & test
```bash
./build.sh --native                                            # build for this Mac
./install.sh --from-source                                      # build + install
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --selftest         # checks every widget & control, restores them
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --island-demo      # try the notch island on any Mac
scripts/make-assets.sh                                          # regenerate these screenshots/GIFs
video/make-video.sh                                             # re-render the promo video + soundtrack
```
Writing a widget is one small Swift class. See [CONTRIBUTING.md](CONTRIBUTING.md).

</details>

---

<sub>Keywords: MacBook Pro Touch Bar customization, custom Touch Bar app, MacBook notch Dynamic Island app, Claude Code Touch Bar, Claude Code notification, Clawd, Anthropic Claude, MTMR alternative, BetterTouchTool alternative, Pock alternative, NotchNook alternative, Touch Bar widgets, now playing Touch Bar, YouTube Music Touch Bar.</sub>

MIT License
