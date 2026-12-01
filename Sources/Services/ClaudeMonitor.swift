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
        pollActivity()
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

    // MARK: What each session is doing (read from the tail of its transcript)

    /// The task (your last prompt) and the live "what's happening" line Claude shows in grey while it works.
    struct Activity {
        var task = ""
        var now = ""
        var at = Date.distantPast
        var thinking = false
    }
    private(set) var activity: [String: Activity] = [:]          // by sessionId
    private var transcriptFor: [String: String] = [:]
    private var transcriptSize: [String: UInt64] = [:]
    private var lastActivityPoll = 0.0
    /// Show "Editing Foo.swift" after the timer in the Claude status (Customize… → Claude).
    var showActivity = true
    /// Panels set this while they're on screen; then every second, otherwise every 4 s (busy sessions only).
    var wantActivityUntil = 0.0

    private func transcriptPath(_ s: ClaudeSession) -> String? {
        if let p = transcriptFor[s.sessionId] { return p }
        guard !s.sessionId.isEmpty else { return nil }
        let projects = home + "/.claude/projects/"
        let slug = String(s.cwd.map { $0.isLetter || $0.isNumber ? $0 : "-" })
        var p = projects + slug + "/" + s.sessionId + ".jsonl"
        if !FileManager.default.fileExists(atPath: p) {
            // Folder names are mangled differently in some versions: look for the session file itself.
            let dirs = (try? FileManager.default.contentsOfDirectory(atPath: projects)) ?? []
            guard let d = dirs.first(where: { FileManager.default.fileExists(atPath: projects + $0 + "/" + s.sessionId + ".jsonl") }) else { return nil }
            p = projects + d + "/" + s.sessionId + ".jsonl"
        }
        transcriptFor[s.sessionId] = p
        return p
    }

    private func pollActivity() {
        let t = Clock.t()
        let wanted = t < wantActivityUntil
        guard t - lastActivityPoll >= (wanted ? 0.9 : 3.9) else { return }
        lastActivityPoll = t
        for s in sessions.values where wanted || isActive(s.status) || activity[s.sessionId] == nil {
            guard let path = transcriptPath(s),
                  let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber else { continue }
            let sz = size.uint64Value
            if transcriptSize[s.sessionId] == sz { continue }
            transcriptSize[s.sessionId] = sz
            if let a = Self.readActivity(path: path, size: sz, previous: activity[s.sessionId]) { activity[s.sessionId] = a }
        }
        let live = Set(sessions.values.map(\.sessionId))
        activity = activity.filter { live.contains($0.key) }
        transcriptSize = transcriptSize.filter { live.contains($0.key) }
    }

    /// Reads the last 96 KB (more if needed, up to 1 MB) and finds your last prompt and Claude's latest step.
    static func readActivity(path: String, size: UInt64, previous: Activity?) -> Activity? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        var a = previous ?? Activity()
        var gotNow = false, gotTask = false
        var span: UInt64 = 96 * 1024
        while true {
            let start = size > span ? size - span : 0
            try? h.seek(toOffset: start)
            guard let data = try? h.read(upToCount: Int(size - start)) else { return nil }
            var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
            if start > 0, !lines.isEmpty { lines.removeFirst() }      // partial line
            for line in lines.reversed() where line.count < 400_000 {
                if gotNow && gotTask { break }
                let isAssistant = !gotNow && line.range(of: Data("\"type\":\"assistant\"".utf8)) != nil
                let isUser = !gotNow && line.range(of: Data("\"type\":\"user\"".utf8)) != nil
                let isPrompt = !gotTask && line.range(of: Data("\"type\":\"last-prompt\"".utf8)) != nil
                guard isAssistant || isUser || isPrompt,
                      let j = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
                let type = j["type"] as? String
                if type == "last-prompt", !gotTask, let p = j["lastPrompt"] as? String {
                    a.task = oneLine(p, max: 140); gotTask = true
                } else if type == "user", !gotNow, (j["isSidechain"] as? Bool) != true, j["isMeta"] as? Bool != true {
                    // newest is your message or a tool's result: Claude is thinking about it (like its "✻ Thinking…")
                    gotNow = true
                    a.now = "Thinking…"; a.thinking = true
                    if let ts = j["timestamp"] as? String { a.at = ISO8601DateFormatter.withFractions.date(from: ts) ?? Date() }
                } else if type == "assistant", !gotNow, (j["isSidechain"] as? Bool) != true,
                          let m = j["message"] as? [String: Any], let content = m["content"] as? [[String: Any]], let b = content.last {
                    gotNow = true
                    a.thinking = false
                    switch b["type"] as? String {
                    case "tool_use": a.now = describe(tool: b["name"] as? String ?? "", input: b["input"] as? [String: Any] ?? [:])
                    case "thinking", "redacted_thinking": a.now = "Thinking…"; a.thinking = true
                    case "text": a.now = oneLine(b["text"] as? String ?? "", max: 160)
                    default: gotNow = false
                    }
                    if let ts = j["timestamp"] as? String { a.at = ISO8601DateFormatter.withFractions.date(from: ts) ?? Date() }
                }
            }
            if (gotNow && gotTask) || start == 0 || span >= 1024 * 1024 { break }
            span *= 4
        }
        return a
    }

    static func oneLine(_ s: String, max: Int) -> String {
        var t = s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
        t = t.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        while t.contains("  ") { t = t.replacingOccurrences(of: "  ", with: " ") }
        t = t.trimmingCharacters(in: .whitespaces)
        return t.count > max ? String(t.prefix(max - 1)) + "…" : t
    }

    /// The grey status line, like Claude's own: "Editing Widget.swift", "Running: build the app".
    static func describe(tool: String, input: [String: Any]) -> String {
        func str(_ k: String) -> String { input[k] as? String ?? "" }
        func file(_ k: String) -> String { (str(k) as NSString).lastPathComponent }
        switch tool {
        case "Bash":
            let d = str("description")
            if !d.isEmpty { return oneLine(d, max: 80) }
            // no description: skip "cd somewhere &&" and show the command that matters, with ~ for your home folder
            let parts = str("command").components(separatedBy: CharacterSet(charactersIn: ";&|\n"))
                .map { part -> String in
                    // drop leading VAR=value assignments ("D=/tmp/x; ls $D" → "ls $D")
                    var words = part.trimmingCharacters(in: .whitespaces).split(separator: " ", omittingEmptySubsequences: true)
                    while let w = words.first, let eq = w.firstIndex(of: "="), w[..<eq].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), !w[..<eq].isEmpty { words.removeFirst() }
                    return words.joined(separator: " ")
                }
                .filter { !$0.isEmpty && !$0.hasPrefix("cd ") && $0 != "cd" }
            let cmd = (parts.first ?? str("command")).replacingOccurrences(of: NSHomeDirectory(), with: "~")
            return "Running " + oneLine(cmd, max: 60)
        case "Read": return "Reading " + file("file_path")
        case "Edit", "MultiEdit": return "Editing " + file("file_path")
        case "Write": return "Writing " + file("file_path")
        case "NotebookEdit": return "Editing " + file("notebook_path")
        case "Grep": return "Searching for " + oneLine(str("pattern"), max: 40)
        case "Glob": return "Finding files " + oneLine(str("pattern"), max: 40)
        case "WebSearch": return "Searching the web: " + oneLine(str("query"), max: 50)
        case "WebFetch": return "Reading " + (URL(string: str("url"))?.host ?? "a web page")
        case "Agent", "Task": return "Agent: " + oneLine(str("description"), max: 60)
        case "TodoWrite": return "Updating the to-do list"
        case "AskUserQuestion": return "Asking you a question"
        case "ExitPlanMode": return "Showing you the plan"
        case "Skill": return "Using the " + str("skill") + " skill"
        default:
            if tool.hasPrefix("mcp__") {
                let parts = tool.components(separatedBy: "__")
                let name = (parts.last ?? tool).replacingOccurrences(of: "_", with: " ")
                if name == "update plan" { return "Updating the plan" }
                if name == "wrap up" { return "Wrapping up" }
                return "Using " + name
            }
            return "Using " + tool
        }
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

    /// One card in the Claude panel.
    struct Row {
        let pid: Int32
        let project: String       // folder name
        let name: String          // session title
        let kind: Kind
        let task: String          // your last prompt
        let now: String           // what Claude is doing right now (or its last reply)
        let since: Date           // working since / idle since
        let entrypoint: String
    }

    /// Every open session, the ones that need you first, then working, just finished, idle.
    var rows: [Row] {
        if Clock.isDemo { return Self.demoRows(Clock.t()) }
        let now = Date()
        func rank(_ k: Kind) -> Int { switch k { case .attention: return 0; case .working: return 1; case .done: return 2; case .idle: return 3 } }
        return sessions.values.map { s -> Row in
            var k: Kind = .idle
            if attention[s.sessionId] != nil { k = .attention }
            else if isActive(s.status) { k = .working }
            else if let d = lastDone, d.pid == s.pid, now.timeIntervalSince(d.at) < 120 { k = .done }
            let a = activity[s.sessionId]
            var line = a?.now ?? ""
            if k != .working, a?.thinking == true { line = "" }    // stopped mid-thought: show what you asked instead
            if k == .attention, let m = attention[s.sessionId]?.message { line = m }
            let since = k == .working ? (activeSince[s.pid] ?? s.statusUpdatedAt) : s.statusUpdatedAt
            let project = (s.cwd as NSString).lastPathComponent
            return Row(pid: s.pid, project: project.isEmpty ? "Claude" : project, name: s.name, kind: k,
                       task: a?.task ?? "", now: line, since: since, entrypoint: s.entrypoint)
        }.sorted { rank($0.kind) != rank($1.kind) ? rank($0.kind) < rank($1.kind) : $0.since > $1.since }
    }

    static func demoRows(_ t: Double) -> [Row] {
        let now = Date()
        return [
            Row(pid: 1, project: "webapp", name: "Refactor auth flow", kind: .working, task: "move login to the new session API and keep tests green",
                now: ["Reading auth/session.ts", "Editing auth/login.ts", "Running the test suite", "Thinking…"][Int(t / 2.2) % 4],
                since: now.addingTimeInterval(-83 - t), entrypoint: "cli"),
            Row(pid: 2, project: "deploy-tools", name: "Deploy script", kind: .attention, task: "ship v2 to staging",
                now: "Claude needs your permission to use Bash", since: now.addingTimeInterval(-40), entrypoint: "cli"),
            Row(pid: 3, project: "docs", name: "Write the README", kind: .working, task: "update the install section",
                now: "Writing README.md", since: now.addingTimeInterval(-25 - t), entrypoint: "claude-desktop"),
            Row(pid: 4, project: "ml-notebook", name: "Clean the dataset", kind: .idle, task: "drop rows with missing labels",
                now: "Done: removed 312 rows and saved clean.csv.", since: now.addingTimeInterval(-900), entrypoint: "cli"),
        ]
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
            var sub = (active.count > 1 ? "\(active.count) working · " : "working · ") + Fmt.clock(elapsed)
            if showActivity, let a = activity[top.sessionId], !a.now.isEmpty, a.at > (activeSince[top.pid] ?? .distantPast).addingTimeInterval(-5) {
                sub += " · " + a.now
            }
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

extension ISO8601DateFormatter {
    static let withFractions: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
}
