import AppKit

// MARK: - now-playing: spinning vinyl + marquee title

final class NowPlayingWidget: Widget {
    override class var defaultWidth: CGFloat { 178 }
    override var wantsAnimation: Bool { true }
    private var angle: CGFloat = 0
    private var lastT = Clock.t()
    private var swipeFlash: (String, Double)?

    override func animate(frame: Int) {
        let t = Clock.t()
        let dt = t - lastT
        lastT = t
        if env.media.track?.playing == true { angle += CGFloat(dt) * 1.9 }   // ~33⅓ rpm-ish, slowed for the eye
        // spin at half rate (plenty smooth for a 26-pt record); idle: once a second for the progress bar
        let animating = env.media.track?.playing == true || swipeFlash != nil
        if animating ? (Clock.isDemo || frame % 2 == 0) : frame % 24 == 0 { needsDisplay = true }
    }

    override func defaultTap(at p: NSPoint) {
        if env.media.needsPermission != nil {
            Actions.perform("url:x-apple.systempreferences:com.apple.preference.security?Privacy_Automation", env: env)
        } else if env.media.track == nil, !env.media.usingAdapter {
            MediaMonitor.openPreferredPlayer(config.string("player"))
        } else {
            env.media.playPause()   // with nothing loaded this resumes your last player
        }
    }
    override func defaultHold() { env.media.openPlayer() }
    override func swiped(_ dx: CGFloat) {
        if dx < 0 { env.media.next(); swipeFlash = ("forward.fill", Clock.t()) }
        else { env.media.previous(); swipeFlash = ("backward.fill", Clock.t()) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        panel()
        let t = Clock.t()
        let disc = NSRect(x: 4, y: 2, width: 26, height: 26)
        drawVinyl(ctx, disc, playing: env.media.track?.playing == true)

        if let player = env.media.needsPermission {
            twoLine("Allow access", "Settings › Privacy › Automation › \(player)", x: 36, topColor: Theme.amber)
            return
        }
        guard let track = env.media.track else {
            twoLine("Nothing playing", env.media.usingAdapter ? "any app · tap to resume" : "tap to open your player", x: 36)
            return
        }

        // tonearm
        let armOn = track.playing
        ctx.saveGState()
        ctx.translateBy(x: disc.maxX + 1, y: disc.minY + 1)
        ctx.rotate(by: armOn ? 0.55 : 0.15)
        Theme.faint.setStroke()
        let arm = NSBezierPath(); arm.move(to: .zero); arm.line(to: NSPoint(x: -3, y: 12)); arm.lineWidth = 1.2; arm.stroke()
        Theme.dim.setFill(); NSBezierPath(ovalIn: NSRect(x: -1.6, y: -1.6, width: 3.2, height: 3.2)).fill()
        ctx.restoreGState()

        // Title marquee
        let tx: CGFloat = 38
        let tw = bounds.width - tx - 7
        let titleFont = Theme.font(11, .semibold)
        let titleW = textWidth(track.title, font: titleFont)
        ctx.saveGState()
        NSBezierPath(rect: NSRect(x: tx, y: 0, width: tw, height: 18)).addClip()
        if titleW > tw {
            let gap: CGFloat = 30
            let loop = Double(titleW + gap)
            let shift = CGFloat(max(0, (t - env.media.trackChangedAt - 1.5) * 22).truncatingRemainder(dividingBy: loop))
            for k in 0..<2 {
                drawText(track.title, font: titleFont, color: Theme.text,
                         in: NSRect(x: tx - shift + CGFloat(k) * (titleW + gap), y: 2, width: titleW + 4, height: 15))
            }
        } else {
            drawText(track.title, font: titleFont, color: Theme.text, in: NSRect(x: tx, y: 2, width: tw, height: 15))
        }
        ctx.restoreGState()
        let sub = track.artist.isEmpty ? track.player : (config.bool("showApp") == true ? "\(track.artist) · \(track.player)" : track.artist)
        drawText(sub, font: Theme.font(8.5, .medium), color: Theme.dim, in: NSRect(x: tx, y: 15.5, width: tw, height: 11))

        // progress
        if track.duration > 0 {
            let r = NSRect(x: tx, y: 27, width: tw, height: 1.5)
            Bar.draw(r, value: track.livePosition / track.duration, color: Theme.accent)
        }

        // swipe feedback
        if let (sym, at) = swipeFlash {
            let a = 1 - (t - at) / 0.6
            if a <= 0 { swipeFlash = nil } else {
                Theme.panelHi.withAlphaComponent(CGFloat(a)).setFill()
                NSBezierPath(roundedRect: bounds, xRadius: 6.5, yRadius: 6.5).fill()
                icon(sym, size: 14, color: Theme.text.withAlphaComponent(CGFloat(a)), at: NSPoint(x: bounds.midX, y: 15))
            }
        }
    }

    private func drawVinyl(_ ctx: CGContext, _ r: NSRect, playing: Bool) {
        let c = NSPoint(x: r.midX, y: r.midY)
        // record
        Theme.rgb(0x111111).setFill()
        NSBezierPath(ovalIn: r).fill()
        // grooves
        for (i, inset) in [2.0, 4.0, 6.0].enumerated() {
            let g = NSBezierPath(ovalIn: r.insetBy(dx: inset, dy: inset))
            g.lineWidth = 0.5
            NSColor(white: 1, alpha: 0.10 + 0.03 * CGFloat(i)).setStroke()
            g.stroke()
        }
        // sheen that rotates with the record
        ctx.saveGState()
        NSBezierPath(ovalIn: r).addClip()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: angle)
        let sheen = NSBezierPath()
        sheen.move(to: .zero)
        sheen.appendArc(withCenter: .zero, radius: r.width, startAngle: -12, endAngle: 12)
        sheen.close()
        NSColor(white: 1, alpha: 0.13).setFill()
        sheen.fill()
        sheen.transform(using: AffineTransform(rotationByDegrees: 180))
        sheen.fill()
        // label = album art, rotating
        let label = NSRect(x: -7, y: -7, width: 14, height: 14)
        NSBezierPath(ovalIn: label).addClip()
        if let art = env.media.artwork {
            art.draw(in: label, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        } else {
            Theme.accent.setFill(); label.fill()
        }
        ctx.restoreGState()
        // spindle
        Theme.rgb(0x111111).setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 1.2, y: c.y - 1.2, width: 2.4, height: 2.4)).fill()
    }
}

// MARK: - media-controls

final class MediaControlsWidget: Widget {
    override class var defaultWidth: CGFloat { 104 }
    private var down: Int?
    private func index(_ p: NSPoint) -> Int { min(2, max(0, Int(p.x / (bounds.width / 3)))) }
    override func touchDown(_ p: NSPoint) { down = index(p); needsDisplay = true }
    override func touchUp(_ p: NSPoint?) { down = nil; needsDisplay = true }
    override func tapped(at p: NSPoint) {
        switch index(p) {
        case 0: env.media.previous()
        case 1: env.media.playPause()
        default: env.media.next()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width / 3
        let playing = env.media.track?.playing == true
        for (i, sym) in ["backward.fill", playing ? "pause.fill" : "play.fill", "forward.fill"].enumerated() {
            let r = NSRect(x: CGFloat(i) * w + 1, y: 0, width: w - 2, height: 30)
            panel(r, color: down == i ? Theme.panelHi : Theme.panel)
            icon(sym, size: 12, at: NSPoint(x: r.midX, y: 15))
        }
    }
}

// MARK: - visualizer

/// Decorative equalizer that dances while music plays (macOS doesn't expose system audio levels
/// without a capture permission, so the bars are driven by the beat of a synthetic groove).
final class VisualizerWidget: Widget {
    override class var defaultWidth: CGFloat { 64 }
    override var wantsAnimation: Bool { true }
    private var levels = [CGFloat](repeating: 0.1, count: 9)

    override func animate(frame: Int) {
        let playing = env.media.track?.playing == true
        let t = Clock.t()
        for i in levels.indices {
            let target: CGFloat = playing
                ? CGFloat(0.25 + 0.75 * abs(sin(t * (2.1 + Double(i) * 0.37) + Double(i) * 1.3) * sin(t * 1.7 + Double(i))))
                : 0.08
            levels[i] += (target - levels[i]) * 0.35
        }
        needsDisplay = true
    }

    override func defaultTap(at p: NSPoint) { env.media.playPause() }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        let n = CGFloat(levels.count)
        let gap: CGFloat = 2
        let w = (bounds.width - 12 - gap * (n - 1)) / n
        for (i, l) in levels.enumerated() {
            let h = max(1.5, l * 20)
            let r = NSRect(x: 6 + CGFloat(i) * (w + gap), y: 25 - h, width: w, height: h)
            let c = Theme.accent.blended(withFraction: CGFloat(i) / n * 0.6, of: Theme.amber) ?? Theme.accent
            c.setFill()
            NSBezierPath(roundedRect: r, xRadius: 1, yRadius: 1).fill()
        }
    }
}
