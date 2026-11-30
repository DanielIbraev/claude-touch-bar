// ClaudeBar promo video, rendered frame by frame from the real widgets and the real editor.
//
//   video/make-video.sh          builds this, renders 16:9 + 4:5, adds the soundtrack
//
// It films the actual ClaudeBar widgets (demo data) through a virtual camera over a drawn
// MacBook keyboard, with a time-of-day sky and pixel-font captions. Raw frames are piped to ffmpeg.

import AppKit
import CoreText
import SwiftUI

// MARK: - Setup

let argv = CommandLine.arguments
func arg(_ f: String) -> String? { argv.firstIndex(of: f).flatMap { $0 + 1 < argv.count ? argv[$0 + 1] : nil } }
let W = CGFloat(Double(arg("--width") ?? "1920")!)
let H = CGFloat(Double(arg("--height") ?? "1080")!)
let fps = Double(arg("--fps") ?? "30")!
let out = arg("--out") ?? "video.mp4"
let onlyFrame = arg("--frame").flatMap(Double.init)       // render a single PNG at this time (for review)
let vertical = H > W

_ = NSApplication.shared
for f in ["Silkscreen-Regular.ttf", "Silkscreen-Bold.ttf"] {
    let url = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        .appendingPathComponent("../video/fonts/\(f)").standardizedFileURL
    let alt = URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/video/fonts/\(f)")
    CTFontManagerRegisterFontsForURL((FileManager.default.fileExists(atPath: url.path) ? url : alt) as CFURL, .process, nil)
}
func pixel(_ size: CGFloat, bold: Bool = false) -> NSFont {
    NSFont(name: bold ? "Silkscreen-Bold" : "Silkscreen", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .bold)
}
func rounded(_ size: CGFloat, _ w: NSFont.Weight = .semibold) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: w)
    return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
}

Clock.demoTime = 0
let cream = Theme.cream

func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c < 0.5 ? 4 * c * c * c : 1 - pow(-2 * c + 2, 3) / 2 }
func mix(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
func mix(_ a: NSColor, _ b: NSColor, _ t: Double) -> NSColor { a.blended(withFraction: CGFloat(min(1, max(0, t))), of: b) ?? b }
func date(_ h: Int, _ m: Int) -> Date {
    var c = Calendar.current.dateComponents([.year, .month, .day], from: Date()); c.hour = h; c.minute = m
    return Calendar.current.date(from: c)!
}

// MARK: - Pages filmed

let mainItems: [Any] = ["page:tools", ["type": "claude", "width": 286], ["type": "claude-usage", "width": 146],
                        ["type": "now-playing", "width": 170], ["type": "stats", "width": 92], ["type": "clock", "width": 82],
                        "spacer", ["type": "brightness", "style": "compact"], ["type": "volume", "style": "compact"]]
func page(_ items: [Any]) -> PageConfig { PageConfig(name: "v", items: items.compactMap(WidgetConfig.init)) }

func summary(_ kind: ClaudeMonitor.Kind, _ title: String, _ sub: String, celebrate: Bool = false) -> ClaudeMonitor.Summary {
    ClaudeMonitor.Summary(kind: kind, title: title, subtitle: sub, celebrate: celebrate, workingCount: kind == .working ? 1 : 0)
}

// MARK: - Scenes

struct Cam { let t: Double; let x0: CGFloat; let x1: CGFloat }

final class Scene {
    let start: Double, end: Double
    let clocks: [(Double, String)]
    let captions: [(Double, String)]
    var clock: String? { clocks.first?.1 }
    let sky: (NSColor, NSColor)
    let cams: [Cam]
    var render: (Double) -> NSImage?          // local time → bar image (1004×30 pt)
    var setup: (Double) -> Void = { _ in }    // set Demo.* for this local time
    var tint: NSColor? = nil
    var fadeOut: Double? = nil                // local time the bar starts fading out
    var special: String? = nil                // "island" | "end"

    init(_ s: Double, _ e: Double, clock: [(Double, String)], captions: [(Double, String)], sky: (UInt32, UInt32), cams: [Cam],
         render: @escaping (Double) -> NSImage? = { _ in nil }) {
        start = s; end = e; self.clocks = clock; self.captions = captions
        self.sky = (Theme.rgb(sky.0), Theme.rgb(sky.1)); self.cams = cams; self.render = render
    }

    func cam(_ t: Double) -> (CGFloat, CGFloat) {
        guard var a = cams.first else { return (-60, 1064) }
        for c in cams { if c.t <= t { a = c } }
        guard let i = cams.firstIndex(where: { $0.t > t }) else { return (a.x0, a.x1) }
        let b = cams[i]
        let k = ease((t - a.t) / max(0.01, b.t - a.t))
        return (mix(a.x0, b.x0, k), mix(a.x1, b.x1, k))
    }
}

func barImage(_ bar: PreviewBar, _ t: Double) -> NSImage {
    let rep = bar.render(at: t, scale: 5)
    let img = NSImage(size: rep.size); img.addRepresentation(rep); return img
}

let full: (CGFloat, CGFloat) = (-70, 1074)
var scenes: [Scene] = []

// ---------------------------------------------------------------------------------------------
// Timeline (≈28 s): hook → before → Clawd builds → day montage → the editor → 48 widgets → notch → end
// ---------------------------------------------------------------------------------------------

// 1 · Hook
let hook = Scene(0, 2.4, clock: [], captions: [], sky: (0x0B0A0A, 0x15110F), cams: [])
hook.special = "hook"
scenes.append(hook)

// 2 · Before: the stock Touch Bar
let before = Scene(2.4, 4.4, clock: [], captions: [(0, "Your Touch Bar right now:"), (0.9, "…kinda useless 😐")],
                   sky: (0x1A1A1E, 0x26262C), cams: [Cam(t: 0, x0: full.0, x1: full.1)])
before.special = "before"
scenes.append(before)

// 3 · Clawd builds the bar (hard hat + hammer), sped up a little
Demo.now = date(9, 0)
Demo.summary = { _ in summary(.working, "Refactor auth flow", "working · 1:23") }
let bootEnv = Env(); bootEnv.system.demo(0); bootEnv.media.demo()
Clock.demoTime = 2
let boot = BootWidget.make(page: page(mainItems), width: 1004, env: bootEnv)
boot.translatesAutoresizingMaskIntoConstraints = true
boot.frame = NSRect(x: 0, y: 0, width: 1004, height: 30)
let bootSpeed = 1.2
let buildLen = boot.total / bootSpeed + 0.3
let s3 = Scene(4.4, 4.4 + buildLen, clock: [], captions: [(0, "Meet Clawd. He builds your bar."), (buildLen - 1.1, "…then gets to work.")],
               sky: (0x231C33, 0x4A2D3B),
               cams: [Cam(t: 0, x0: 560, x1: 1074), Cam(t: buildLen * 0.55, x0: full.0, x1: full.1)])
s3.render = { t in
    Clock.demoTime = min(boot.total - 0.01, t * bootSpeed)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 5020, pixelsHigh: 150, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 1004, height: 30)
    boot.cacheDisplay(in: boot.bounds, to: rep)
    let img = NSImage(size: rep.size); img.addRepresentation(rep); return img
}
scenes.append(s3)
var t0 = s3.end

// 4 · Day montage — quick beats
let workBar = PreviewBar(page: page(mainItems), env: Env())
let beat = 1.15
let s4 = Scene(t0, t0 + beat * 2, clock: [(0, "10:30 AM"), (beat, "10:32 AM")], captions: [(0, "Claude's working…"), (beat, "✓ Done. Clawd cheers.")],
               sky: (0x1B2742, 0x2C4868), cams: [Cam(t: 0, x0: -40, x1: 470)])
s4.setup = { t in
    Demo.now = date(10, t < beat ? 30 : 32); Demo.mood = nil
    Demo.summary = { bt in bt < beat
        ? summary(.working, "Refactor auth flow", "working · \(Fmt.clock(83 + bt))")
        : summary(.done, "Done · Refactor auth flow", "finished in 1m 27s", celebrate: true) }
}
s4.render = { t in barImage(workBar, t) }
scenes.append(s4); t0 = s4.end

let musicBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "now-playing", "width": 300],
                                      ["type": "visualizer", "width": 96], ["type": "media-controls", "width": 110],
                                      ["type": "output-device", "width": 170], "spacer",
                                      ["type": "brightness", "style": "compact"], ["type": "volume", "style": "compact"]]), env: Env())
let s5 = Scene(t0, t0 + beat, clock: [(0, "12:00 PM")], captions: [(0, "Music from any app.")], sky: (0x1D3552, 0x3D6F94),
               cams: [Cam(t: 0, x0: -40, x1: 620)])
s5.setup = { _ in Demo.now = date(12, 0); Demo.mood = "jam"; Demo.summary = { _ in summary(.idle, "", "") } }
s5.render = { t in barImage(musicBar, t) }
scenes.append(s5); t0 = s5.end

let askBar = PreviewBar(page: page(mainItems), env: Env())
let s6 = Scene(t0, t0 + 1.3, clock: [(0, "2:15 PM")], captions: [(0, "Knows when Claude needs you.")], sky: (0x1C2E46, 0x34567A),
               cams: [Cam(t: 0, x0: -40, x1: 470)])
s6.setup = { _ in
    Demo.now = date(14, 15); Demo.mood = nil
    Demo.summary = { _ in summary(.attention, "Needs you · Deploy script", "Claude needs your permission to use Bash") }
}
s6.render = { t in barImage(askBar, t) }
scenes.append(s6); t0 = s6.end

let battBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "battery", "width": 130],
                                     ["type": "claude-limits", "width": 160], ["type": "clock", "width": 82], "spacer",
                                     ["type": "brightness", "style": "compact"], ["type": "volume", "style": "compact"]]), env: Env())
let s7 = Scene(t0, t0 + 1.35, clock: [(0, "4:40 PM")], captions: [(0, "⚡ Charging · plan limits · at a glance.")], sky: (0x34262C, 0x8A4A2F),
               cams: [Cam(t: 0, x0: -50, x1: 520)])
s7.setup = { _ in Demo.now = date(16, 40); Demo.battery = (31, true, true); Demo.mood = "charged"; Demo.summary = { _ in summary(.idle, "", "") } }
s7.render = { t in barImage(battBar, t) }
scenes.append(s7); t0 = s7.end

let focusBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "pomodoro", "width": 130],
                                      ["type": "clock", "width": 82], "spacer", ["type": "brightness", "style": "compact"],
                                      ["type": "volume", "style": "compact"]]), env: Env())
let s8 = Scene(t0, t0 + 1.35, clock: [(0, "6:00 PM")], captions: [(0, "Focus timer: done 🎉")], sky: (0x351E2C, 0x96453A),
               cams: [Cam(t: 0, x0: -50, x1: 330)])
s8.setup = { t in Demo.now = date(18, 0); Demo.battery = (64, true, true); Demo.pomodoro = t < 0.45 ? 0.85 + t / 3 : 1; Demo.mood = t < 0.45 ? "working" : "party" }
s8.render = { t in barImage(focusBar, t) }
scenes.append(s8); t0 = s8.end

// 4b · Tap to expand: each widget opens a full-width view
let panelBeat = 1.45
for (i, (kind, caption, clock, mood)) in [("dj", "Tap volume → a DJ deck 🎛", "8:10 PM", "jam"),
                                         ("time", "Tap the clock → seconds, date, battery", "8:11 PM", nil),
                                         ("usage", "Tap your limits → the full picture", "8:12 PM", nil)].enumerated() {
    let items: [Any] = [["type": "page", "target": "__back", "symbol": "xmark"]] + AppDelegate.panelItems(kind, escW: 0).map { c in
        var d: [String: Any] = ["type": c.type]; for (k, v) in c.options { d[k] = v }; return d }
    let bar = PreviewBar(page: page(items), env: Env())
    let sc = Scene(t0, t0 + panelBeat, clock: [(0, clock)], captions: [(0, caption)], sky: (0x241A2E, 0x4A2F55),
                   cams: [Cam(t: 0, x0: -30, x1: 560), Cam(t: 0.25, x0: -30, x1: 560), Cam(t: panelBeat - 0.1, x0: 440, x1: 1030)])
    sc.setup = { _ in
        Demo.now = date(20, 10 + i); Demo.battery = (82, true, true); Demo.mood = mood; Demo.pomodoro = nil
        Demo.summary = { _ in summary(.idle, "", "") }
    }
    sc.render = { t in barImage(bar, t) }
    scenes.append(sc); t0 = sc.end
}

// 5 · The real editor (Customize window) — rendered live, driven by a script, Touch Bar updating underneath
let s9 = Scene(t0, t0 + 5.6, clock: [], captions: [(0, "Make it yours in seconds."), (2.6, "Changes show up instantly.")],
               sky: (0x1A1613, 0x2A1E18), cams: [])
s9.special = "editor"
s9.setup = { _ in Demo.pomodoro = nil; Demo.mood = nil; Demo.battery = nil; Demo.summary = { _ in summary(.working, "Refactor auth flow", "working · 1:24") } }
scenes.append(s9); t0 = s9.end

// 6 · 48 widgets
let s10 = Scene(t0, t0 + 1.9, clock: [], captions: [], sky: (0x15131A, 0x22202A), cams: [])
s10.special = "carousel"
scenes.append(s10); t0 = s10.end

// 7 · The notch
let islandEnv = Env(); islandEnv.media.demo()
let island = IslandController(env: islandEnv, config: [:], simulate: true)
island.setNotchForPreview(NSSize(width: 190, height: 32))
let s11 = Scene(t0, t0 + 2.6, clock: [], captions: [(0, "No Touch Bar?"), (0.8, "It lives in your notch.")],
                sky: (0x101218, 0x1A1D26), cams: [])
s11.special = "island"
s11.setup = { t in
    Demo.mood = nil
    Demo.summary = { _ in t < 0.9 ? summary(.working, "Refactor auth flow", "working · 1:24")
                                  : summary(.done, "Done · Refactor auth flow", "finished in 1m 27s · tap to open", celebrate: true) }
}
scenes.append(s11); t0 = s11.end

// 8 · End card
let s12 = Scene(t0, t0 + 4.0, clock: [], captions: [], sky: (0x1A1613, 0x2A1E18), cams: [])
s12.special = "end"
scenes.append(s12)

let total = scenes.last!.end

// MARK: - Drawing

let ctxRep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
                              hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: Int(W) * 4, bitsPerPixel: 32)!

/// Keyboard + Touch Bar in "world" coordinates (Touch Bar points; bar occupies x 0…1004, y 0…30).
func drawDesk(_ c: CGContext, bar: NSImage?, sky: NSColor, fade: CGFloat) {
    // aluminium deck
    let deck = NSBezierPath(roundedRect: NSRect(x: -90, y: -26, width: 1184, height: 520), xRadius: 22, yRadius: 22)
    NSGradient(colors: [Theme.rgb(0x34363C), Theme.rgb(0x222327)])?.draw(in: deck, angle: -90)
    Theme.rgb(0x4A4C53).setStroke(); deck.lineWidth = 1; deck.stroke()
    // physical Esc + Touch ID
    let key = { (r: NSRect, label: String?) in
        let p = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        Theme.rgb(0x111214).setFill(); p.fill()
        NSColor(white: 1, alpha: 0.06).setStroke(); p.lineWidth = 0.6; p.stroke()
        if let label { drawText(label, font: .systemFont(ofSize: 7, weight: .medium), color: NSColor(white: 1, alpha: 0.55),
                                in: NSRect(x: r.minX, y: r.midY - 4.5, width: r.width, height: 10), align: .center) }
    }
    key(NSRect(x: -56, y: 0, width: 44, height: 30), "esc")
    let tid = NSBezierPath(roundedRect: NSRect(x: 1016, y: 0, width: 32, height: 30), xRadius: 4, yRadius: 4)
    Theme.rgb(0x0B0B0C).setFill(); tid.fill()
    NSColor(white: 1, alpha: 0.12).setStroke(); tid.lineWidth = 0.8; tid.stroke()
    // the Touch Bar strip with a soft glow onto the deck
    let strip = NSRect(x: -4, y: -2, width: 1012, height: 34)
    c.saveGState()
    c.setShadow(offset: .zero, blur: 18, color: Theme.accent.withAlphaComponent(0.22 * fade).cgColor)
    NSColor.black.setFill(); NSBezierPath(roundedRect: strip, xRadius: 6, yRadius: 6).fill()
    c.restoreGState()
    if let bar {
        NSGraphicsContext.current?.imageInterpolation = .high
        bar.draw(in: NSRect(x: 0, y: 0, width: 1004, height: 30), from: .zero, operation: .sourceOver, fraction: fade, respectFlipped: true, hints: nil)
    }
    // number row + first letter row
    let rows: [[String]] = [["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "delete"],
                            ["tab", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", "\\"]]
    for (ri, row) in rows.enumerated() {
        var x: CGFloat = -56
        let y = 42 + CGFloat(ri) * 72
        for k in row {
            let w: CGFloat = (k == "delete" || k == "tab") ? 98 : 64
            key(NSRect(x: x, y: y, width: w, height: 64), k)
            x += w + 8
        }
    }
}

func drawSky(_ s: Scene, prev: Scene?, local: Double) {
    let k = prev == nil ? 1 : ease(local / 0.6)
    let top = prev.map { mix($0.sky.0, s.sky.0, k) } ?? s.sky.0
    let bottom = prev.map { mix($0.sky.1, s.sky.1, k) } ?? s.sky.1
    NSGradient(colors: [top, bottom])?.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)
    // vignette
    let v = NSGradient(colors: [NSColor(white: 0, alpha: 0), NSColor(white: 0, alpha: 0.45)])
    v?.draw(fromCenter: NSPoint(x: W / 2, y: H * 0.45), radius: 0, toCenter: NSPoint(x: W / 2, y: H * 0.45), radius: max(W, H) * 0.75, options: [])
}

func drawSunMoon(_ c: CGContext, at p: NSPoint, hour: Int, size: CGFloat) {
    let day = (7..<19).contains(hour)
    let px = size / 8
    c.setFillColor((day ? Theme.amber : Theme.cream).cgColor)
    let sun: [String] = ["..X..X..", "...XX...", ".XXXXXX.", "XXXXXXXX", "XXXXXXXX", ".XXXXXX.", "...XX...", "..X..X.."]
    let moon: [String] = ["..XXXX..", ".XXX....", "XXX.....", "XXX.....", "XXX.....", "XXX.....", ".XXX....", "..XXXX.."]
    for (r, line) in (day ? sun : moon).enumerated() {
        for (col, ch) in line.enumerated() where ch == "X" {
            c.fill(CGRect(x: p.x + CGFloat(col) * px, y: p.y + CGFloat(r) * px, width: px, height: px))
        }
    }
}

func drawCaptions(_ c: CGContext, _ s: Scene, local: Double, prevClock: String?) {
    let clockSize: CGFloat = vertical ? 84 : 76
    let topY: CGFloat = vertical ? H * 0.16 : H * 0.13
    if let ci = s.clocks.lastIndex(where: { $0.0 <= local }) {
        let (since, clock) = s.clocks[ci]
        let before = ci > 0 ? s.clocks[ci - 1].1 : prevClock
        let k = ease((local - since) / 0.4)
        let font = pixel(clockSize, bold: true)
        let tw = textWidth(clock, font: font)
        let hour: Int = {
            let parts = clock.split(separator: ":"); var h = Int(parts[0]) ?? 9
            if clock.hasSuffix("PM"), h != 12 { h += 12 }; return h
        }()
        let icon = clockSize * 0.72
        let x0 = (W - tw - icon - 24) / 2
        if let prev = before, prev != clock, k < 1 {
            drawText(prev, font: font, color: cream.withAlphaComponent(CGFloat(1 - k)),
                     in: NSRect(x: x0 + icon + 24, y: topY - CGFloat(k) * 40, width: tw + 40, height: clockSize * 1.3))
        }
        let iconK = before == nil || ci > 0 ? 1 : CGFloat(k)
        drawSunMoon(c, at: NSPoint(x: x0, y: topY + (clockSize * 1.3 - icon) / 2 + (1 - iconK) * 40), hour: hour, size: icon)
        drawText(clock, font: font, color: cream.withAlphaComponent(CGFloat(k)),
                 in: NSRect(x: x0 + icon + 24, y: topY + (1 - CGFloat(k)) * 40, width: tw + 40, height: clockSize * 1.3))
    }
    // caption (the latest one whose time has passed), fading in
    if let (ct, text) = s.captions.last(where: { $0.0 <= local }), !text.isEmpty {
        let a = CGFloat(ease((local - ct - 0.1) / 0.35))
        let f = rounded(vertical ? 46 : 42)
        let y = (s.clock == nil ? (vertical ? H * 0.2 : H * 0.16) : topY + clockSize * 1.45) + (1 - a) * 14
        drawText(text, font: f, color: cream.withAlphaComponent(a * 0.92), in: NSRect(x: 40, y: y, width: W - 80, height: 60), align: .center)
    }
}

func drawIsland(_ c: CGContext, _ s: Scene, local: Double) {
    // a MacBook screen top: wallpaper + menu bar + notch island
    let scr = NSRect(x: W * 0.06, y: vertical ? H * 0.36 : H * 0.34, width: W * 0.88, height: vertical ? H * 0.42 : H * 0.5)
    let screen = NSBezierPath(roundedRect: scr, xRadius: 26, yRadius: 26)
    c.saveGState(); screen.addClip()
    NSGradient(colors: [Theme.rgb(0x3B2A5C), Theme.rgb(0x1E3A5F), Theme.rgb(0x0F2027)])?.draw(in: scr, angle: -70)
    let mb: CGFloat = vertical ? 46 : 40
    NSColor(white: 0, alpha: 0.35).setFill(); NSRect(x: scr.minX, y: scr.minY, width: scr.width, height: mb).fill()
    drawText("  Finder   File   Edit   View", font: .systemFont(ofSize: mb * 0.42, weight: .semibold), color: .white,
             in: NSRect(x: scr.minX + 16, y: scr.minY + mb * 0.24, width: scr.width * 0.4, height: mb))
    drawText("Mon 9:41", font: .systemFont(ofSize: mb * 0.42, weight: .medium), color: .white,
             in: NSRect(x: scr.maxX - 200, y: scr.minY + mb * 0.24, width: 180, height: mb), align: .right)
    // island (collapsed → drops down with the done message)
    Clock.demoTime = local
    let state: IslandController.State = local < 1.1 ? .collapsed : .peek
    let (img, sz) = island.snapshot(state, peek: .claude)
    let k: CGFloat = vertical ? 1.7 : 1.9
    let drop = state == .peek ? CGFloat(ease((local - 1.1) / 0.35)) : 1
    let w = sz.width * k, h = sz.height * k * (state == .peek ? (0.55 + 0.45 * drop) : 1)
    img.draw(in: NSRect(x: scr.midX - w / 2, y: scr.minY, width: w, height: h), from: .zero, operation: .sourceOver,
             fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    c.restoreGState()
    NSColor(white: 1, alpha: 0.10).setStroke(); screen.lineWidth = 2; screen.stroke()
}

func drawEnd(_ c: CGContext, local: Double) {
    let a = CGFloat(ease(local / 0.5))
    let clawd = Clawd()
    clawd.mood = local < 1.6 ? .happy : .idle
    clawd.hardHat = true
    let p: CGFloat = vertical ? 13 : 12
    let cw = 16 * p
    let y0: CGFloat = vertical ? H * 0.24 : H * 0.2
    c.saveGState(); c.setAlpha(a)
    clawd.draw(ctx: c, origin: CGPoint(x: (W - cw) / 2, y: y0), p: p, t: local + 1)
    c.restoreGState()
    let ty = y0 + 10 * p + (vertical ? 70 : 50)
    drawText("ClaudeBar", font: pixel(vertical ? 104 : 96, bold: true), color: cream.withAlphaComponent(a),
             in: NSRect(x: 0, y: ty, width: W, height: 130), align: .center)
    let b = CGFloat(ease((local - 0.4) / 0.5))
    drawText("a little friend for your Touch Bar (or your notch)", font: rounded(vertical ? 40 : 38, .medium),
             color: Theme.orangeLight.withAlphaComponent(b), in: NSRect(x: 40, y: ty + 135, width: W - 80, height: 56), align: .center)
    let d = CGFloat(ease((local - 0.9) / 0.5))
    drawText("free  ·  100% local  ·  one-line install", font: rounded(vertical ? 32 : 30, .regular),
             color: cream.withAlphaComponent(d * 0.75), in: NSRect(x: 40, y: ty + 205, width: W - 80, height: 44), align: .center)
    drawText("github.com/DanielIbraev/claude-touch-bar", font: pixel(vertical ? 30 : 28), color: Theme.accent.withAlphaComponent(d),
             in: NSRect(x: 40, y: ty + 262, width: W - 80, height: 44), align: .center)
    drawText("Fan project · not affiliated with Anthropic", font: rounded(18, .regular), color: cream.withAlphaComponent(d * 0.35),
             in: NSRect(x: 0, y: H - 50, width: W, height: 30), align: .center)
}


// MARK: - Hook, before, editor, carousel

func typed(_ text: String, _ t: Double, cps: Double = 22) -> String { String(text.prefix(max(0, Int(t * cps)))) }

func drawHook(_ c: CGContext, local: Double) {
    let f = pixel(vertical ? 74 : 86, bold: true)
    let l1 = typed("Got a MacBook?", local - 0.15)
    let l2 = typed("Use Claude?", local - 1.15)
    let y1 = H * (vertical ? 0.38 : 0.34)
    drawText(l1, font: f, color: cream, in: NSRect(x: 0, y: y1, width: W, height: 110), align: .center)
    drawText(l2, font: f, color: Theme.accent, in: NSRect(x: 0, y: y1 + (vertical ? 120 : 130), width: W, height: 110), align: .center)
    if Int(local * 3) % 2 == 0, local < 2.2 {   // blinking pixel cursor
        let line = local < 1.15 ? l1 : l2
        let w = textWidth(line, font: f)
        Theme.cream.setFill()
        NSRect(x: (W + w) / 2 + 10, y: (local < 1.15 ? y1 : y1 + (vertical ? 120 : 130)) + 18, width: 14, height: 70).fill()
    }
}

/// The plain Touch Bar most people have (drawn, not an Apple asset).
func stockBar() -> NSImage {
    NSImage(size: NSSize(width: 1004, height: 30), flipped: true) { _ in
        let btn = { (r: NSRect) in NSColor(white: 0.24, alpha: 1).setFill(); NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill() }
        btn(NSRect(x: 0, y: 0, width: 72, height: 30))
        drawText("😀", font: .systemFont(ofSize: 15), color: .white, in: NSRect(x: 0, y: 5, width: 72, height: 22), align: .center)
        btn(NSRect(x: 640, y: 0, width: 92, height: 30))
        let sym = { (n: String, x: CGFloat) in
            if let i = Theme.symbol(n, size: 13, weight: .medium, color: .white) {
                i.draw(in: NSRect(x: x - i.size.width / 2, y: 15 - i.size.height / 2, width: i.size.width, height: i.size.height),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        }
        sym("keyboard", 686)
        btn(NSRect(x: 742, y: 0, width: 262, height: 30))
        for (i, n) in ["chevron.left", "sun.max.fill", "speaker.wave.1.fill", "speaker.slash.fill", "mic.fill"].enumerated() {
            sym(n, 760 + CGFloat(i) * 56)
        }
        return true
    }
}
let stock = stockBar()

func glitch(_ c: CGContext, amount: Double, seed: Int) {
    guard amount > 0 else { return }
    var rng = SystemRandomNumberGenerator()
    _ = seed
    for _ in 0..<Int(40 * amount) {
        let w = CGFloat.random(in: 20...220, using: &rng), h = CGFloat.random(in: 4...26, using: &rng)
        let x = CGFloat.random(in: 0...W, using: &rng), y = CGFloat.random(in: H * 0.4...H * 0.75, using: &rng)
        let col: NSColor = [Theme.accent, Theme.amber, .black, Theme.cream, Theme.blue].randomElement(using: &rng)!
        col.withAlphaComponent(CGFloat(0.5 + 0.5 * amount)).setFill()
        NSRect(x: x, y: y, width: w, height: h).fill()
    }
}

// The editor: the real CustomizerView, offscreen, on a scratch settings file.
let editorScratch = URL(fileURLWithPath: NSTemporaryDirectory() + "claudebar-video-settings.json")
try? FileManager.default.removeItem(at: editorScratch)
try! AppConfig.defaultJSON.write(to: editorScratch, atomically: true, encoding: .utf8)
AppConfig.overrideURL = editorScratch
let editorModel = CustomizerModel()
let editorHost = NSHostingView(rootView: CustomizerView(model: editorModel))
let editorWin = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: 1000, height: 760), styleMask: [.borderless], backing: .buffered, defer: false)
editorWin.contentView = editorHost
editorWin.orderFrontRegardless()
var editorDone = Set<Int>()
var editorBar: (String, PreviewBar)?

/// Cursor path + clicks (editor points, 1000×760).
let editorScript: [(t: Double, x: CGFloat, y: CGFloat, click: Int?)] = [
    (0.0, 720, 680, nil), (0.5, 720, 680, nil), (1.05, 380, 372, nil), (1.15, 380, 372, 1),    // Music Lover
    (1.65, 380, 372, nil), (2.2, 707, 556, nil), (2.3, 707, 556, 2),                         // + Plan limits
    (2.75, 707, 556, nil), (3.3, 381, 170, nil), (3.4, 381, 170, 3),                         // − equalizer
    (3.9, 381, 170, nil), (4.6, 560, 300, nil), (5.6, 560, 300, nil),
]

func editorFrame(_ local: Double) -> NSImage {
    for (i, step) in editorScript.enumerated() where step.click != nil && local >= step.t && !editorDone.contains(i) {
        editorDone.insert(i)
        switch step.click! {
        case 1: editorModel.applyPreset(Presets.all.first { $0.name == "Music Lover" }!.items)
        case 2: editorModel.add("claude-limits")
        default:
            if let i = editorModel.pageIndex, let v = editorModel.pages[i].items.first(where: { $0.type == "visualizer" }) { editorModel.remove(v.id) }
        }
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    editorHost.layoutSubtreeIfNeeded()
    let rep = editorHost.bitmapImageRepForCachingDisplay(in: editorHost.bounds)!
    editorHost.cacheDisplay(in: editorHost.bounds, to: rep)
    let img = NSImage(size: editorHost.bounds.size); img.addRepresentation(rep)
    return img
}

func cursorAt(_ local: Double) -> (CGPoint, Double?) {
    var a = editorScript[0]
    for s in editorScript where s.t <= local { a = s }
    guard let b = editorScript.first(where: { $0.t > local }) else { return (CGPoint(x: a.x, y: a.y), nil) }
    let k = ease((local - a.t) / max(0.01, b.t - a.t))
    let click = editorScript.last { $0.click != nil && $0.t <= local }.map { local - $0.t }
    return (CGPoint(x: mix(a.x, b.x, k), y: mix(a.y, b.y, k)), click)
}

func drawCursor(_ c: CGContext, at p: CGPoint, scale: CGFloat, click: Double?) {
    if let ct = click, ct < 0.45 {   // click ripple
        let r = CGFloat(ct / 0.45) * 26 * scale + 6
        Theme.accent.withAlphaComponent(CGFloat(1 - ct / 0.45)).setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)); ring.lineWidth = 3 * scale; ring.stroke()
    }
    let s = scale * 1.6
    let arrow = NSBezierPath()
    arrow.move(to: p)
    for q in [(0.0, 17.0), (4.2, 13.2), (7.0, 19.5), (9.6, 18.4), (6.9, 12.2), (12.0, 12.2)] {
        arrow.line(to: NSPoint(x: p.x + CGFloat(q.0) * s, y: p.y + CGFloat(q.1) * s))
    }
    arrow.close()
    NSColor.white.setFill(); arrow.fill()
    NSColor.black.setStroke(); arrow.lineWidth = 1.2 * s; arrow.stroke()
}

func drawEditor(_ c: CGContext, local: Double) {
    let img = editorFrame(local)
    // crop: header + bar card + starter looks + first gallery row
    // (NSImage coordinates start at the bottom, so the top 600 pt of the 760-pt window starts at y = 160)
    let crop = NSRect(x: 0, y: 160, width: 1000, height: 600)
    let k: CGFloat = vertical ? 1.0 : 1.04
    let pop = CGFloat(ease(local / 0.45))
    let sz = NSSize(width: crop.width * k * (0.94 + 0.06 * pop), height: crop.height * k * (0.94 + 0.06 * pop))
    let origin = NSPoint(x: (W - sz.width) / 2, y: vertical ? H * 0.27 : H * 0.25)
    let frame = NSRect(origin: origin, size: sz)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: NSColor(white: 0, alpha: 0.6 * pop).cgColor)
    let clip = NSBezierPath(roundedRect: frame, xRadius: 18, yRadius: 18)
    Theme.rgb(0x1A1816).setFill(); clip.fill()
    c.restoreGState()
    c.saveGState(); clip.addClip()
    img.draw(in: frame, from: crop, operation: .sourceOver, fraction: pop, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    c.restoreGState()
    // fake window buttons
    for (i, col) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        Theme.rgb(UInt32(col)).withAlphaComponent(pop).setFill()
        NSBezierPath(ovalIn: NSRect(x: frame.minX + 16 + CGFloat(i) * 20, y: frame.minY + 14, width: 12, height: 12)).fill()
    }
    let (cp, click) = cursorAt(local)
    let sx = sz.width / crop.width
    drawCursor(c, at: CGPoint(x: frame.minX + cp.x * sx, y: frame.minY + cp.y * sx), scale: vertical ? 1.0 : 1.15, click: click)

    // the actual Touch Bar underneath, updating as the editor changes
    if let i = editorModel.pages.firstIndex(where: { !$0.isIslandRow }) {
        let items = editorModel.pages[i].items.map(\.json)
        let key = "\(items)"
        if editorBar?.0 != key { editorBar = (key, PreviewBar(page: page(items), env: Env())) }
        let rep = editorBar!.1.render(at: local, scale: 4)
        let bar = NSImage(size: rep.size); bar.addRepresentation(rep)
        let bw = vertical ? W * 0.96 : W * 0.86
        let bh = bw * 30 / 1004
        let by = frame.maxY + (vertical ? 36 : 26)
        NSColor.black.setFill()
        NSBezierPath(roundedRect: NSRect(x: (W - bw) / 2 - 8, y: by - 6, width: bw + 16, height: bh + 12), xRadius: 10, yRadius: 10).fill()
        bar.draw(in: NSRect(x: (W - bw) / 2, y: by, width: bw, height: bh), from: .zero, operation: .sourceOver, fraction: 1,
                 respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        drawText("your Touch Bar, live ↑", font: rounded(vertical ? 24 : 20, .medium), color: cream.withAlphaComponent(0.55),
                 in: NSRect(x: 0, y: by + bh + 10, width: W, height: 30), align: .center)
    }
}

let carouselTypes = Registry.all.map(\.name).filter { $0 != "spacer" }
let carouselImages: [(String, NSImage?)] = carouselTypes.map { t in
    (Catalog.name(t), PreviewRenderer.image(EditableWidget(type: t, options: t == "brightness" || t == "volume" ? ["style": "slider", "width": "160"]
                                                                                : (t == "fkeys" ? ["width": "420"] : [:]))))
}

func drawCarousel(_ c: CGContext, local: Double) {
    let n = carouselImages.count
    let i = min(n - 1, Int(local / (1.75 / Double(n))))
    let (name, img) = carouselImages[i]
    let count = max(1, Int((Double(i + 1) / Double(n) * 48).rounded()))
    drawText("\(count)", font: pixel(vertical ? 150 : 170, bold: true), color: Theme.accent,
             in: NSRect(x: 0, y: H * (vertical ? 0.2 : 0.14), width: W, height: 200), align: .center)
    drawText("widgets", font: pixel(vertical ? 40 : 44), color: cream.withAlphaComponent(0.8),
             in: NSRect(x: 0, y: H * (vertical ? 0.2 : 0.14) + 190, width: W, height: 60), align: .center)
    if let img {
        let k: CGFloat = min(vertical ? 4.2 : 5.2, (W * 0.8) / img.size.width)
        let r = NSRect(x: (W - img.size.width * k) / 2, y: H * (vertical ? 0.55 : 0.58), width: img.size.width * k, height: 30 * k)
        NSColor.black.setFill(); NSBezierPath(roundedRect: r.insetBy(dx: -10, dy: -10), xRadius: 14, yRadius: 14).fill()
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        drawText(name, font: rounded(vertical ? 34 : 32, .semibold), color: cream.withAlphaComponent(0.75),
                 in: NSRect(x: 0, y: r.maxY + 24, width: W, height: 44), align: .center)
    }
}

func renderFrame(_ T: Double) {
    let ctx = NSGraphicsContext(bitmapImageRep: ctxRep)!
    NSGraphicsContext.saveGraphicsState()
    let c = ctx.cgContext
    c.translateBy(x: 0, y: H); c.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)

    let i = scenes.lastIndex { $0.start <= T } ?? 0
    let s = scenes[i]
    let prev = i > 0 ? scenes[i - 1] : nil
    let local = T - s.start
    s.setup(local)
    drawSky(s, prev: prev, local: local)
    let prevClock = prev?.clocks.last?.1

    switch s.special {
    case "island": drawIsland(c, s, local: local)
    case "end": drawEnd(c, local: local)
    case "hook": drawHook(c, local: local)
    case "editor": drawEditor(c, local: local)
    case "carousel": drawCarousel(c, local: local)
    default:
        let bar = s.special == "before" ? stock : s.render(local)
        var (x0, x1) = s.cam(local)
        if vertical, x1 - x0 > 520 {
            // portrait: stay close enough to read — follow Clawd during the intro, otherwise centre the shot
            var mid = (x0 + x1) / 2
            if s === scenes[0], local > 1.6 {
                let walk = min(1, max(0, (local - 1.6) / 3.0))
                let e = walk < 0.5 ? 2 * walk * walk : 1 - pow(-2 * walk + 2, 2) / 2
                mid = 28 + CGFloat(e) * (964 - 8 - 20) + 20
            } else if s === scenes[0] { mid = 150 }
            x0 = mid - 260; x1 = mid + 260
        }
        let stripW = vertical ? W * 0.94 : W * 0.92
        let k = stripW / (x1 - x0)
        let barY = vertical ? H * 0.58 : H * 0.56
        c.saveGState()
        c.translateBy(x: (W - stripW) / 2 - x0 * k, y: barY - 15 * k)
        c.scaleBy(x: k, y: k)
        var fade: CGFloat = 1
        if let fo = s.fadeOut { fade = CGFloat(max(0, 1 - (local - fo) / 1.1)) }
        drawDesk(c, bar: bar, sky: s.sky.1, fade: fade)
        c.restoreGState()
        if let tint = s.tint { tint.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill(using: .sourceAtop) }
        if s.special == "before", local > 1.55 { glitch(c, amount: (local - 1.55) / 0.45, seed: Int(local * 30)) }
    }
    if s.special != "end" && s.special != "hook" && s.special != "carousel" { drawCaptions(c, s, local: local, prevClock: prevClock) }
    // dip to black between the night and the notch, and in/out of the end card
    if s.special == "island", local < 0.35 { NSColor(white: 0, alpha: CGFloat(1 - local / 0.35)).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill() }
    if T > total - 0.5 { NSColor(white: 0, alpha: CGFloat((T - (total - 0.5)) / 0.5)).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill() }
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: - Output

if let tl = arg("--timeline") {
    // scene starts + intro events in video time, for music.py
    var j: [String: Any] = ["total": total, "scenes": scenes.map { ["start": $0.start, "end": $0.end, "kind": $0.special ?? "bar"] }]
    j["impacts"] = boot.impacts.map { s3.start + $0 / bootSpeed }
    j["glow"] = s3.start + boot.glowAt / bootSpeed
    j["land"] = s3.start + boot.landAt / bootSpeed
    j["clicks"] = editorScript.filter { $0.click != nil }.map { s9.start + $0.t }
    try! JSONSerialization.data(withJSONObject: j, options: .prettyPrinted).write(to: URL(fileURLWithPath: tl))
    exit(0)
}
if argv.contains("--scenes") {
    for s in scenes { print(String(format: "%.2f %.2f %@ %@", s.start, s.end, s.special ?? "bar", s.captions.first?.1 ?? "")) }
    exit(0)
}


if let t = onlyFrame {
    renderFrame(t)
    try! ctxRep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    exit(0)
}

let ff = Process()
ff.executableURL = URL(fileURLWithPath: "/usr/bin/env")
ff.arguments = ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(Int(W))x\(Int(H))", "-r", "\(Int(fps))",
                "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out]
let pipe = Pipe()
ff.standardInput = pipe
try! ff.run()
let n = Int(total * fps)
for f in 0..<n {
    autoreleasepool {
        renderFrame(Double(f) / fps)
        pipe.fileHandleForWriting.write(Data(bytes: ctxRep.bitmapData!, count: Int(W * H * 4)))
    }
    if f % 60 == 0 { FileHandle.standardError.write("frame \(f)/\(n)\n".data(using: .utf8)!) }
}
try? pipe.fileHandleForWriting.close()
ff.waitUntilExit()
print("wrote \(out) (\(n) frames, \(total)s)")
