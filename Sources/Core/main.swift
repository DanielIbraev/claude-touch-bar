import AppKit

// Command-line helpers (used to build the README assets):
//   ClaudeBar --list-widgets                         markdown table of every widget
//   ClaudeBar --render-preview <dir> [--config f]    one PNG per page, demo data
//   ClaudeBar --render-frames <dir> --page main --seconds 9 --fps 15 [--config f]
let args = CommandLine.arguments
func value(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

if args.contains("--selftest") {
    exit(SelfTest.run())
}

if args.contains("--list-widgets") {
    print("| Widget | What it does |\n|---|---|")
    for w in Registry.all { print("| `\(w.name)` | \(w.summary) |") }
    exit(0)
}

// App icon: Clawd on a dark squircle.
if let out = value("--render-icon") {
    _ = NSApplication.shared
    let size: CGFloat = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: g.cgContext, flipped: true)
    let ctx = g.cgContext
    ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)
    let r = NSRect(x: 100, y: 100, width: 824, height: 824)
    NSGradient(colors: [Theme.rgb(0x2A2522), Theme.rgb(0x141210)])?.draw(in: NSBezierPath(roundedRect: r, xRadius: 185, yRadius: 185), angle: 90)
    let c = Clawd()
    let p: CGFloat = 40
    c.draw(ctx: ctx, origin: CGPoint(x: (size - 16 * p) / 2, y: (size - 10 * p) / 2 + 20), p: p, t: 0)
    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
    exit(0)
}

// GitHub social preview (1280×640): ClaudeBar --render-social out.png --bar docs/img/main.png
if let out = value("--render-social") {
    _ = NSApplication.shared
    let W = 1280, H = 640
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    let ctx = g.cgContext
    ctx.translateBy(x: 0, y: CGFloat(H)); ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    NSGradient(colors: [Theme.rgb(0x1E1A17), Theme.rgb(0x0C0B0A)])?.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: 90)
    // Clawd
    let c = Clawd(); c.mood = .idle
    c.draw(ctx: ctx, origin: CGPoint(x: 100, y: 110), p: 16, t: 0)
    drawText("ClaudeBar", font: .systemFont(ofSize: 92, weight: .heavy), color: Theme.cream, in: NSRect(x: 400, y: 96, width: 860, height: 110))
    drawText("Claude Code on your MacBook Pro Touch Bar", font: .systemFont(ofSize: 36, weight: .semibold), color: Theme.orangeLight,
             in: NSRect(x: 404, y: 212, width: 860, height: 46))
    drawText("Live prompt status · done alerts · usage & plan limits · 49 widgets", font: .systemFont(ofSize: 25, weight: .medium),
             color: Theme.dim, in: NSRect(x: 404, y: 268, width: 860, height: 34))
    // the bar itself, framed like the hardware
    if let barPath = value("--bar"), let bar = NSImage(contentsOfFile: barPath) {
        let r = NSRect(x: 40, y: 430, width: 1200, height: 1200 * 30 / 1004)
        NSColor.black.setFill()
        NSBezierPath(roundedRect: r.insetBy(dx: -14, dy: -14), xRadius: 18, yRadius: 18).fill()
        bar.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
    drawText("Free & open source  ·  github.com/DanielIbraev/claude-touch-bar", font: .systemFont(ofSize: 22, weight: .medium),
             color: Theme.faint.withAlphaComponent(0.6), in: NSRect(x: 0, y: 560, width: W, height: 30), align: .center)
    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
    exit(0)
}

if value("--render-preview") != nil || value("--render-frames") != nil {
    _ = NSApplication.shared
    Clock.demoTime = 0
    let cfgData = value("--config").flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) } ?? Data(AppConfig.defaultJSON.utf8)
    let cfg = try! AppConfig.parse(cfgData)
    if let a = cfg.accent { Theme.accent = a }
    if let dir = value("--render-preview") {
        for page in cfg.pages {
            let bar = PreviewBar(page: page, env: Env())
            var rep = bar.render(at: 0)
            // advance a little so animations settle into a nice pose
            for i in 1...Int(Double(value("--at") ?? "1.2")! * 30) { rep = bar.render(at: Double(i) / 30) }
            PreviewBar.write(rep, to: "\(dir)/\(page.name).png")
            print("wrote \(dir)/\(page.name).png")
        }
    } else if let dir = value("--render-frames") {
        let name = value("--page") ?? cfg.pages[0].name
        guard let page = cfg.pages.first(where: { $0.name == name }) else { print("no page \(name)"); exit(1) }
        let seconds = Double(value("--seconds") ?? "9")!, fps = Double(value("--fps") ?? "15")!
        let bar = PreviewBar(page: page, env: Env())
        let n = Int(seconds * fps)
        for i in 0..<n {
            let rep = bar.render(at: Double(i) / fps)
            PreviewBar.write(rep, to: String(format: "%@/frame_%04d.png", dir, i))
        }
        print("wrote \(n) frames")
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
