import Foundation

/// One live Claude Code session, read from ~/.claude/sessions/<pid>.json
struct ClaudeSession {
    let pid: Int32
    let sessionId: String
    let name: String
    let cwd: String
    let status: String
    let statusUpdatedAt: Date
    let entrypoint: String

    var displayName: String {
        if !name.isEmpty { return name }
        let base = (cwd as NSString).lastPathComponent
        return base.isEmpty ? "Claude" : base
    }
}

/// Watches every Claude Code session on this Mac (CLI + desktop app) and the events
/// our hook script writes, and boils them down to one "what is Claude doing" summary.
final class ClaudeMonitor {
    enum Kind { case idle, working, done, attention }

    struct DoneEvent { let pid: Int32; let name: String; let duration: TimeInterval; let at: Date }
    struct Attention { let message: String; let at: Date }

    struct Summary {
        var kind: Kind
        var title: String
        var subtitle: String
        var focusPid: Int32?
        var celebrate = false
        var sleepy = false
        var workingCount = 0
    }

    struct Limits {
        var fiveHour: Double?      // 0...100
        var fiveHourReset: Date?
        var sevenDay: Double?
        var sevenDayReset: Date?
        var updated: Date
    }

    private(set) var sessions: [Int32: ClaudeSession] = [:]
    private var activeSince: [Int32: Date] = [:]
    private(set) var lastDone: DoneEvent?
    private(set) var lastFinishedAt: Date?
    private(set) var attention: [String: Attention] = [:]
    private(set) var lastActivity = Date()
    private var realLimits: Limits?
    var limits: Limits? {
        if Clock.isDemo {
            return Limits(fiveHour: 37, fiveHourReset: Date().addingTimeInterval(2 * 3600 + 840),
                          sevenDay: 58, sevenDayReset: Date().addingTimeInterval(3 * 86_400), updated: Date())
        }
        return realLimits
    }
    private(set) var doneToday = 0
    private var doneDay = Calendar.current.startOfDay(for: Date())
    private var initialized = false

    var onDone: ((DoneEvent) -> Void)?
    var onAttention: (() -> Void)?

    private let home = FileManager.default.homeDirectoryForCurrentUser.path
    private var sessionsDir: String { home + "/.claude/sessions" }
    private var eventsPath: String { home + "/.claudebar/events.jsonl" }
    private var statuslinePath: String { home + "/.claudebar/statusline.json" }
    private var eventsOffset: UInt64 = 0
    private var limitsMtime: Date?

    init() {
        // Only react to events that happen after launch.
        let attrs = try? FileManager.default.attributesOfItem(atPath: eventsPath)
        eventsOffset = (attrs?[.size] as? NSNumber)?.uint64Value ?? 0
    }

    func poll() {
        pollSessions()
        pollEvents()
        pollLimits()
        let today = Calendar.current.startOfDay(for: Date())
        if today != doneDay { doneDay = today; doneToday = 0 }
    }

    // MARK: Sessions

    private func isAttentionStatus(_ s: String) -> Bool {
        let l = s.lowercased()
        return l.contains("wait") || l.contains("permission") || l.contains("approv") || l.contains("input") || l.contains("block")
    }

    private func isActive(_ s: String) -> Bool { s.lowercased() != "idle" }

    private func pollSessions() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: sessionsDir) else { return }
        var seen = Set<Int32>()
        var newest = Date.distantPast
        for f in files where f.hasSuffix(".json") {
            guard let data = fm.contents(atPath: sessionsDir + "/" + f),
                  let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let pidNum = j["pid"] as? NSNumber else { continue }
            let pid = pidNum.int32Value
            guard kill(pid, 0) == 0 || errno == EPERM else { continue }   // stale file, process gone

            let status = (j["status"] as? String) ?? "idle"
            let updated = (j["statusUpdatedAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? Date()
            let s = ClaudeSession(pid: pid,
                                  sessionId: j["sessionId"] as? String ?? "",
                                  name: j["name"] as? String ?? "",
                                  cwd: j["cwd"] as? String ?? "",
                                  status: status,
                                  statusUpdatedAt: updated,
                                  entrypoint: j["entrypoint"] as? String ?? "")
            seen.insert(pid)

            let prev = sessions[pid]
            let wasActive = prev.map { isActive($0.status) } ?? false
            let nowActive = isActive(status)

            if nowActive && !wasActive {
                activeSince[pid] = min(updated, Date())
                if initialized { lastActivity = Date() }
            }
            if initialized, wasActive, !nowActive, let prev {
                let start = activeSince[pid] ?? prev.statusUpdatedAt
                let ev = DoneEvent(pid: pid, name: s.displayName, duration: Date().timeIntervalSince(start), at: Date())
                lastDone = ev
                lastFinishedAt = ev.at
                lastActivity = ev.at
                doneToday += 1
                attention[s.sessionId] = nil
                onDone?(ev)
            }
            if !nowActive { activeSince[pid] = nil }

            let wasAttention = prev.map { isAttentionStatus($0.status) } ?? false
            if isAttentionStatus(status), !wasAttention, attention[s.sessionId] == nil {
                attention[s.sessionId] = Attention(message: "Waiting for your input", at: Date())
                onAttention?()
            } else if !isAttentionStatus(status), prev.map({ isAttentionStatus($0.status) }) == true {
                attention[s.sessionId] = nil
            }

            if !initialized {
                if !nowActive { lastFinishedAt = max(lastFinishedAt ?? .distantPast, updated) }
                newest = max(newest, nowActive ? Date() : updated)
            }
            sessions[pid] = s
        }
        for pid in sessions.keys where !seen.contains(pid) {
            if let sid = sessions[pid]?.sessionId { attention[sid] = nil }
            sessions[pid] = nil
            activeSince[pid] = nil
        }
        if !initialized, newest > .distantPast { lastActivity = newest }
        // Forget attention flags that are very old (missed the "cleared" event).
        attention = attention.filter { Date().timeIntervalSince($0.value.at) < 30 * 60 }
        initialized = true
    }

    // MARK: Hook events (~/.claudebar/events.jsonl, written by hook.sh)

    private func pollEvents() {
        guard let h = FileHandle(forReadingAtPath: eventsPath) else { return }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        if size < eventsOffset { eventsOffset = 0 }
        guard size > eventsOffset else { return }
        try? h.seek(toOffset: eventsOffset)
        guard let data = try? h.read(upToCount: Int(size - eventsOffset)),
              let lastNL = data.lastIndex(of: 0x0A) else { return }
        let chunk = data[data.startIndex...lastNL]
        eventsOffset += UInt64(chunk.count)

        for line in chunk.split(separator: 0x0A) {
            guard let j = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let ev = j["event"] as? String else { continue }
            let sid = j["sid"] as? String ?? ""
            switch ev {
            case "Notification":
                let type = (j["ntype"] as? String ?? "").lowercased()
                let msg = j["msg"] as? String ?? ""
                let lower = msg.lowercased()
                let needsUser = type.contains("permission") || type.contains("elicitation")
                    || lower.contains("permission") || lower.contains("approv") || lower.contains("needs your")
                if needsUser {
                    attention[sid] = Attention(message: msg.isEmpty ? "Waiting for your OK" : msg, at: Date())
                    lastActivity = Date()
                    onAttention?()
                }
            case "UserPromptSubmit":
                attention[sid] = nil
                lastActivity = Date()
            default: // PostToolUse, Stop, … → whatever was pending got answered
                attention[sid] = nil
            }
        }

        // Keep the event log tiny.
        if eventsOffset > 256 * 1024, eventsOffset == size {
            try? Data().write(to: URL(fileURLWithPath: eventsPath))
            eventsOffset = 0
        }
    }

    // MARK: Plan limits (captured from Claude Code's statusline feed)

    private func pollLimits() {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: statuslinePath),
              let mtime = attrs[.modificationDate] as? Date else { return }
        if mtime == limitsMtime { return }
        limitsMtime = mtime
        guard let data = FileManager.default.contents(atPath: statuslinePath),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rl = j["rate_limits"] as? [String: Any] else { return }

        func window(_ key: String) -> (Double?, Date?) {
            guard let w = rl[key] as? [String: Any] else { return (nil, nil) }
            let pct = (w["used_percentage"] as? NSNumber)?.doubleValue
            var reset: Date?
            if let n = w["resets_at"] as? NSNumber {
                let v = n.doubleValue
                reset = Date(timeIntervalSince1970: v > 1e12 ? v / 1000 : v)
            } else if let s = w["resets_at"] as? String {
                reset = ISO8601DateFormatter().date(from: s)
            }
            return (pct, reset)
        }
        let five = window("five_hour"), seven = window("seven_day")
        realLimits = Limits(fiveHour: five.0, fiveHourReset: five.1, sevenDay: seven.0, sevenDayReset: seven.1, updated: mtime)
    }

    // MARK: Summary

    /// Scripted 9-second loop used for README previews: working → done → needs you.
    static func demoSummary(_ t: Double) -> Summary {
        let c = t.truncatingRemainder(dividingBy: 9)
        if c < 3.5 {
            return Summary(kind: .working, title: "Refactor auth flow", subtitle: "working · \(Fmt.clock(83 + c)) · +1 more", workingCount: 2)
        } else if c < 6.5 {
            return Summary(kind: .done, title: "Done · Refactor auth flow", subtitle: "finished in 1m 27s · tap to open",
                           celebrate: c < 5.5, workingCount: 1)
        }
        return Summary(kind: .attention, title: "Needs you · Deploy script",
                       subtitle: "Claude needs your permission to use Bash", workingCount: 1)
    }

    /// Per-session states for the dots widget: (name, kind).
    var sessionStates: [(String, Kind)] {
        if Clock.isDemo {
            let c = Clock.t().truncatingRemainder(dividingBy: 9)
            return [("a", c < 3.5 ? .working : (c < 6.5 ? .done : .attention)), ("b", .working), ("c", .idle), ("d", .idle)]
        }
        let now = Date()
        return sessions.values.sorted { $0.pid < $1.pid }.map { s in
            if attention[s.sessionId] != nil { return (s.displayName, .attention) }
            if isActive(s.status) { return (s.displayName, .working) }
            if let d = lastDone, d.pid == s.pid, now.timeIntervalSince(d.at) < 120 { return (s.displayName, .done) }
            return (s.displayName, .idle)
        }
    }

    var focusSession: ClaudeSession? {
        let s = summary(now: Date())
        return s.focusPid.flatMap { sessions[$0] }
    }

    func summary(now: Date) -> Summary {
        if Clock.isDemo { return Demo.summary?(Clock.t()) ?? Self.demoSummary(Clock.t()) }
        let live = Array(sessions.values)
        let active = live.filter { isActive($0.status) }
            .sorted { (activeSince[$0.pid] ?? $0.statusUpdatedAt) > (activeSince[$1.pid] ?? $1.statusUpdatedAt) }

        if let (sid, a) = attention.max(by: { $0.value.at < $1.value.at }) {
            let s = live.first { $0.sessionId == sid }
            return Summary(kind: .attention,
                           title: "Needs you · " + (s?.displayName ?? "Claude"),
                           subtitle: a.message + " · tap to open",
                           focusPid: s?.pid,
                           workingCount: active.count)
        }

        if let d = lastDone {
            let age = now.timeIntervalSince(d.at)
            if age < (active.isEmpty ? 120 : 6) {
                var sub = "finished in \(Fmt.duration(d.duration))"
                if !active.isEmpty { sub += " · \(active.count) still working" } else { sub += " · tap to open" }
                return Summary(kind: .done, title: "Done · \(d.name)", subtitle: sub,
                               focusPid: d.pid, celebrate: age < 5, workingCount: active.count)
            }
        }

        if let top = active.first {
            let elapsed = now.timeIntervalSince(activeSince[top.pid] ?? top.statusUpdatedAt)
            var sub = "working · \(Fmt.clock(elapsed))"
            if active.count > 1 { sub += " · +\(active.count - 1) more" }
            return Summary(kind: .working, title: top.displayName, subtitle: sub,
                           focusPid: top.pid, workingCount: active.count)
        }

        let n = live.count
        var sub = n == 0 ? "no open sessions" : "\(n) session\(n == 1 ? "" : "s") open"
        if doneToday > 0 { sub += " · \(doneToday) done today" }
        else if let f = lastFinishedAt { sub += " · last reply \(Fmt.ago(now.timeIntervalSince(f)))" }
        let hour = Calendar.current.component(.hour, from: now)
        let sleepy = now.timeIntervalSince(lastActivity) > 20 * 60 || (1...5).contains(hour)
        return Summary(kind: .idle,
                       title: n == 0 ? "Claude is resting" : (sleepy ? "Claude is napping" : "Ready when you are"),
                       subtitle: sub,
                       focusPid: live.max(by: { $0.statusUpdatedAt < $1.statusUpdatedAt })?.pid,
                       sleepy: sleepy)
    }
}
