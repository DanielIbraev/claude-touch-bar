<div align="center">

<img src="docs/img/icon.png" width="120" alt="ClaudeBar app icon: pixel Clawd">

# ClaudeBar: Claude on your Touch Bar (or your notch)

**Make your MacBook's Touch Bar, or the notch on newer MacBooks, look cool and actually useful.**
An 8-bit Clawd (Claude Code's mascot) lives on it and reacts to what Claude is doing. Around him sit your music, battery, brightness, volume and more.

Free · open source · 100% local (no accounts, no API keys, no internet) · about 1 MB

[Install](#install) · [Make it yours](#make-it-yours) · [Tap to expand](#tap-anything-to-expand-it) · [Notch Macs](#no-touch-bar-the-notch-becomes-a-dynamic-island) · [Widgets](#all-48-widgets) · [Privacy](#private-by-design) · [FAQ](#faq) · [Website](https://danielibraev.github.io/claude-touch-bar/)

**🎬 Watch it in 35 seconds** (sound on, with voice-over)

</div>

https://github.com/user-attachments/assets/faf8dbf5-05a6-43cc-877f-9c53f6e76b4b

<div align="center">

<sub>Rendered frame by frame from the real app and its real editor, with a lo-fi chiptune made in code and a voice-over by [Kokoro](https://github.com/hexgrad/kokoro), an open-source voice that runs offline. Download it (plus a 4:5 cut) from the [latest release](https://github.com/DanielIbraev/claude-touch-bar/releases/latest), or see how it's made in [`video/`](video/).</sub>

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
- ✅ **Know the moment Claude is done.** The bar flashes green: `✓ Done · your task · 1m 27s`. Tap it to jump back, right to the Terminal or iTerm tab that session runs in.
- 📊 **See your Claude plan limits all the time**: how full your 5-hour window is and when it resets, plus when your week resets. The 5-hour % is the same number the Claude app shows, read from the Claude app's own files on your Mac (≈ when Claude Code has been busy since).
- 🎵 **Now playing, from any app:** YouTube Music, YouTube in your browser, Spotify, Apple Music, Podcasts. It's shown on a spinning record: tap it for the DJ deck, tap the record to jump straight to what's playing (the exact YouTube Music or YouTube tab, not just the browser), hold to pause, swipe to skip.
- 👆 **Tap anything to expand it:** now playing becomes a DJ deck, the clock shows seconds, date and battery health, your limits show the full picture.
- 🟧 **Poke Clawd** for sunglasses, waves, dance breaks, a coffee in the morning, a jam session when music's on… and tap him five times fast for a secret.
- ☀️ 🔊 **Brightness and volume work like they always did.** Tap brightness for a big slider, tap volume to mute, or press and slide either.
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
4. **Settings:** startup animation, keep the Touch Bar on, a chime when Claude finishes (pick the sound), your favorite color, what tapping the Claude status does, whether it shows what Claude is doing, which limit the usage ring shows, and how long expanded views stay open. Under **Advanced**: when the notch island appears, whether it opens on hover or click, and when it shows its status.

Everything updates on your Touch Bar instantly. There's no Save button, and **Undo** is always there.

| Pages | |
|---|---|
| **Main** | ![main page](docs/img/main.png) |
| **Tools** (tap ▦) | ![tools page](docs/img/tools.png) |
| **System** | ![system page](docs/img/system.png) |
| **Tap ☀︎** | ![brightness panel](docs/img/panel-brightness.png) |

## Tap anything to expand it

Widgets open into a full-width view, the way brightness does on the normal Touch Bar. A mini Clawd on the left reacts to what's on it. They close by themselves after a few seconds, or tap ✕.

| Tap… | You get |
|---|---|
| **✳︎ Claude status** (or the Sessions dots) | ![Claude panel](docs/img/panel-claude.png) Every open Claude Code session at once, from any project, terminal or the Claude app: what you asked, and the grey line Claude shows while it works (*Reading auth.ts*, *Running the tests*, *Thinking…*), with a timer. Needs-you sessions come first. Tap a card to jump to that session; hold the status to jump straight to the one that needs you. |
| **🎵 Now playing** (or hold 🔊 Volume) | ![DJ board](docs/img/panel-dj.png) A DJ deck: the record spins with what's playing, play/skip, stereo meters, a master fader for your volume, mute, and which speakers or headphones you're using (tap to switch). |
| **🕐 Clock, date or battery** | ![time panel](docs/img/panel-time.png) A big clock with live seconds, the full date, how far through the year you are, and battery health, cycle count, charger watts and temperature. |
| **📊 Plan limits or usage** | ![usage panel](docs/img/panel-usage.png) Your 5-hour and weekly limits with exact reset times, where the number comes from, and today's tokens hour by hour. Tap it to recount everything from scratch. |
| **CPU, memory, storage** | ![system panel](docs/img/panel-system.png) CPU with a graph and the busiest apps, memory, free space, network speed and your IP, and uptime. |

### Meet the whole Clawd

![Every Clawd mood: idle, working, happy, attention, sleepy, love, worried, dance, cool, wave, dizzy, party, jam, coffee, charged](docs/img/clawd-moods.png)

Clawd mirrors Claude (working, done, needs you, napping), and when you tap him he picks something that fits the moment: he jams if music is playing, holds a coffee before 11 AM, glows when you're charging, and gets nervous when your 5-hour limit is nearly full. Tap three times fast and he gets dizzy; five times and it's a party.

## No Touch Bar? The notch becomes a Dynamic Island

On newer MacBooks with a notch, ClaudeBar lives around the notch, like the iPhone's Dynamic Island:

![ClaudeBar's notch island: collapsed, prompt done, now playing, and expanded on hover](docs/img/island.png)

- **Resting:** Clawd and a small status sit either side of the notch.
- **Pops down** for a few seconds when Claude finishes, needs you, or a new song starts.
- **Hover** the notch to open your widgets (or set it to open on click). Click anything.
- **Expanded views drop down from the notch too:** click the Claude status for every session at once, the usage ring for your limits, Now playing for the DJ deck.

It turns on by itself whenever there's no Touch Bar to look at: Macs without one, and Touch Bar Macs with the lid closed on an external monitor (it goes away again when you open the lid). **No notch?** ClaudeBar draws a slim one of its own at the top of the screen and grows out of that.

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

**Brightness slowly drifted back down after I changed it.**
Fixed in 1.5.1. With "Automatically adjust brightness" on, macOS keeps a curve of how bright you like the screen in each kind of light. The brightness keys update that curve; older versions of ClaudeBar changed the screen without telling macOS, so auto-brightness eased it back to its own level. ClaudeBar now marks every change as yours, exactly like the keys, so it sticks.

**After closing the lid, my Touch Bar went back to normal.**
Fixed in 1.4: after sleep, wake or unlock, ClaudeBar rebuilds its Touch Bar from scratch, because macOS drops the old one. Clicking **Show ClaudeBar** in the menu does the same.

**How does it know my plan limits without going online?**
1. **5-hour limit:** the Claude desktop app keeps the % it shows you in its own storage on your Mac. ClaudeBar reads that file (read-only, nothing is sent anywhere) and adds any Claude Code use since, marked ≈.
2. **Weekly limit:** each time the Claude app checks your plan, it logs your 5-hour and weekly % to a small file on your Mac (`plan-usage-history.json`). ClaudeBar starts from the latest weekly reading and adds your Claude Code use since, marked ≈. It learns how many tokens make up 1% of *your* week from the app's past readings, so it adapts to your plan (and to plan changes). **Keep it exact:** the Claude app only re-checks your plan in the background if you've clicked its menu-bar icon in the last 24 hours. Click it once a day and ClaudeBar shows the app's exact numbers, picked up within seconds. The usage view tells you when its reading is old.
3. Claude Code's terminal status line, when you use it, gives exact numbers and wins whenever it's newer.
4. With none of these around, it works out the 5-hour window from your local transcripts and shows usage and the reset time.

**Does it work with Claude chat or only Claude Code?**
Both. Plan limits and the "Ask Claude" button cover Claude as a whole. The live "working / done / needs you" status comes from Claude Code (terminal, VS Code, or the Claude app's Code tab).

**Is this made by Anthropic?**
No. It's an independent fan project, not affiliated with or endorsed by Anthropic. Claude and Clawd belong to Anthropic.

<details>
<summary><b>For developers</b>: settings file, automation, writing widgets, building</summary>

### Settings file
Everything Customize does is saved in `~/.claudebar/config.json` (menu → Customize → Advanced → *Open settings file*). Every widget accepts `width` and `priority`, and almost all accept `tap` and `hold` (sliders and the media buttons keep their own gestures). Actions:
- `open:Safari`
- `url:https://…`
- `shell:say hi`
- `keys:cmd+shift+4`
- `page:tools`

```jsonc
{
  "accent": "#D97757", "keepAwake": true, "bootAnimation": true, "fps": 20,
  "island": { "mode": "auto", "open": "hover", "wings": "auto", "peek": true },  // mode: auto | on | off
  "claudeTap": "panel",       // tap the Claude status: "panel" (every session) | "jump"
  "chimeSound": "Glass", "panelSeconds": 12, "showIdleSessions": true, "activityInStatus": true, "usageRing": "auto",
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
open claudebar://panel/claude  # open an expanded view: claude · dj · time · usage · system · brightness · volume
open claudebar://brightness/60 # set brightness / volume (0–100)
open claudebar://intro         # replay the startup animation
```

### How it works
| Feature | Source |
|---|---|
| Claude status | `~/.claude/sessions/*.json`, plus a tiny hook for "needs your OK" |
| What each session is doing | The last few KB of that session's own transcript (your last prompt and Claude's latest step), read only while it's working or the panel is open |
| Plan limits | The Claude app's own local storage (5-hour % and reset times, read-only) and Claude Code's statusline data; otherwise the 5-hour window worked out from your local transcripts |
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
