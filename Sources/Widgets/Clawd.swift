import AppKit

/// Clawd — the 8-bit Claude Code mascot (the orange critter from the `claude` welcome screen),
/// redrawn pixel by pixel from its terminal block-character sprite:
///
///      ▐▛███▜▌
///     ▝▜█████▛▘
///       ▘▘ ▝▝
///
/// Grid: 16 × 10 square pixels. Body cols 2–13 / rows 0–7, eyes at cols 4 & 11 (rows 2–3),
/// arms cols 0–1 & 14–15 (rows 4–5), legs at cols 3, 5, 10, 12 (rows 8–9).
final class Clawd {
    enum Mood: Equatable { case idle, working, happy, attention, sleepy, love, worried, dance }

    var mood: Mood = .idle { didSet { if mood != oldValue { moodStart = Clock.t() } } }
    var bodyColor = Theme.orange
    /// Construction gear for the startup intro.
    var hardHat = false
    var hammer = 0            // 0 none · 1 raised · 2 striking
    var lookOverride: Int?
    private(set) var moodStart = Clock.t()

    private var nextBlink = 0.0, blinkStart = -10.0
    private var lookX = 0, nextLook = 0.0
    private var wiggleUntil = 0.0, nextWiggle = 3.0
    private let eye = Theme.rgb(0x141414)

    static let cols = 16, rows = 10

    // MARK: Draw

    /// Draws Clawd with pixel size `p`, top-left at `origin` (flipped coordinates).
    func draw(ctx: CGContext, origin: CGPoint, p: CGFloat, t: Double = Clock.t()) {
        let mt = t - moodStart
        tickIdle(t)
        ctx.setShouldAntialias(false)
        defer { ctx.setShouldAntialias(true) }

        var dx = 0, dy = 0
        var armL = 0, armR = 0          // 0 = down (rows 4-5), 1 = up (rows 2-3)
        var legs = [2, 2, 2, 2]          // leg heights in pixels
        var body = bodyColor
        var topRow = 0

        switch mood {
        case .idle:
            if t < wiggleUntil { armR = 1 }
        case .working:
            let step = Int(t * 6) % 2
            legs = step == 0 ? [2, 1, 2, 1] : [1, 2, 1, 2]
            dy = step == 0 ? 0 : -0  // keep feet planted; the legs do the walking
        case .happy:
            if mt < 2.2 { dy = -Int((abs(sin(mt * .pi * 1.6)) * 2.4).rounded()) }
            armL = 1; armR = 1
            if dy < 0 { legs = [1, 1, 1, 1] }
        case .attention:
            let w = Int(t * 5) % 2
            armL = w; armR = 1 - w
            if Int(t * 3) % 2 == 0 { body = Theme.orangeLight }
        case .sleepy:
            if (t.truncatingRemainder(dividingBy: 2.6)) < 1.3 { topRow = 1 }   // slow breathing
        case .love:
            if mt < 1.5 { dy = -Int((abs(sin(mt * .pi * 2)) * 1.4).rounded()) }
        case .worried:
            dx = Int(t * 10) % 2 == 0 ? 0 : 1
            if Int(t * 10) % 4 == 0 { dx = 0 }
        case .dance:
            let b = Int(t * 4) % 2
            armL = b; armR = 1 - b
            dx = b == 0 ? -1 : 1
            dy = Int(t * 8) % 2 == 0 ? -1 : 0
        }

        if hammer == 1 { armR = 1 }
        let o = CGPoint(x: origin.x + CGFloat(dx) * p, y: origin.y + CGFloat(dy) * p)
        func px(_ c: Int, _ r: Int, _ w: Int = 1, _ h: Int = 1, _ color: NSColor) {
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: o.x + CGFloat(c) * p, y: o.y + CGFloat(r) * p, width: CGFloat(w) * p, height: CGFloat(h) * p))
        }

        // Body + arms + legs
        px(2, topRow, 12, 8 - topRow, body)
        px(0, armL == 1 ? 2 : 4, 2, 2, body)
        px(14, armR == 1 ? 2 : 4, 2, 2, body)
        for (i, c) in [3, 5, 10, 12].enumerated() where legs[i] > 0 { px(c, 8, 1, legs[i], body) }

        // Construction gear
        if hardHat { Clawd.drawHat(ctx, origin: o, p: p) }
        if hammer == 1 {          // raised: arm up, hammer over the head
            px(16, -1, 1, 4, Theme.rgb(0x8B5A2B)); px(15, -3, 3, 2, Theme.rgb(0x9AA0A6)); px(15, -3, 3, 1, Theme.rgb(0xC9CED3))
        } else if hammer == 2 {   // striking: swung down in front
            px(16, 5, 3, 1, Theme.rgb(0x8B5A2B)); px(19, 3, 2, 4, Theme.rgb(0x9AA0A6)); px(19, 3, 1, 4, Theme.rgb(0xC9CED3))
        }

        // Eyes
        let look = lookOverride ?? lookX
        let el = 4 + look, er = 11 + look
        let blinking = t - blinkStart < 0.13
        switch mood {
        case .happy, .dance:
            for e in [el, er] { px(e - 1, 3, 1, 1, eye); px(e, 2, 1, 1, eye); px(e + 1, 3, 1, 1, eye) }
        case .sleepy:
            px(3, 3, 2, 1, eye); px(11, 3, 2, 1, eye)
        case .love:
            for e in [4, 11] {
                px(e - 1, 1, 1, 1, Theme.heart); px(e + 1, 1, 1, 1, Theme.heart)
                px(e - 1, 2, 3, 1, Theme.heart); px(e, 3, 1, 1, Theme.heart)
            }
        case .attention:
            px(4, 2, 1, 2, eye); px(11, 2, 1, 2, eye)
            px(5, 2, 1, 2, eye); px(10, 2, 1, 2, eye)
        case .working:
            let r = blinking ? 3 : 2
            px(5, r, 1, blinking ? 1 : 2, eye); px(12, r, 1, blinking ? 1 : 2, eye)
        default:
            if blinking { px(el, 3, 1, 1, eye); px(er, 3, 1, 1, eye) } else { px(el, 2, 1, 2, eye); px(er, 2, 1, 2, eye) }
        }

        // Extras drawn relative to the undisplaced origin so they don't jitter
        let base = origin
        func epx(_ c: CGFloat, _ r: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: NSColor, scale: CGFloat = 1) {
            ctx.setFillColor(color.cgColor)
            let q = p * scale
            ctx.fill(CGRect(x: base.x + c * q, y: base.y + r * q, width: w * q, height: h * q))
        }
        switch mood {
        case .happy:
            for i in 0..<3 {
                let ph = (mt * 1.6 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1)
                guard ph < 0.6 else { continue }
                let spots: [(CGFloat, CGFloat)] = [(17, 1.5), (14.8, -0.6), (-0.6, 1.2)]
                let (c, r) = spots[i]
                let col = i == 1 ? Theme.cream : Theme.amber
                epx(c, r - 1, 1, 3, col); epx(c - 1, r, 3, 1, col)
            }
        case .attention:
            epx(17, 0, 1, 3, Theme.red); epx(17, 4, 1, 1, Theme.red)
        case .sleepy:
            let ph = CGFloat((t * 0.5).truncatingRemainder(dividingBy: 1))
            let q: CGFloat = 0.6
            let zc = 16.5 / q + ph * 2, zr = (3 - ph * 4) / q
            let a = sin(ph * .pi)
            let col = Theme.cream.withAlphaComponent(a)
            epx(zc, zr, 4, 1, col, scale: q); epx(zc + 2, zr + 1, 1, 1, col, scale: q)
            epx(zc + 1, zr + 2, 1, 1, col, scale: q); epx(zc, zr + 3, 4, 1, col, scale: q)
        case .love:
            let ph = CGFloat((mt * 0.8).truncatingRemainder(dividingBy: 1))
            let q: CGFloat = 0.6
            let c = 16.5 / q, r = (4 - ph * 5) / q
            let col = Theme.heart.withAlphaComponent(1 - ph)
            epx(c, r, 1, 1, col, scale: q); epx(c + 2, r, 1, 1, col, scale: q)
            epx(c, r + 1, 3, 1, col, scale: q); epx(c + 1, r + 2, 1, 1, col, scale: q)
        case .worried:
            let ph = CGFloat((t * 0.9).truncatingRemainder(dividingBy: 1))
            epx(1, -0.5 + ph * 2, 1, 1, Theme.blue)
            epx(1, 0.5 + ph * 2, 1, 1, Theme.blue.withAlphaComponent(0.6))
        case .working:
            // The Claude Code spinner: · ✢ ✳ ✶ ✻ ✽ (ping-pong)
            let glyphs = ["·", "✢", "✳", "✶", "✻", "✽", "✻", "✶", "✳", "✢"]
            let g = glyphs[Int(t * 8) % glyphs.count]
            ctx.setShouldAntialias(true)
            drawText(g, font: Theme.font(p * 4, .bold), color: Theme.accent,
                     in: NSRect(x: base.x + 16.2 * p, y: base.y - p * 1.2, width: p * 5, height: p * 6))
            ctx.setShouldAntialias(false)
        default: break
        }
    }

    private func tickIdle(_ t: Double) {
        if t > nextBlink {
            blinkStart = t
            nextBlink = t + Double.random(in: 2.4...5.5)
            if Double.random(in: 0...1) < 0.15 { nextBlink = t + 0.3 }
        }
        if t > nextLook {
            nextLook = t + Double.random(in: 1.4...4)
            lookX = mood == .idle || mood == .worried ? [0, 0, -1, 1].randomElement()! : 0
        }
        if mood == .idle, t > nextWiggle {
            wiggleUntil = t + 0.35
            nextWiggle = t + Double.random(in: 5...10)
        }
    }

    /// Yellow pixel hard hat sitting on Clawd's head (rows −2…0).
    static func drawHat(_ ctx: CGContext, origin o: CGPoint, p: CGFloat, alpha: CGFloat = 1) {
        func px(_ c: Int, _ r: Int, _ w: Int, _ h: Int, _ color: NSColor) {
            ctx.setFillColor(color.withAlphaComponent(alpha).cgColor)
            ctx.fill(CGRect(x: o.x + CGFloat(c) * p, y: o.y + CGFloat(r) * p, width: CGFloat(w) * p, height: CGFloat(h) * p))
        }
        px(5, -2, 6, 1, Theme.rgb(0xF5C451))
        px(3, -1, 10, 1, Theme.rgb(0xF5C451))
        px(1, 0, 14, 1, Theme.rgb(0xE0A82E))
        px(7, -2, 2, 2, Theme.rgb(0xFFE08A))     // ridge highlight
    }

    // MARK: Static icon (menu bar / control strip)

    static func icon(height: CGFloat, mood: Mood = .idle) -> NSImage {
        let p = max(1, (height / CGFloat(rows) * 2).rounded(.down) / 2)
        let w = CGFloat(cols) * p, h = CGFloat(rows) * p
        let size = NSSize(width: max(w, height), height: height)
        let c = Clawd()
        c.mood = mood
        c.nextBlink = .greatestFiniteMagnitude
        c.nextLook = .greatestFiniteMagnitude
        c.nextWiggle = .greatestFiniteMagnitude
        return NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            c.draw(ctx: ctx, origin: CGPoint(x: (size.width - w) / 2, y: ((height - h) / 2).rounded(.down)), p: p, t: 0)
            return true
        }
    }
}

/// Hosts a Clawd inside a widget and animates it at the app's frame rate.
final class ClawdView: NSView {
    let clawd = Clawd()
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Pixel size snapped to whole device pixels (Touch Bar is 2×).
    var pixel: CGFloat { max(1, ((bounds.height - 4) / CGFloat(Clawd.rows) * 2).rounded(.down) / 2) }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let p = pixel
        let h = CGFloat(Clawd.rows) * p
        // leave room on the right for effects (spinner, !, zzz)
        let originX = ((bounds.width - CGFloat(Clawd.cols + 3) * p) / 2 * 2).rounded() / 2
        let originY = ((bounds.height - h) / 2 * 2).rounded() / 2
        clawd.draw(ctx: ctx, origin: CGPoint(x: originX, y: originY), p: p)
    }
}
