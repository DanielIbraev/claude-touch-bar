// "A Day with Clawd" — ClaudeBar's promo video, rendered frame by frame from the real widgets.
//
//   video/make-video.sh          builds this, renders 16:9 + 4:5, adds the soundtrack
//
// It films the actual ClaudeBar widgets (demo data) through a virtual camera over a drawn
// MacBook keyboard, with a time-of-day sky and pixel-font captions. Raw frames are piped to ffmpeg.

import AppKit
import CoreText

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

// 1 · 8:59 → 9:00 — dark bar, then Clawd builds it
Demo.now = date(9, 0)
Demo.summary = { _ in summary(.idle, "Good morning!", "Ready when you are") }
BootWidget.greeting = "gm ☀︎"
let bootEnv = Env(); bootEnv.system.demo(0); bootEnv.media.demo()
Clock.demoTime = 2
let boot = BootWidget.make(page: page(mainItems), width: 1004, env: bootEnv)
boot.translatesAutoresizingMaskIntoConstraints = true
boot.frame = NSRect(x: 0, y: 0, width: 1004, height: 30)
let s1 = Scene(0, 6.0, clock: [(0, "8:59 AM"), (1.0, "9:00 AM")], captions: [(0, ""), (1.0, "Clawd sets up your Touch Bar")], sky: (0x231C33, 0x4A2D3B),
               cams: [Cam(t: 0, x0: -60, x1: 360), Cam(t: 1.6, x0: -60, x1: 360), Cam(t: 3.4, x0: full.0, x1: full.1)])
s1.render = { t in
    guard t >= 1.0 else { return nil }
    Clock.demoTime = t - 1.0
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 5020, pixelsHigh: 150, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 1004, height: 30)
    boot.cacheDisplay(in: boot.bounds, to: rep)
    let img = NSImage(size: rep.size); img.addRepresentation(rep); return img
}
s1.setup = { t in Demo.now = date(9, 0); Demo.summary = { _ in summary(.idle, "Good morning!", "Ready when you are") } }
scenes.append(s1)

// 2+3 · 10:30 working → 10:32 done (one continuous bar, so the green sweep plays)
let workBar = PreviewBar(page: page(mainItems), env: Env())
let s2 = Scene(6.0, 11.4, clock: [(0, "10:30 AM"), (3.0, "10:32 AM")], captions: [(0, "Claude is working on your code…"), (3.0, "Done. Clawd celebrates.")],
               sky: (0x1B2742, 0x2C4868), cams: [Cam(t: 0, x0: full.0, x1: full.1), Cam(t: 0.9, x0: -40, x1: 470)])
s2.setup = { t in
    Demo.now = date(10, t < 3 ? 30 : 32)
    Demo.summary = { bt in bt < 3
        ? summary(.working, "Refactor auth flow", "working · \(Fmt.clock(83 + bt))")
        : summary(.done, "Done · Refactor auth flow", "finished in 1m 27s", celebrate: bt - 3 < 2.2) }
}
s2.render = { t in barImage(workBar, t) }
scenes.append(s2)

// 4 · 12:00 lunch — music from any app
let musicBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "now-playing", "width": 300],
                                      ["type": "visualizer", "width": 96], ["type": "media-controls", "width": 110],
                                      ["type": "output-device", "width": 170], "spacer",
                                      ["type": "brightness", "style": "compact"], ["type": "volume", "style": "compact"]]), env: Env())
let s4 = Scene(11.4, 15.0, clock: [(0, "12:00 PM")], captions: [(0, "Lunch break. Music from any app.")], sky: (0x1D3552, 0x3D6F94),
               cams: [Cam(t: 0, x0: -40, x1: 600), Cam(t: 3.6, x0: 40, x1: 760)])
s4.setup = { _ in Demo.now = date(12, 0); Demo.mood = "dance"; Demo.summary = { _ in summary(.idle, "", "") } }
s4.render = { t in barImage(musicBar, t) }
scenes.append(s4)

// 5 · 2:15 — needs you
let askBar = PreviewBar(page: page(mainItems), env: Env())
let s5 = Scene(15.0, 17.6, clock: [(0, "2:15 PM")], captions: [(0, "Claude needs your OK? You'll know.")], sky: (0x1C2E46, 0x34567A),
               cams: [Cam(t: 0, x0: -40, x1: 470)])
s5.setup = { _ in
    Demo.now = date(14, 15); Demo.mood = nil
    Demo.summary = { _ in summary(.attention, "Needs you · Deploy script", "Claude needs your permission to use Bash") }
}
s5.render = { t in barImage(askBar, t) }
scenes.append(s5)

// 6 · 4:40 — low battery → plugged in
let battBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "battery", "width": 130],
                                     ["type": "clock", "width": 82], "spacer", ["type": "brightness", "style": "compact"],
                                     ["type": "volume", "style": "compact"]]), env: Env())
let s6 = Scene(17.6, 21.6, clock: [(0, "4:40 PM")], captions: [(0, "Battery low…"), (2.0, "⚡ Charging. Phew.")], sky: (0x34262C, 0x8A4A2F),
               cams: [Cam(t: 0, x0: -50, x1: 330)])
s6.setup = { t in
    Demo.now = date(16, 40)
    Demo.battery = t < 2 ? (14, false, false) : (14, true, true)
    Demo.mood = t < 2 ? "worried" : (t < 3.2 ? "happy" : "idle")
    Demo.summary = { _ in summary(.idle, "", "") }
}
s6.render = { t in barImage(battBar, t) }
scenes.append(s6)

// 7 · 6:00 — focus session done
let focusBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "pomodoro", "width": 130],
                                      ["type": "clock", "width": 82], "spacer", ["type": "brightness", "style": "compact"],
                                      ["type": "volume", "style": "compact"]]), env: Env())
let s7 = Scene(21.6, 24.2, clock: [(0, "6:00 PM")], captions: [(0, "Focus session…"), (1.6, "…done.")], sky: (0x351E2C, 0x96453A),
               cams: [Cam(t: 0, x0: -50, x1: 330)])
s7.setup = { t in
    Demo.now = date(18, 0); Demo.battery = (64, true, true)
    Demo.pomodoro = t < 1.6 ? 0.72 + 0.28 * t / 1.6 : 1
    Demo.mood = t < 1.6 ? "working" : "happy"
}
s7.render = { t in barImage(focusBar, t) }
scenes.append(s7)

// 8 · 9:30 — Night Shift
let nightBar = PreviewBar(page: page(["page:main", "caffeinate", "dark-mode", "night-shift", "mic-mute", "screenshot", "lock",
                                      "spacer", ["type": "brightness", "width": 110], ["type": "volume", "width": 110]]), env: Env())
let s8 = Scene(24.2, 26.8, clock: [(0, "9:30 PM")], captions: [(0, "Night Shift on. Easy on the eyes.")], sky: (0x0E1328, 0x1E1C3A),
               cams: [Cam(t: 0, x0: -40, x1: 620)])
s8.setup = { _ in Demo.now = date(21, 30); Demo.nightShift = true; Demo.pomodoro = nil; Demo.mood = nil }
s8.tint = Theme.rgb(0xFF9A3C, 0.16)
s8.render = { t in barImage(nightBar, t) }
scenes.append(s8)

// 9 · 11:58 — goodnight
let sleepBar = PreviewBar(page: page(["page:tools", ["type": "claude-avatar", "width": 60], ["type": "clock", "width": 82], "spacer",
                                      ["type": "brightness", "style": "compact"], ["type": "volume", "style": "compact"]]), env: Env())
let s9 = Scene(26.8, 30.0, clock: [(0, "11:58 PM")], captions: [(0, "Goodnight, Clawd.")], sky: (0x07090F, 0x111320),
               cams: [Cam(t: 0, x0: -40, x1: 260), Cam(t: 3.2, x0: -10, x1: 170)])
s9.setup = { _ in Demo.now = date(23, 58); Demo.nightShift = false; Demo.mood = "sleepy"; Demo.battery = (71, false, false) }
s9.fadeOut = 2.0
s9.render = { t in barImage(sleepBar, t) }
scenes.append(s9)

// 10 · The notch
let islandEnv = Env(); islandEnv.media.demo()
let island = IslandController(env: islandEnv, config: [:], simulate: true)
island.setNotchForPreview(NSSize(width: 190, height: 32))
let s10 = Scene(30.0, 33.2, clock: [], captions: [(0, "No Touch Bar?"), (1.0, "He lives in your notch.")],
                sky: (0x101218, 0x1A1D26), cams: [])
s10.special = "island"
s10.setup = { t in
    Demo.mood = nil
    Demo.summary = { _ in t < 1.1 ? summary(.working, "Refactor auth flow", "working · 1:24")
                                  : summary(.done, "Done · Refactor auth flow", "finished in 1m 27s · tap to open", celebrate: true) }
}
scenes.append(s10)

// 11 · End card
let s11 = Scene(33.2, 37.5, clock: [], captions: [], sky: (0x1A1613, 0x2A1E18), cams: [])
s11.special = "end"
scenes.append(s11)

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
    default:
        let bar = s.render(local)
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
    }
    if s.special != "end" { drawCaptions(c, s, local: local, prevClock: prevClock) }
    // dip to black between the night and the notch, and in/out of the end card
    if s.special == "island", local < 0.35 { NSColor(white: 0, alpha: CGFloat(1 - local / 0.35)).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill() }
    if T > total - 0.5 { NSColor(white: 0, alpha: CGFloat((T - (total - 0.5)) / 0.5)).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill() }
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: - Output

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
