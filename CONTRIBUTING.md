# Contributing to ClaudeBar

New widgets, fixes and ideas are all welcome.

## Build

```bash
./build.sh --native     # fast build for this Mac
./install.sh            # install your build and restart it
```

You only need the Xcode Command Line Tools (`xcode-select --install`). There's no Xcode project and no dependencies.

## Project layout

```
Sources/
  Core/       App lifecycle, config, Widget base class + registry, notch island, Customize window, previews, self-test
  Services/   Data sources: Claude sessions, token usage, CPU/battery/network, audio, media, keyboard
  Widgets/    Every widget, grouped by theme (Claude, media, controls, info) + the pixel Clawd
Helper/       Now-playing adapter (runs inside /usr/bin/perl to read the system Now Playing info)
scripts/      Claude Code hook + statusline, asset generator
docs/         README images, showcase config, GitHub Pages site
```

## Write a widget in 3 steps

```swift
final class HelloWidget: Widget {
    override class var defaultWidth: CGFloat { 90 }

    override func draw(_ dirtyRect: NSRect) {      // flipped coords, 30pt tall
        panel()                                     // the standard rounded background
        twoLine("Hello", config.string("name")?.uppercased() ?? "WORLD")
    }

    override func defaultTap(at p: NSPoint) { NSSound.beep() }
}
```

1. Put the class in a file under `Sources/Widgets/`.
2. Register it in `Registry.all` (`Sources/Core/Widget.swift`) with a name and one-line summary.
3. Use it: `{ "type": "hello", "name": "Clawd" }` in `~/.claudebar/config.json`.

Useful hooks:
- `update()`: runs once a second.
- `animate(frame:)`: runs every frame, but only if you return `true` from `wantsAnimation`.
- Gestures: `swiped(_:)` and `defaultHold()`.
- Shared data: `env.system`, `env.claude`, `env.media`, `env.usage`, `env.network`. Each is created lazily the first time a widget uses it.
- Demo mode: check `Clock.isDemo` to return demo data, so `scripts/make-assets.sh` can render your widget.

Your widget automatically works in the notch island too (it gets mouse clicks instead of touches), and it shows up in the **Customize…** window's catalog. Add its options to `WidgetOptions.specific` in `Customizer.swift` so people can edit them there.

To preview without a Touch Bar:

```bash
build/ClaudeBar.app/Contents/MacOS/ClaudeBar --render-preview /tmp/out --config my-test-config.json
```

## Guidelines

- Keep it functional: every widget should show real data or do something real.
- Be light on CPU. Redraw only what changes, and only animate when something is happening.
- Don't make network calls unless the user opted in by adding a widget that needs them.
