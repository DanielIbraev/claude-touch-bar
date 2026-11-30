import AppKit
import EventKit

// MARK: - System

final class StatsWidget: Widget {
    override class var defaultWidth: CGFloat { 96 }
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/System/Applications/Utilities/Activity Monitor.app") }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        row(3.5, "CPU", env.system.cpu)
        row(16, "MEM", env.system.memory)
    }
    private func row(_ y: CGFloat, _ label: String, _ v: Double) {
        drawText(label, font: Theme.font(8, .bold), color: Theme.dim, in: NSRect(x: 7, y: y, width: 24, height: 11))
        Bar.draw(NSRect(x: 30, y: y + 3.6, width: bounds.width - 64, height: 4), value: v, color: Theme.load(v))
        drawText("\(Int((v * 100).rounded()))%", font: Theme.mono(9, .semibold), color: Theme.text,
                 in: NSRect(x: bounds.width - 33, y: y - 0.5, width: 28, height: 12), align: .right)
    }
}

class GaugeWidget: Widget {
    override class var defaultWidth: CGFloat { 84 }
    var label: String { "" }
    var value: Double { 0 }
    var text: String { "\(Int((value * 100).rounded()))%" }
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/System/Applications/Utilities/Activity Monitor.app") }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        Ring.draw(center: NSPoint(x: 17, y: 15), radius: 9.5, value: value, color: Theme.load(value))
        twoLine(text, label, x: 32)
    }
}

final class CPUWidget: GaugeWidget {
    // Name the busiest app only when the CPU is actually busy; otherwise just "CPU".
    override var label: String {
        guard value > 0.25, let p = topProcess, !p.isEmpty else { return "CPU" }
        return p.count > 10 ? String(p.prefix(9)) + "…" : p
    }
    override var value: Double { env.system.cpu }
    private var topProcess: String?
    private var lastCheck = -100.0

    /// Shows the busiest process under the percentage (refreshed every 5 s).
    override func update() {
        super.update()
        guard config.bool("topProcess") != false, Clock.t() - lastCheck > 5 else { return }
        lastCheck = Clock.t()
        if Clock.isDemo { topProcess = "Xcode"; return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/ps")
            p.arguments = ["-Aceo", "pcpu=,comm=", "-r"]
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
            try? p.run()
            let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            p.waitUntilExit()
            let first = out.split(separator: "\n").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            let name = first.split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init)
            DispatchQueue.main.async { self?.topProcess = name }
        }
    }
}

final class MemoryWidget: GaugeWidget {
    override var label: String { "MEMORY" }
    override var value: Double { env.system.memory }
}

final class CPUGraphWidget: Widget {
    override class var defaultWidth: CGFloat { 120 }
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/System/Applications/Utilities/Activity Monitor.app") }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        let h = env.system.cpuHistory
        Sparkline.line(h, in: NSRect(x: 4, y: 4, width: bounds.width - 8, height: 23), color: Theme.load(env.system.cpu), maxValue: 1)
        drawText("CPU \(Int((env.system.cpu * 100).rounded()))%", font: Theme.mono(8.5, .bold), color: Theme.text,
                 in: NSRect(x: 7, y: 2, width: 70, height: 11))
    }
}

final class NetworkWidget: Widget {
    override class var defaultWidth: CGFloat { 104 }
    private var showIP = false

    /// Tap toggles between speeds and your local IP; hold copies the IP.
    override func defaultTap(at p: NSPoint) { showIP.toggle(); needsDisplay = true }
    override func defaultHold() {
        guard let ip = Self.localIP else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ip, forType: .string)
    }

    static var localIP: String? {
        if Clock.isDemo { return "192.168.1.42" }
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return nil }
        defer { freeifaddrs(ifap) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = p {
            let f = cur.pointee
            let name = String(cString: f.ifa_name)
            if let a = f.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), name.hasPrefix("en") {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                return String(cString: host)
            }
            p = f.ifa_next
        }
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        if showIP {
            twoLine(Self.localIP ?? "offline", "LOCAL IP · HOLD TO COPY")
            return
        }
        let n = env.network
        icon("arrow.down", size: 8, color: Theme.green, at: NSPoint(x: 11, y: 9))
        icon("arrow.up", size: 8, color: Theme.accent, at: NSPoint(x: 11, y: 21.5))
        drawText(NetworkMonitor.rate(n.down), font: Theme.mono(9.5, .semibold), color: Theme.text, in: NSRect(x: 19, y: 2.5, width: bounds.width - 24, height: 13))
        drawText(NetworkMonitor.rate(n.up), font: Theme.mono(9.5, .semibold), color: Theme.dim, in: NSRect(x: 19, y: 15, width: bounds.width - 24, height: 13))
    }
}

final class DiskWidget: GaugeWidget {
    private var cached: (Int64, Int64) = (0, 1)
    private var lastRead = -100.0
    override func update() {
        if Clock.t() - lastRead > 30 { cached = Clock.isDemo ? (212_000_000_000, 500_000_000_000) : SystemMonitor.disk; lastRead = Clock.t() }
        needsDisplay = true
    }
    override var label: String { "FREE" }
    override var value: Double { cached.1 > 0 ? 1 - Double(cached.0) / Double(cached.1) : 0 }
    override var text: String { Fmt.bytes(cached.0).replacingOccurrences(of: " ", with: "") }
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/System/Applications/Utilities/Disk Utility.app") }
}

final class BatteryWidget: Widget {
    override class var defaultWidth: CGFloat { 100 }
    override func defaultTap(at p: NSPoint) { Actions.perform("url:x-apple.systempreferences:com.apple.Battery-Settings.extension", env: env) }
    override var wantsAnimation: Bool { env.system.charging }
    override func animate(frame: Int) { if frame % 3 == 0 { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        let s = env.system
        guard let pct = s.battery else { twoLine("AC", "no battery"); return }
        let b = NSRect(x: 7, y: 9, width: 22, height: 12)
        let body = NSBezierPath(roundedRect: b, xRadius: 3, yRadius: 3)
        body.lineWidth = 1.2
        Theme.dim.setStroke(); body.stroke()
        Theme.dim.setFill()
        NSBezierPath(roundedRect: NSRect(x: b.maxX + 1, y: b.midY - 2, width: 1.8, height: 4), xRadius: 0.8, yRadius: 0.8).fill()
        var level = CGFloat(pct) / 100
        let color: NSColor = s.charging || s.onAC ? Theme.green : (pct <= 20 ? Theme.red : Theme.text)
        if s.charging {   // a little "filling up" wave
            let ph = CGFloat(Clock.t().truncatingRemainder(dividingBy: 1.6) / 1.6)
            level = min(1, level + (1 - level) * ph * 0.6)
        }
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: b.minX + 2, y: b.minY + 2, width: max(1, (b.width - 4) * level), height: b.height - 4),
                     xRadius: 1.5, yRadius: 1.5).fill()
        if s.charging { icon("bolt.fill", size: 8, color: Theme.ink, at: NSPoint(x: b.midX, y: b.midY), weight: .black) }
        let sub = s.minutesLeft.map { (s.charging ? "full in " : "") + Fmt.countdown(Double($0 * 60)) + (s.charging ? "" : " left") } ?? (s.onAC ? "on power" : "battery")
        twoLine("\(pct)%", sub, x: 36)
    }
}

final class UptimeWidget: Widget {
    override class var defaultWidth: CGFloat { 84 }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        let u = Clock.isDemo ? 3 * 86_400 + 4 * 3600 : SystemMonitor.uptime
        let d = Int(u) / 86_400, h = (Int(u) / 3600) % 24, m = (Int(u) / 60) % 60
        twoLine(d > 0 ? "\(d)d \(h)h" : "\(h)h \(m)m", "UPTIME")
    }
}

final class WiFiWidget: Widget {
    override class var defaultWidth: CGFloat { 44 }
    private var rssi: Int?
    override func update() { rssi = Clock.isDemo ? -52 : SystemMonitor.wifiRSSI; needsDisplay = true }
    override func defaultTap(at p: NSPoint) { Actions.perform("url:x-apple.systempreferences:com.apple.wifi-settings-extension", env: env) }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        guard let r = rssi else { icon("wifi.slash", size: 13, color: Theme.dim, at: NSPoint(x: bounds.midX, y: 15)); return }
        let q = min(1, max(0, Double(r + 90) / 40))
        if #available(macOS 13.0, *), let img = NSImage(systemSymbolName: "wifi", variableValue: q, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold).applying(.init(paletteColors: [Theme.text]))) {
            image(img, in: NSRect(x: bounds.midX - img.size.width / 2, y: 15 - img.size.height / 2, width: img.size.width, height: img.size.height))
        } else {
            icon("wifi", size: 13, color: q > 0.4 ? Theme.text : Theme.amber, at: NSPoint(x: bounds.midX, y: 15))
        }
    }
}

// MARK: - Time

final class ClockWidget: Widget {
    override class var defaultWidth: CGFloat { 74 }
    private lazy var timeFmt: DateFormatter = {
        let f = DateFormatter()
        if let custom = config.string("format") { f.dateFormat = custom } else {
            let twelve = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? true
            f.dateFormat = twelve ? "h:mm" : "HH:mm"
        }
        return f
    }()
    private let dayFmt: DateFormatter = { let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEE d"); return f }()
    private var seconds = false
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/System/Applications/Calendar.app") }
    /// Hold to show seconds.
    override func defaultHold() { seconds.toggle(); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        let now = Clock.date()
        var time = timeFmt.string(from: now)
        if seconds { time += String(format: ":%02d", Calendar.current.component(.second, from: now)) }
        drawText(time, font: Theme.mono(13, .semibold), color: Theme.text, in: NSRect(x: 7, y: 1.2, width: bounds.width - 12, height: 17))
        drawText(dayFmt.string(from: now), font: Theme.font(8.5, .medium), color: Theme.dim, in: NSRect(x: 7, y: 16.5, width: 44, height: 12))
        if config.bool("battery") != false, let pct = env.system.battery {
            let c: NSColor = env.system.charging || env.system.onAC ? Theme.green : (pct <= 20 ? Theme.red : Theme.dim)
            drawText("\(pct)%", font: Theme.mono(8.5, .semibold), color: c, in: NSRect(x: bounds.width - 34, y: 16.5, width: 28, height: 12), align: .right)
        }
    }
}

final class DateWidget: Widget {
    override class var defaultWidth: CGFloat { 40 }
    override func defaultTap(at p: NSPoint) { SystemActions.openApp("/System/Applications/Calendar.app") }
    override func draw(_ dirtyRect: NSRect) {
        let now = Clock.date()
        let r = NSRect(x: bounds.midX - 14, y: 1.5, width: 28, height: 27)
        panel(r, color: Theme.cream, radius: 5)
        let top = NSRect(x: r.minX, y: r.minY, width: r.width, height: 8)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).addClip()
        Theme.red.setFill(); top.fill()
        NSGraphicsContext.restoreGraphicsState()
        let m = DateFormatter(); m.dateFormat = "MMM"
        drawText(m.string(from: now).uppercased(), font: Theme.font(6, .heavy), color: .white, in: NSRect(x: r.minX, y: r.minY + 0.5, width: r.width, height: 8), align: .center)
        drawText("\(Calendar.current.component(.day, from: now))", font: Theme.font(13, .bold), color: Theme.ink, in: NSRect(x: r.minX, y: r.minY + 8.5, width: r.width, height: 17), align: .center)
    }
}

final class WorldClockWidget: Widget {
    override class var defaultWidth: CGFloat { 84 }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        let tz = TimeZone(identifier: config.string("timezone") ?? "UTC") ?? TimeZone(secondsFromGMT: 0)!
        let f = DateFormatter()
        f.timeZone = tz
        let twelve = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? true
        f.dateFormat = twelve ? "h:mm a" : "HH:mm"
        let label = config.string("label") ?? tz.identifier.split(separator: "/").last.map(String.init)?.replacingOccurrences(of: "_", with: " ") ?? "UTC"
        let hour = Calendar.current.dateComponents(in: tz, from: Clock.date()).hour ?? 12
        icon((6..<19).contains(hour) ? "sun.max.fill" : "moon.fill", size: 10, color: (6..<19).contains(hour) ? Theme.amber : Theme.blue, at: NSPoint(x: bounds.width - 12, y: 22))
        twoLine(f.string(from: Clock.date()).replacingOccurrences(of: " ", with: "").lowercased(), label.uppercased())
    }
}

final class PomodoroWidget: Widget {
    override class var defaultWidth: CGFloat { 92 }
    override var wantsAnimation: Bool { running }
    private var running = false
    private var remaining: Double = 0
    private var lastT = Clock.t()
    private var total: Double { (config.number("minutes") ?? 25) * 60 }
    private var doneAt: Double?

    override func setup() { remaining = total }
    override func animate(frame: Int) {
        let t = Clock.t(); let dt = t - lastT; lastT = t
        guard running else { return }
        remaining -= dt
        if remaining <= 0 {
            running = false; remaining = total
            doneAt = Clock.t()
            NSSound(named: "Glass")?.play()
            env.app?.notify("Pomodoro done 🍅")
        }
        if frame % 10 == 0 { needsDisplay = true }
    }
    override func defaultTap(at p: NSPoint) { doneAt = nil; running.toggle(); lastT = Clock.t(); needsDisplay = true }
    override func defaultHold() { doneAt = nil; running = false; remaining = total; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        if let d = doneAt, Clock.t() - d < 15 {
            panel(color: Theme.green.withAlphaComponent(0.35))
            twoLine("Done! 🎉", "TAP FOR ANOTHER", topColor: Theme.green)
            return
        }
        panel()
        let shown = Clock.isDemo ? total * 0.62 : remaining
        let idle = !running && shown >= total && !Clock.isDemo
        let c = NSPoint(x: 17, y: 15)
        Ring.draw(center: c, radius: 9.5, value: idle ? 0 : 1 - shown / total, color: Theme.red)
        icon(running || Clock.isDemo ? "timer" : "play.fill", size: running || Clock.isDemo ? 9 : 8, color: Theme.red, at: c)
        if idle {
            twoLine("\(Int(total / 60)) min", "FOCUS", x: 32)
        } else {
            twoLine(Fmt.clock(shown), running || Clock.isDemo ? "FOCUSING" : "PAUSED", x: 32)
        }
    }
}

final class StopwatchWidget: Widget {
    override class var defaultWidth: CGFloat { 84 }
    override var wantsAnimation: Bool { start != nil }
    private var start: Double?
    private var accumulated: Double = 0
    private var elapsed: Double { accumulated + (start.map { Clock.t() - $0 } ?? 0) }
    override func animate(frame: Int) { if frame % 3 == 0 { needsDisplay = true } }
    override func defaultTap(at p: NSPoint) {
        if let s = start { accumulated += Clock.t() - s; start = nil } else { start = Clock.t() }
        needsDisplay = true
    }
    override func defaultHold() { start = nil; accumulated = 0; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        panel()
        let e = elapsed
        twoLine(String(format: "%@.%d", Fmt.clock(e), Int(e * 10) % 10), start != nil ? "RUNNING" : "STOPWATCH",
                topColor: start != nil ? Theme.green : Theme.text)
    }
}

final class CalendarWidget: Widget {
    override class var defaultWidth: CGFloat { 170 }
    private let store = EKEventStore()
    private var next: EKEvent?
    private var granted = false
    private var lastFetch = -100.0

    override func setup() {
        guard !Clock.isDemo else { return }
        let done: (Bool, Error?) -> Void = { [weak self] ok, _ in DispatchQueue.main.async { self?.granted = ok; self?.fetch() } }
        if #available(macOS 14.0, *) { store.requestFullAccessToEvents(completion: done) } else { store.requestAccess(to: .event, completion: done) }
    }

    private func fetch() {
        guard granted else { return }
        lastFetch = Clock.t()
        let now = Date()
        let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-600), end: now.addingTimeInterval(86_400 * 2), calendars: nil)
        next = store.events(matching: pred).filter { !$0.isAllDay && $0.endDate > now }.sorted { $0.startDate < $1.startDate }.first
    }

    override func update() { if Clock.t() - lastFetch > 60 { fetch() }; needsDisplay = true }
    override func defaultTap(at p: NSPoint) {
        if granted || Clock.isDemo { SystemActions.openApp("/System/Applications/Calendar.app") }
        else { Actions.perform("url:x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars", env: env) }
    }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        let title: String, sub: String
        var color = Theme.text
        if Clock.isDemo {
            title = "Design review"; sub = "in 12m · Zoom"
        } else if let e = next {
            title = e.title ?? "Event"
            let d = e.startDate.timeIntervalSinceNow
            sub = d <= 0 ? "now · ends in \(Fmt.countdown(e.endDate.timeIntervalSinceNow))" : "in \(Fmt.countdown(d))" + (e.location.map { " · \($0)" } ?? "")
            if d < 300 { color = Theme.amber }
        } else {
            title = granted ? "No more events" : "Calendar"; sub = granted ? "enjoy the free time" : "allow access in Settings"
        }
        if let c = next?.calendar?.color { c.setFill() } else { Theme.accent.setFill() }
        NSBezierPath(roundedRect: NSRect(x: 6, y: 5, width: 3, height: 20), xRadius: 1.5, yRadius: 1.5).fill()
        drawText(title, font: Theme.font(11, .semibold), color: color, in: NSRect(x: 14, y: 2.2, width: bounds.width - 20, height: 15))
        drawText(sub, font: Theme.font(8.5, .medium), color: Theme.dim, in: NSRect(x: 14, y: 16.5, width: bounds.width - 20, height: 12))
    }
}

// MARK: - Custom

/// `script` — show the output of any command. { "type": "script", "command": "git -C ~/code/app branch --show-current", "interval": 10, "symbol": "arrow.triangle.branch" }
final class ScriptWidget: Widget {
    override class var defaultWidth: CGFloat { 120 }
    private var output = "…"
    private var lastRun = -1000.0
    private var running = false

    override func update() {
        let interval = config.number("interval") ?? 10
        if !running, Clock.t() - lastRun >= interval { run() }
        needsDisplay = true
    }

    private func run() {
        guard let cmd = config.string("command") else { output = "set \"command\""; return }
        running = true
        lastRun = Clock.t()
        let work = { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-lc", cmd]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            try? p.run()
            // never let a stuck command freeze the widget
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + (self?.config.number("timeout") ?? 10), execute: killer)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            killer.cancel()
            let out = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let apply = { self?.output = out.isEmpty ? "—" : out; self?.running = false; self?.needsDisplay = true }
            if Clock.isDemo { apply() } else { DispatchQueue.main.async(execute: apply) }
        }
        if Clock.isDemo { work() } else { DispatchQueue.global(qos: .utility).async(execute: work) }
    }

    override func defaultTap(at p: NSPoint) { lastRun = -1000; update() }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        var x: CGFloat = 7
        if let sym = config.string("symbol") { icon(sym, size: 11, color: config.color("color") ?? Theme.accent, at: NSPoint(x: 15, y: 15)); x = 26 }
        let lines = output.split(separator: "\n", maxSplits: 1).map(String.init)
        if lines.count > 1 || config.string("label") != nil {
            twoLine(lines[0], config.string("label") ?? lines[1], x: x)
        } else {
            drawText(lines.first ?? "", font: Theme.mono(11, .semibold), color: config.color("color") ?? Theme.text,
                     in: NSRect(x: x, y: 8, width: bounds.width - x - 6, height: 15))
        }
    }
}

final class TextWidget: Widget {
    override class var defaultWidth: CGFloat { 90 }
    override func draw(_ dirtyRect: NSRect) {
        if config.bool("panel") != false { panel() }
        drawText(config.string("text") ?? "Hello ✳", font: Theme.font(CGFloat(config.number("size") ?? 12), .semibold),
                 color: config.color("color") ?? Theme.text, in: NSRect(x: 4, y: 7, width: bounds.width - 8, height: 17), align: .center)
    }
}

// MARK: - Network data

/// Current weather from Open-Meteo (free, no key). Options: "location": "Berlin" or "lat"/"lon"; "unit": "c" | "f".
final class WeatherWidget: Widget {
    override class var defaultWidth: CGFloat { 92 }
    private var temp: Double?, code = 0, isDay = true, place = ""
    private var lastFetch = -10_000.0

    override func update() {
        if Clock.isDemo { temp = 72; code = 1; place = "SAN FRANCISCO"; return }
        if Clock.t() - lastFetch > (temp == nil ? 60 : 900) { fetch() }
        needsDisplay = true
    }

    private func fetch() {
        lastFetch = Clock.t()
        let unit = (config.string("unit") ?? (Locale.current.usesMetricSystem ? "c" : "f")).lowercased() == "f" ? "fahrenheit" : "celsius"
        func forecast(_ lat: Double, _ lon: Double) {
            let u = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,is_day&temperature_unit=\(unit)"
            guard let url = URL(string: u) else { return }
            URLSession.shared.dataTask(with: url) { [weak self] d, _, _ in
                guard let d, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let c = j["current"] as? [String: Any] else { return }
                DispatchQueue.main.async {
                    self?.temp = (c["temperature_2m"] as? NSNumber)?.doubleValue
                    self?.code = (c["weather_code"] as? NSNumber)?.intValue ?? 0
                    self?.isDay = (c["is_day"] as? NSNumber)?.intValue != 0
                    self?.needsDisplay = true
                }
            }.resume()
        }
        if let lat = config.number("lat"), let lon = config.number("lon") {
            place = config.string("label") ?? ""
            forecast(lat, lon)
        } else if let loc = config.string("location"),
                  let q = loc.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?count=1&name=\(q)") {
            URLSession.shared.dataTask(with: url) { [weak self] d, _, _ in
                guard let d, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let r = (j["results"] as? [[String: Any]])?.first,
                      let lat = (r["latitude"] as? NSNumber)?.doubleValue, let lon = (r["longitude"] as? NSNumber)?.doubleValue else { return }
                DispatchQueue.main.async { self?.place = self?.config.string("label") ?? (r["name"] as? String ?? loc) }
                forecast(lat, lon)
            }.resume()
        }
    }

    private var symbol: String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        guard config.string("location") != nil || config.number("lat") != nil || Clock.isDemo else {
            twoLine("Weather", "set \"location\" in config"); return
        }
        guard let temp else { twoLine("…", "loading"); return }
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .medium).applying(.preferringMulticolor())) {
            image(img, in: NSRect(x: 17 - img.size.width / 2, y: 15 - img.size.height / 2, width: img.size.width, height: img.size.height))
        }
        twoLine("\(Int(temp.rounded()))°", place.uppercased(), x: 32)
    }
}

/// Crypto spot price from Coinbase's public API. Options: "symbol": "BTC", "currency": "USD".
final class CryptoWidget: Widget {
    override class var defaultWidth: CGFloat { 118 }
    private var price: Double?
    private var history: [Double] = []
    private var lastFetch = -10_000.0
    private var sym: String { (config.string("symbol") ?? "BTC").uppercased() }
    private var cur: String { (config.string("currency") ?? "USD").uppercased() }

    override func update() {
        if Clock.isDemo {
            history = (0..<30).map { (i: Int) -> Double in let x = Double(i); return 97_000.0 + 900.0 * sin(x / 4.0) + x * 40.0 }; price = history.last; return
        }
        if Clock.t() - lastFetch > (price == nil ? 20 : 60) { fetch() }
        needsDisplay = true
    }

    private func fetch() {
        lastFetch = Clock.t()
        guard let url = URL(string: "https://api.coinbase.com/v2/prices/\(sym)-\(cur)/spot") else { return }
        URLSession.shared.dataTask(with: url) { [weak self] d, _, _ in
            guard let d, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let amount = ((j["data"] as? [String: Any])?["amount"] as? String).flatMap(Double.init) else { return }
            DispatchQueue.main.async {
                self?.price = amount
                self?.history.append(amount)
                if (self?.history.count ?? 0) > 60 { self?.history.removeFirst() }
                self?.needsDisplay = true
            }
        }.resume()
    }

    override func draw(_ dirtyRect: NSRect) {
        panel()
        guard let price else { twoLine(sym, "loading…"); return }
        let up = (history.first ?? price) <= price
        let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = cur; f.maximumFractionDigits = price > 100 ? 0 : 2
        twoLine(f.string(from: NSNumber(value: price)) ?? "\(price)", sym, width: 70)
        if history.count > 1, let lo = history.min(), let hi = history.max() {
            let norm = history.map { hi > lo ? ($0 - lo) / (hi - lo) : 0.5 }
            Sparkline.line(norm, in: NSRect(x: bounds.width - 40, y: 6, width: 34, height: 18), color: up ? Theme.green : Theme.red, maxValue: 1, fill: false)
        }
    }
}
