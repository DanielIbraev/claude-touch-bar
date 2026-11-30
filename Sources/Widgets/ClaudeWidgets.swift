import AppKit

// MARK: - claude: Clawd + live status

final class ClaudeWidget: Widget {
    override class var defaultWidth: CGFloat { 286 }
    override var wantsAnimation: Bool { true }

    private let clawdView = ClawdView(frame: NSRect(x: 1, y: 0, width: 50, height: 30))
    private var tapMood: (Clawd.Mood, Double)?
    private var lastKind: ClaudeMonitor.Kind = .idle
    private var kindChangedAt = Clock.t()

    override func setup() {
        clawdView.wantsLayer = true
        addSubview(clawdView)
    }

    private var lastText = ""

    /// Pixel art only changes ~8×/s, so Clawd redraws at half the frame rate; the text panel redraws
    /// only when its words change or when an effect (scanner / glow / green wash) is running.
    override func animate(frame: Int) {
        if Clock.isDemo || frame % 2 == 0 { clawdView.needsDisplay = true }
        let s = env.claude.summary(now: Clock.date())
        let text = s.title + s.subtitle
        let effect = s.kind == .working || s.kind == .attention || (s.kind == .done && Clock.t() - kindChangedAt < 13)
        if Clock.isDemo || text != lastText || (effect && frame % 3 == 0) {
            lastText = text
            needsDisplay = true
        }
    }

    override func defaultTap(at p: NSPoint) {
        if p.x < 50 {
            tapMood = ([.love, .dance, .happy].randomElement()!, Clock.t() + 2.5)
        } else {
            SystemActions.activateOwner(of: env.claude.summary(now: Date()).focusPid)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let t = Clock.t()
        let s = env.claude.summary(now: Clock.date())
        if s.kind != lastKind { lastKind = s.kind; kindChangedAt = t }
        let since = t - kindChangedAt

        panel()
        let tx: CGFloat = 52
        switch s.kind {
        case .attention:
            let a = 0.35 + 0.35 * CGFloat(sin(t * 5) * 0.5 + 0.5)
            Theme.amber.withAlphaComponent(a * 0.22).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6.5, yRadius: 6.5).fill()
            let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: 6, yRadius: 6)
            border.lineWidth = 1.5
            Theme.amber.withAlphaComponent(a + 0.25).setStroke()
            border.stroke()
        case .done:
            let fade = max(0.0, 1 - since / 12)
            if fade > 0 {
                ctx.saveGState()
                NSBezierPath(roundedRect: bounds, xRadius: 6.5, yRadius: 6.5).addClip()
                Theme.green.withAlphaComponent(CGFloat(0.12 + 0.26 * fade)).setFill()
                NSRect(x: 0, y: 0, width: bounds.width * CGFloat(min(1, since / 0.45)), height: 30).fill()
                ctx.restoreGState()
            }
        case .working:
            let track = NSRect(x: tx, y: 27.2, width: bounds.width - tx - 10, height: 1.6)
            Theme.faint.withAlphaComponent(0.18).setFill()
            NSBezierPath(roundedRect: track, xRadius: 0.8, yRadius: 0.8).fill()
            let seg: CGFloat = 46
            let ph = CGFloat((t * 0.55).truncatingRemainder(dividingBy: 1))
            ctx.saveGState()
            NSBezierPath(rect: track).addClip()
            NSGradient(colors: [Theme.accent.withAlphaComponent(0), Theme.orangeLight, Theme.accent.withAlphaComponent(0)])?
                .draw(in: NSRect(x: track.minX - seg + (track.width + seg) * ph, y: track.minY, width: seg, height: track.height), angle: 0)
            ctx.restoreGState()
        case .idle: break
        }

        // Mood
        var mood: Clawd.Mood
        switch s.kind {
        case .attention: mood = .attention
        case .done: mood = s.celebrate ? .happy : .idle
        case .working: mood = .working
        case .idle:
            let lowBattery = (env.system.battery ?? 100) <= 15 && !env.system.onAC
            mood = s.sleepy ? .sleepy : (lowBattery ? .worried : .idle)
        }
        if let (m, until) = tapMood { if t < until { mood = m } else { tapMood = nil } }
        clawdView.clawd.mood = mood

        let (color, prefix): (NSColor, String) = {
            switch s.kind {
            case .attention: return (Theme.amber, "● ")
            case .done: return (Theme.green, "✓ ")
            case .working: return (Theme.cream, "")
            case .idle: return (Theme.text, "")
            }
        }()
        drawText(prefix + s.title, font: Theme.font(11.5, .semibold), color: color,
                 in: NSRect(x: tx, y: 2.2, width: bounds.width - tx - 8, height: 15))
        drawText(s.subtitle, font: Theme.mono(9.5, .medium), color: Theme.dim,
                 in: NSRect(x: tx, y: 15.2, width: bounds.width - tx - 8, height: 13))
    }
}

// MARK: - claude-avatar: just Clawd

final class ClawdWidget: Widget {
    override class var defaultWidth: CGFloat { 52 }
    override var wantsAnimation: Bool { true }
    private lazy var clawdView = ClawdView(frame: bounds)
    private var tapMood: (Clawd.Mood, Double)?

    override func setup() {
        clawdView.wantsLayer = true
        clawdView.autoresizingMask = [.width, .height]
        addSubview(clawdView)
    }

    override func animate(frame: Int) {
        guard Clock.isDemo || frame % 2 == 0 else { return }
        let s = env.claude.summary(now: Clock.date())
        var mood: Clawd.Mood = {
            switch s.kind {
            case .attention: return .attention
            case .done: return s.celebrate ? .happy : .idle
            case .working: return .working
            case .idle: return s.sleepy ? .sleepy : .idle
            }
        }()
        if let (m, until) = tapMood { if Clock.t() < until { mood = m } else { tapMood = nil } }
        clawdView.clawd.mood = mood
        clawdView.needsDisplay = true
    }

    override func defaultTap(at p: NSPoint) { tapMood = ([.love, .dance].randomElement()!, Clock.t() + 2.5) }
    override func defaultHold() { SystemActions.activateOwner(of: env.claude.summary(now: Date()).focusPid) }
    override func draw(_ dirtyRect: NSRect) { if config.bool("panel") == true { panel() } }
}

// MARK: - claude-usage

final class ClaudeUsageWidget: Widget {
    override class var defaultWidth: CGFloat { 146 }
    enum Mode: Int { case today, fiveHours, week }
    private var mode = Mode.today

    override func setup() {
        switch config.string("mode") {
        case "5h": mode = .fiveHours
        case "week": mode = .week
        default: break
        }
    }

    override func defaultTap(at p: NSPoint) {
        mode = Mode(rawValue: (mode.rawValue + 1) % 3) ?? .today
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        let s = env.usage.snapshot
        let (bucket, bars, label, current): (UsageMonitor.Bucket, [Int64], String, Int) = {
            switch mode {
            case .today: return (s.today, s.todayHours, "TODAY", Calendar.current.component(.hour, from: Clock.date()))
            case .fiveHours: return (s.last5h, s.last5hHours, "LAST 5H", 4)
            case .week: return (s.week, s.weekDays, "7 DAYS", 6)
            }
        }()

        var x: CGFloat = 7
        if let lim = env.claude.limits, let raw = (mode == .week ? lim.sevenDay : lim.fiveHour) {
            let reset = mode == .week ? lim.sevenDayReset : lim.fiveHourReset
            let stale = reset.map { $0 < Date() } ?? false
            let pct = stale ? 0 : raw / 100
            Ring.draw(center: NSPoint(x: x + 10.5, y: 15), radius: 9, value: pct, color: Theme.load(pct))
            drawText(stale ? "–" : "\(Int(raw.rounded()))", font: Theme.mono(8, .bold), color: Theme.text,
                     in: NSRect(x: x, y: 9.5, width: 21, height: 11), align: .center)
            x += 26
        }

        let value = s.ready ? Fmt.tokens(bucket.tokens) : "…"
        let vf = Theme.mono(12.5, .semibold)
        drawText(value, font: vf, color: Theme.text, in: NSRect(x: x, y: 1.5, width: 70, height: 16))
        drawText("tok", font: Theme.font(8.5, .medium), color: Theme.dim,
                 in: NSRect(x: x + textWidth(value, font: vf) + 2.5, y: 5.2, width: 20, height: 11))
        drawText(s.ready ? "\(label) \(bucket.prompts)⏎" : "scanning…", font: Theme.font(8.5, .medium), color: Theme.dim,
                 in: NSRect(x: x, y: 16.5, width: bounds.width - x - 52, height: 12))

        Sparkline.bars(bars, in: NSRect(x: bounds.width - 50, y: 5, width: 44, height: 20), highlight: current)
    }
}

// MARK: - claude-limits

final class ClaudeLimitsWidget: Widget {
    override class var defaultWidth: CGFloat { 150 }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        guard let lim = env.claude.limits else {
            twoLine("Plan limits", "run claude in a terminal once")
            return
        }
        row(y: 3, label: "5H", pct: lim.fiveHour, reset: lim.fiveHourReset)
        row(y: 16, label: "7D", pct: lim.sevenDay, reset: lim.sevenDayReset)
    }

    private func row(y: CGFloat, label: String, pct: Double?, reset: Date?) {
        drawText(label, font: Theme.font(8, .bold), color: Theme.dim, in: NSRect(x: 7, y: y, width: 18, height: 11))
        let stale = reset.map { $0 < Date() } ?? false
        let v = stale ? 0 : (pct ?? 0) / 100
        Bar.draw(NSRect(x: 25, y: y + 3.5, width: bounds.width - 92, height: 4), value: v, color: Theme.load(v))
        var txt = pct.map { "\(Int(stale ? 0 : $0.rounded()))%" } ?? "–"
        if let r = reset, !stale { txt += " " + Fmt.countdown(r.timeIntervalSinceNow) }
        drawText(txt, font: Theme.mono(8.5, .semibold), color: Theme.text,
                 in: NSRect(x: bounds.width - 64, y: y - 0.5, width: 58, height: 12), align: .right)
    }
}

// MARK: - claude-sessions

final class ClaudeSessionsWidget: Widget {
    override class var defaultWidth: CGFloat { 96 }
    override var wantsAnimation: Bool { true }
    override func animate(frame: Int) { if frame % 3 == 0 { needsDisplay = true } }
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/Applications/Claude.app") }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        let states = env.claude.sessionStates
        let t = Clock.t()
        var x: CGFloat = 9
        for (i, (_, kind)) in states.prefix(8).enumerated() {
            let color: NSColor
            var r: CGFloat = 3
            switch kind {
            case .working: color = Theme.accent; r += 0.8 * CGFloat(sin(t * 5 + Double(i)))
            case .done: color = Theme.green
            case .attention: color = Theme.amber; r += 0.9 * CGFloat(sin(t * 9))
            case .idle: color = Theme.faint
            }
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: x + 3 - r, y: 9.5 - r, width: r * 2, height: r * 2)).fill()
            x += 9.5
        }
        let working = states.filter { $0.1 == .working }.count
        let label = states.isEmpty ? "no sessions" : (working > 0 ? "\(working) working" : "\(states.count) open")
        drawText(label, font: Theme.font(8.5, .medium), color: Theme.dim, in: NSRect(x: 7, y: 16.5, width: bounds.width - 12, height: 12))
    }
}

// MARK: - claude-app: Claude in general (chat), not just Claude Code

/// Opens the Claude desktop app (or claude.ai if it isn't installed). Hold for a fresh chat in the browser.
final class ClaudeAppWidget: IconButtonWidget {
    override class var defaultWidth: CGFloat { 96 }
    override var defaultLabel: String? { "Ask Claude" }
    override var customImage: NSImage? { Clawd.icon(height: 12) }

    override func defaultTap(at p: NSPoint) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        } else if let u = URL(string: "https://claude.ai/new") {
            NSWorkspace.shared.open(u)
        }
    }

    override func defaultHold() { if let u = URL(string: "https://claude.ai/new") { NSWorkspace.shared.open(u) } }
}

// MARK: - claude-new

final class ClaudeNewWidget: IconButtonWidget {
    override class var defaultWidth: CGFloat { 78 }
    override var defaultLabel: String? { "New" }
    override var customImage: NSImage? { Clawd.icon(height: 12) }

    override func defaultTap(at p: NSPoint) {
        let dir = (config.string("dir") ?? "~").replacingOccurrences(of: "\"", with: "")
        let cmd = config.string("command") ?? "claude"
        let app = config.string("app") ?? "Terminal"
        if app == "Terminal" {
            MediaMonitor.osascript("""
            tell application "Terminal"
              activate
              do script "cd \(dir) && \(cmd)"
            end tell
            """)
        } else {
            SystemActions.run("/usr/bin/open", ["-a", app, (dir as NSString).expandingTildeInPath])
        }
    }
}

// MARK: - Shared drawing bits

enum Ring {
    static func draw(center: NSPoint, radius: CGFloat, value: Double, color: NSColor, width: CGFloat = 2.4) {
        let bg = NSBezierPath()
        bg.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        bg.lineWidth = width
        Theme.faint.withAlphaComponent(0.35).setStroke()
        bg.stroke()
        guard value > 0 else { return }
        let fg = NSBezierPath()
        fg.appendArc(withCenter: center, radius: radius, startAngle: -90, endAngle: -90 + 360 * CGFloat(min(1, value)), clockwise: false)
        fg.lineWidth = width
        fg.lineCapStyle = .round
        color.setStroke()
        fg.stroke()
    }
}

enum Bar {
    static func draw(_ r: NSRect, value: Double, color: NSColor) {
        Theme.faint.withAlphaComponent(0.3).setFill()
        NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
        let f = NSRect(x: r.minX, y: r.minY, width: max(r.height, r.width * CGFloat(min(1, max(0, value)))), height: r.height)
        color.setFill()
        NSBezierPath(roundedRect: f, xRadius: r.height / 2, yRadius: r.height / 2).fill()
    }
}

enum Sparkline {
    static func bars(_ values: [Int64], in area: NSRect, highlight: Int?) {
        let maxV = max(1, values.max() ?? 1)
        let n = CGFloat(values.count)
        let gap: CGFloat = values.count > 10 ? 0.6 : 2
        let w = (area.width - gap * (n - 1)) / n
        for (i, v) in values.enumerated() {
            let h = max(1.2, CGFloat(Double(v) / Double(maxV)) * area.height)
            (i == highlight ? Theme.accent : Theme.faint).setFill()
            NSBezierPath(roundedRect: NSRect(x: area.minX + CGFloat(i) * (w + gap), y: area.maxY - h, width: w, height: h),
                         xRadius: min(1, w / 2), yRadius: min(1, w / 2)).fill()
        }
    }

    static func line(_ values: [Double], in r: NSRect, color: NSColor, maxValue: Double? = nil, fill: Bool = true) {
        guard values.count > 1 else { return }
        let m = maxValue ?? max(values.max() ?? 1, 0.0001)
        let step = r.width / CGFloat(values.count - 1)
        let path = NSBezierPath()
        for (i, v) in values.enumerated() {
            let p = NSPoint(x: r.minX + CGFloat(i) * step, y: r.maxY - CGFloat(min(1, v / m)) * r.height)
            i == 0 ? path.move(to: p) : path.line(to: p)
        }
        if fill {
            let area = path.copy() as! NSBezierPath
            area.line(to: NSPoint(x: r.maxX, y: r.maxY))
            area.line(to: NSPoint(x: r.minX, y: r.maxY))
            area.close()
            color.withAlphaComponent(0.22).setFill()
            area.fill()
        }
        path.lineWidth = 1.2
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }
}
