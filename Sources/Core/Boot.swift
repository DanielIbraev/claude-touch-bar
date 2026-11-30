import AppKit
import QuartzCore

/// The 5-second startup animation: Clawd pops in, walks across the empty Touch Bar and
/// "builds" each of your widgets as he passes, cheers, and hands over to the real bar.
/// Runs once per launch (turn off with "bootAnimation": false).
final class BootWidget: Widget {
    struct Slot { let rect: NSRect; let image: NSImage }

    static let duration = 5.0
    static var greeting = "Hi! Setting up your bar…"
    private var slots: [Slot] = []
    private let clawd = Clawd()
    private var start = 0.0
    private var timer: Timer?
    var onFinish: (() -> Void)?

    /// Snapshot the page's widgets (live data) at the positions the Touch Bar will put them.
    static func make(page: PageConfig, width: CGFloat, env: Env) -> BootWidget {
        let w = BootWidget(config: WidgetConfig(type: "boot", options: ["width": width]), env: env)
        var placed: [(Widget?, CGFloat)] = []
        for item in page.items {
            if item.type == "spacer", item.number("width") == nil { placed.append((nil, 0)); continue }
            guard let v = Registry.make(item, env: env) else { continue }
            placed.append((v, v.fixedWidth))
        }
        let gap: CGFloat = 8
        let used = placed.reduce(0) { $0 + $1.1 } + gap * CGFloat(max(0, placed.count - 1))
        let flexCount = placed.filter { $0.0 == nil }.count
        let flex = flexCount > 0 ? max(0, (width - used) / CGFloat(flexCount)) : 0
        var x: CGFloat = 0
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 30))
        for (v, vw) in placed {
            guard let v else { x += flex + gap; continue }
            v.translatesAutoresizingMaskIntoConstraints = true
            v.frame = NSRect(x: 0, y: 0, width: vw, height: 30)
            holder.addSubview(v)
            v.update(); v.animate(frame: 1)
            // Clawd is the one doing the building — leave his seat empty until the real bar takes over
            if v is ClaudeWidget || v is ClawdWidget { v.subviews.forEach { $0.isHidden = true } }
            v.subviews.forEach { $0.needsDisplay = true }
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(vw * 2), pixelsHigh: 60, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = NSSize(width: vw, height: 30)
            v.cacheDisplay(in: v.bounds, to: rep)
            let img = NSImage(size: rep.size)
            img.addRepresentation(rep)
            w.slots.append(Slot(rect: NSRect(x: x, y: 0, width: vw, height: 30), image: img))
            v.removeFromSuperview()
            x += vw + gap
        }
        return w
    }

    func run() {
        start = Clock.t()
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.needsDisplay = true
            if Clock.t() - self.start >= Self.duration {
                self.timer?.invalidate()
                self.onFinish?()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    override func tapped(at p: NSPoint) { timer?.invalidate(); onFinish?() }   // tap to skip

    private func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }

    /// Elapsed time; previews drive it through the demo clock.
    var elapsed: Double { Clock.isDemo ? Clock.t() : Clock.t() - start }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let e = elapsed
        let p: CGFloat = 2.5
        let lastX = (slots.last?.rect.maxX ?? bounds.width) - 40
        // Clawd's path: pop in (0–0.6s), walk (0.6–3.6s), cheer (3.6–4.4s), poof (4.4–5s)
        let walk = min(1, max(0, (e - 0.6) / 3.0))
        let walkerX = 8 + CGFloat(ease(walk)) * (lastX - 8)
        let sensor = walkerX + 20

        // widgets appear as Clawd reaches them
        for s in slots {
            let reached = sensor >= s.rect.minX + min(20, s.rect.width / 2)
            let since = reached ? (e - reachTime(of: s, lastX: lastX)) : -1
            guard since >= 0 else { continue }
            let k = CGFloat(min(1, since / 0.35))
            let scale = 0.82 + 0.18 * (1 - pow(1 - k, 3))
            let w = s.rect.width * scale, h = 30 * scale
            let r = NSRect(x: s.rect.midX - w / 2, y: 15 - h / 2 - (1 - k) * 4, width: w, height: h)
            s.image.draw(in: r, from: .zero, operation: .sourceOver, fraction: k, respectFlipped: true, hints: nil)
            if since < 0.45 { sparkles(ctx, around: s.rect, age: since) }
        }

        // the walker
        let fadeOut = e > 4.4 ? CGFloat(max(0, 1 - (e - 4.4) / 0.4)) : 1
        guard fadeOut > 0 else { return }
        if e < 0.6 { clawd.mood = .idle } else if e < 3.6 { clawd.mood = .working } else { clawd.mood = .happy }
        let pop = CGFloat(min(1, e / 0.35))
        ctx.saveGState()
        ctx.setAlpha(fadeOut)
        let origin = CGPoint(x: walkerX, y: 2.5 + (1 - pop) * 10)
        if pop < 1 {   // materialise: grow from a spark
            ctx.translateBy(x: origin.x + 20, y: origin.y + 12.5)
            ctx.scaleBy(x: pop, y: pop)
            ctx.translateBy(x: -(origin.x + 20), y: -(origin.y + 12.5))
        }
        clawd.draw(ctx: ctx, origin: origin, p: p, t: Clock.t())
        ctx.restoreGState()
        if e < 0.95 {
            let a = CGFloat(min(1, max(0, (e - 0.2) / 0.25)) * min(1, max(0, (0.95 - e) / 0.2)))
            drawText(Self.greeting, font: Theme.font(11, .semibold), color: Theme.cream.withAlphaComponent(a),
                     in: NSRect(x: walkerX + 54, y: 8, width: 220, height: 15))
        }
        if e > 4.4 { sparkles(ctx, around: NSRect(x: walkerX, y: 0, width: 40, height: 30), age: e - 4.4) }
    }

    private func reachTime(of s: Slot, lastX: CGFloat) -> Double {
        // invert the walk to find when the sensor crossed this slot
        let target = s.rect.minX + min(20, s.rect.width / 2) - 20
        let frac = Double(max(0, min(1, (target - 8) / max(1, lastX - 8))))
        var lo = 0.0, hi = 1.0
        for _ in 0..<20 { let mid = (lo + hi) / 2; if ease(mid) < frac { lo = mid } else { hi = mid } }
        return 0.6 + lo * 3.0
    }

    private func sparkles(_ ctx: CGContext, around r: NSRect, age: Double) {
        let a = CGFloat(max(0, 1 - age / 0.45))
        let spots: [(CGFloat, CGFloat)] = [(0.15, 0.15), (0.85, 0.2), (0.5, 0.05), (0.9, 0.85), (0.1, 0.8)]
        for (i, (fx, fy)) in spots.enumerated() {
            let c = i % 2 == 0 ? Theme.amber : Theme.accent
            ctx.setFillColor(c.withAlphaComponent(a).cgColor)
            let x = r.minX + r.width * fx, y = r.minY + r.height * fy - CGFloat(age) * 10
            ctx.fill(CGRect(x: x - 0.75, y: y - 2.25, width: 1.5, height: 4.5))
            ctx.fill(CGRect(x: x - 2.25, y: y - 0.75, width: 4.5, height: 1.5))
        }
    }
}
