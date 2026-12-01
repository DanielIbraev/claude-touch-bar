import Foundation

/// Tallies Claude Code token usage from the local transcripts in ~/.claude/projects.
/// Reads incrementally (remembers byte offsets per file) and caches hourly buckets on disk,
/// so only the very first scan is slow.
final class UsageMonitor {
    struct Bucket: Codable { var tokens: Int64 = 0; var prompts: Int = 0 }

    struct Hit: Codable, Hashable { var at: Double; var resetsAt: Double; var kind: String }

    private struct Cache: Codable {
        var version = 2
        var offsets: [String: UInt64] = [:]
        var hours: [String: Bucket] = [:]       // key = hours since 1970 (UTC)
        var minutes: [String: Double] = [:]     // key = minutes since 1970 → cost-weighted tokens (for plan windows)
        var hits: [Hit] = []                    // "usage limit reached" moments (calibrate the plan %)
        var budget5: Double?                    // cost-weighted tokens that fill a 5-hour window (learned from the Claude app's exact %)
        var budget7: Double?                    // …and the whole week (learned from the Claude app's weekly readings)
        var cal5: [Cal]?                        // past 5-hour readings from the Claude app, to learn budget5 from more than one
    }

    /// One exact 5-hour reading: at time `t` the window was `pct`% full after `used` weighted tokens of Claude Code.
    struct Cal: Codable { var t: Double; var pct: Double; var used: Double }

    /// One plan window (the 5-hour session or the week).
    struct Window {
        var pct: Double?          // nil = not enough history to estimate
        var approx = true         // false when it came straight from Claude Code
        var tokens: Double = 0
        var reset: Date?
        var active = false
        var seen: Date?           // when the exact number was read (Claude app / Claude Code)
        var source = ""           // "Claude app", "Claude Code", "estimate"
    }

    struct Snapshot {
        var ready = false
        var today = Bucket()
        var last5h = Bucket()
        var week = Bucket()
        var todayHours = [Int64](repeating: 0, count: 24)
        var last5hHours = [Int64](repeating: 0, count: 5)
        var weekDays = [Int64](repeating: 0, count: 7)
        var five = Window()
        var seven = Window()
    }

    private var realSnapshot = Snapshot()
    var snapshot: Snapshot { Clock.isDemo ? Self.demoSnapshot : realSnapshot }

    static let demoSnapshot: Snapshot = {
        var s = Snapshot()
        s.ready = true
        s.todayHours = [0, 0, 0, 0, 0, 0, 0, 0, 2, 5, 9, 7, 3, 6, 11, 14, 9, 0, 0, 0, 0, 0, 0, 0].map { Int64($0) * 420_000 }
        s.today = Bucket(tokens: s.todayHours.reduce(0, +), prompts: 46)
        s.last5hHours = [6, 11, 14, 9, 4].map { Int64($0) * 420_000 }
        s.last5h = Bucket(tokens: s.last5hHours.reduce(0, +), prompts: 19)
        s.weekDays = [18, 24, 9, 31, 27, 12, 30].map { Int64($0) * 1_000_000 }
        s.week = Bucket(tokens: s.weekDays.reduce(0, +), prompts: 312)
        s.five = Window(pct: 37, approx: false, tokens: 9e6, reset: Date().addingTimeInterval(2 * 3600 + 780), active: true)
        s.seven = Window(pct: 58, approx: false, tokens: 6e7, reset: Date().addingTimeInterval(3 * 86_400), active: true)
        return s
    }()
    var onUpdate: (() -> Void)?

    private let queue = DispatchQueue(label: "claudebar.usage", qos: .utility)
    private var cache = Cache()
    private var loaded = false
    private var running = false
    private var pending = false
    private var pendingFull = false
    private var waiters: [() -> Void] = []          // called when the running scan finishes
    private var pendingWaiters: [() -> Void] = []   // …when the queued one does
    private var sourceStamp = ""
    /// True while a full recount runs (the usage panel says so).
    private(set) var recounting = false
    private var seenIDs: [String: Set<String>] = [:]
    private let root: URL
    private let cacheURL: URL
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoPlain = ISO8601DateFormatter()

    /// "2026-12-01T14:36:10.629Z" → Date. Transcripts always use this exact UTC form, and Foundation's formatter was
    /// most of a full recount's time, so it's parsed by hand (the formatter remains the fallback for anything else).
    private func parseDate(_ s: String) -> Date? {
        var u = Array(s.utf8)
        if u.count >= 20, u[4] == 45, u[7] == 45, u[10] == 84, u[13] == 58, u[16] == 58, u.last == 90 {
            func n(_ a: Int, _ len: Int) -> Int? {
                var v = 0
                for i in a..<a + len { let c = Int(u[i]) - 48; guard (0...9).contains(c) else { return nil }; v = v * 10 + c }
                return v
            }
            if let y = n(0, 4), let mo = n(5, 2), let d = n(8, 2), let h = n(11, 2), let mi = n(14, 2), let sec = n(17, 2),
               (1...12).contains(mo), (1...31).contains(d) {
                var frac = 0.0
                if u.count > 20, u[19] == 46 {
                    var scale = 0.1
                    for c in u[20..<(u.count - 1)] { let k = Int(c) - 48; guard (0...9).contains(k) else { break }; frac += Double(k) * scale; scale /= 10 }
                } else if u.count != 20 { u = [] }
                if !u.isEmpty {
                    // days since 1970-01-01 (Howard Hinnant's days_from_civil)
                    let yy = mo <= 2 ? y - 1 : y
                    let era = (yy >= 0 ? yy : yy - 399) / 400
                    let yoe = yy - era * 400
                    let doy = (153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5 + d - 1
                    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
                    let days = era * 146_097 + doe - 719_468
                    return Date(timeIntervalSince1970: Double(days * 86_400 + h * 3600 + mi * 60 + sec) + frac)
                }
            }
        }
        return iso.date(from: s) ?? isoPlain.date(from: s)
    }

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        root = home.appendingPathComponent(".claude/projects")
        cacheURL = home.appendingPathComponent(".claudebar/usage-cache.json")
    }

    /// Re-reads anything new. `full` throws away the token tally and counts every transcript again from scratch
    /// ("Recount Claude Usage"). A request that arrives mid-scan runs right after it instead of being dropped.
    func refresh(full: Bool = false, then done: (() -> Void)? = nil) {
        guard !running else {
            pending = true; pendingFull = pendingFull || full
            if let done { pendingWaiters.append(done) }
            return
        }
        if let done { waiters.append(done) }
        running = true
        recounting = full
        queue.async { [self] in
            if !loaded { load(); loaded = true }
            if full {
                let keep = cache
                cache = Cache()
                cache.budget5 = keep.budget5; cache.budget7 = keep.budget7; cache.cal5 = keep.cal5
                seenIDs = [:]
            }
            scan()
            let snap = makeSnapshot()
            save()
            DispatchQueue.main.async {
                self.realSnapshot = snap
                self.running = false
                self.recounting = false
                let w = self.waiters; self.waiters = []
                self.onUpdate?()
                w.forEach { $0() }
                if self.pending {
                    let f = self.pendingFull, pw = self.pendingWaiters
                    self.pending = false; self.pendingFull = false; self.pendingWaiters = []
                    self.refresh(full: f) { pw.forEach { $0() } }
                }
            }
        }
    }

    /// Cheap check (a few file stats) for a new reading from the Claude app; refreshes right away when there is one,
    /// so an exact number shows up within seconds instead of at the next 45-second scan.
    func checkSources() {
        guard !Clock.isDemo, loaded, !running else { return }
        queue.async { [self] in
            let s = ClaudeAppUsage.stamp()
            guard s != sourceStamp else { return }
            let first = sourceStamp.isEmpty
            sourceStamp = s
            if !first { DispatchQueue.main.async { self.refresh() } }
        }
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: cacheURL),
              let c = try? JSONDecoder().decode(Cache.self, from: data), c.version == 2 else { return }
        cache = c
    }

    private func save() {
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: cacheURL, options: .atomic) }
    }

    // MARK: Scanning

    private func scan() {
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-32 * 86_400)   // a month of history calibrates the plan estimate
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return }

        var alive = Set<String>()
        for case let url as URL in en where url.pathExtension == "jsonl" {
            guard let rv = try? url.resourceValues(forKeys: Set(keys)),
                  let mod = rv.contentModificationDate, mod > cutoff,
                  let size = rv.fileSize.map(UInt64.init) else { continue }
            let path = url.path
            alive.insert(path)
            var off = cache.offsets[path] ?? 0
            if size < off { off = 0 }
            if size == off { continue }
            cache.offsets[path] = process(url: url, from: off, to: size, path: path)
        }
        cache.offsets = cache.offsets.filter { alive.contains($0.key) }
        seenIDs = seenIDs.filter { alive.contains($0.key) }
        let minHour = Int(Date().timeIntervalSince1970 / 3600) - 9 * 24
        cache.hours = cache.hours.filter { (Int($0.key) ?? 0) >= minHour }
        let minMinute = Int(Date().timeIntervalSince1970 / 60) - 33 * 1440
        cache.minutes = cache.minutes.filter { (Int($0.key) ?? 0) >= minMinute }
        cache.hits = Array(Set(cache.hits)).filter { $0.at > Date().timeIntervalSince1970 - 40 * 86_400 }.sorted { $0.at < $1.at }
    }

    /// Reads complete lines between `start` and `end`; returns the offset just past the last full line.
    private func process(url: URL, from start: UInt64, to end: UInt64, path: String) -> UInt64 {
        guard let h = try? FileHandle(forReadingFrom: url) else { return start }
        defer { try? h.close() }
        do { try h.seek(toOffset: start) } catch { return start }

        var ids = seenIDs[path] ?? []
        var readPos = start
        var consumed = start
        var carry = Data()
        let chunk = 8 << 20

        while readPos < end {
            let want = Int(min(UInt64(chunk), end - readPos))
            guard let d = try? h.read(upToCount: want), !d.isEmpty else { break }
            readPos += UInt64(d.count)
            carry.append(d)

            var lineStart = 0
            carry.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                guard let base = raw.baseAddress else { return }
                let n = raw.count
                while lineStart < n,
                      let hit = memchr(base + lineStart, 0x0A, n - lineStart) {
                    let nl = base.distance(to: UnsafeRawPointer(hit))
                    if nl > lineStart { autoreleasepool {
                        handle(UnsafeRawBufferPointer(start: base + lineStart, count: nl - lineStart), ids: &ids)
                    } }
                    lineStart = nl + 1
                }
            }
            consumed += UInt64(lineStart)
            carry = lineStart < carry.count ? carry.subdata(in: lineStart..<carry.count) : Data()
        }
        if ids.count > 20_000 { ids.removeAll() }
        seenIDs[path] = ids
        return consumed
    }

    private static let patUsage = Array("\"usage\"".utf8)
    private static let patAssistant = Array("\"type\":\"assistant\"".utf8)
    private static let patUser = Array("\"type\":\"user\"".utf8)
    private static let patToolResult = Array("\"tool_result\"".utf8)
    private static let patLimit = Array("\"rateLimitType\"".utf8)

    private static let patMsgID = Array("\"id\":\"msg_".utf8)
    private static let patRequestID = Array("\"requestId\":\"".utf8)

    /// The string right after the first `pat` in the line, up to the closing quote (short ids only).
    private func value(after pat: [UInt8], in line: UnsafeRawBufferPointer) -> String? {
        guard let base = line.baseAddress,
              let hit = pat.withUnsafeBytes({ p in memmem(base, line.count, p.baseAddress, p.count) }) else { return nil }
        let start = base.distance(to: UnsafeRawPointer(hit)) + pat.count
        let end = min(line.count, start + 128)
        guard start < end, let q = memchr(base + start, 0x22, end - start) else { return nil }
        let len = base.distance(to: UnsafeRawPointer(q)) - start
        return String(decoding: UnsafeRawBufferPointer(start: base + start, count: len), as: UTF8.self)
    }

    private func contains(_ line: UnsafeRawBufferPointer, _ pat: [UInt8]) -> Bool {
        pat.withUnsafeBytes { p in memmem(line.baseAddress, line.count, p.baseAddress, p.count) != nil }
    }

    private func handle(_ line: UnsafeRawBufferPointer, ids: inout Set<String>) {
        // Tool output (file contents, command logs…) is most of a transcript's bytes and never carries token counts.
        // Its marker sits near the start of the line, so look there and skip the rest unread.
        if line.count > 4096, contains(UnsafeRawBufferPointer(rebasing: line[0..<1024]), Self.patToolResult) { return }
        if contains(line, Self.patLimit) { recordLimitHit(Data(bytes: line.baseAddress!, count: line.count)) }
        let isAssistant = contains(line, Self.patAssistant) && contains(line, Self.patUsage)
        let isPrompt = !isAssistant && line.count < 200_000 && contains(line, Self.patUser) && !contains(line, Self.patToolResult)
        guard isAssistant || isPrompt else { return }
        // Claude Code writes one line per content block of a reply, all with the same ids and usage: skip repeats
        // before paying for a JSON parse (the key below matches the one built from the parsed message).
        if isAssistant, let mid = value(after: Self.patMsgID, in: line), let rid = value(after: Self.patRequestID, in: line),
           ids.contains("msg_" + mid + ":" + rid) { return }

        let data = Data(bytes: line.baseAddress!, count: line.count)
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ts = j["timestamp"] as? String,
              let date = parseDate(ts) else { return }
        let hourKey = String(Int(date.timeIntervalSince1970 / 3600))

        if isAssistant {
            guard (j["type"] as? String) == "assistant",
                  let msg = j["message"] as? [String: Any],
                  let u = msg["usage"] as? [String: Any] else { return }
            let id = (msg["id"] as? String ?? "") + ":" + (j["requestId"] as? String ?? "")
            if id != ":" {
                if ids.contains(id) { return }
                ids.insert(id)
            }
            func n(_ k: String) -> Int64 { (u[k] as? NSNumber)?.int64Value ?? 0 }
            let total = n("input_tokens") + n("output_tokens") + n("cache_creation_input_tokens") + n("cache_read_input_tokens")
            if total > 0 { cache.hours[hourKey, default: Bucket()].tokens += total }
            // Plan limits track compute, not raw tokens: weight roughly like API pricing.
            let weighted = Double(n("input_tokens")) + 1.25 * Double(n("cache_creation_input_tokens"))
                + 0.1 * Double(n("cache_read_input_tokens")) + 5 * Double(n("output_tokens"))
            if weighted > 0 { cache.minutes[String(Int(date.timeIntervalSince1970 / 60)), default: 0] += weighted }
        } else {
            guard (j["type"] as? String) == "user",
                  (j["isMeta"] as? Bool) != true,
                  (j["isSidechain"] as? Bool) != true,
                  (j["isCompactSummary"] as? Bool) != true,
                  let msg = j["message"] as? [String: Any] else { return }
            var texts: [String] = []
            if let c = msg["content"] as? String { texts = [c] }
            else if let arr = msg["content"] as? [[String: Any]] { texts = arr.compactMap { $0["text"] as? String } }
            let real = texts.contains { t in
                let s = t.trimmingCharacters(in: .whitespacesAndNewlines)
                return !s.isEmpty && !s.hasPrefix("<")
            }
            if real { cache.hours[hourKey, default: Bucket()].prompts += 1 }
        }
    }

    /// A "usage limit reached" line tells us exactly when the plan filled up (and when it resets).
    private func recordLimitHit(_ data: Data) {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ts = j["timestamp"] as? String, let at = parseDate(ts)?.timeIntervalSince1970 else { return }
        let info = ((j["apiErrorParams"] as? [String: Any])?["rate_limit_info"] as? [String: Any]) ?? (j["quotaLimits"] as? [String: Any])
        guard let i = info, (i["status"] as? String) == "rejected",
              let reset = (i["resetsAt"] as? NSNumber)?.doubleValue, let kind = i["rateLimitType"] as? String else { return }
        cache.hits.append(Hit(at: at, resetsAt: reset, kind: kind))
    }

    /// Works out the current 5-hour window and week.
    /// 5 hours: the exact % the Claude app last saw (it keeps it on disk), topped up with any Claude Code
    /// use since then. Weekly: the Claude app's last weekly reading plus Claude Code use since, scaled by how many
    /// tokens make up 1% of your week (learned from the app's past readings). Claude Code's statusline wins when fresher.
    private func planWindows(now: Date) -> (Window, Window) {
        let mins = cache.minutes.compactMap { k, v in Int(k).map { ($0, v) } }.sorted { $0.0 < $1.0 }
        func sum(_ a: Int, _ b: Int) -> Double { mins.reduce(0) { $1.0 >= a && $1.0 <= b ? $0 + $1.1 : $0 } }
        func median(_ xs: [Double]) -> Double? { let s = xs.filter { $0 > 0 }.sorted(); return s.isEmpty ? nil : s[s.count / 2] }
        let nowMin = Int(now.timeIntervalSince1970 / 60)
        let app = Clock.isDemo ? ClaudeAppUsage.State() : ClaudeAppUsage.read()
        let samples = Clock.isDemo ? [] : ClaudeAppUsage.history()

        // How many tokens make up your 5-hour window: every reading the Claude app took (its live one and its
        // history log) against the Claude Code use in that window. The median of the last 7 from the past 2 weeks;
        // one reading alone is noisy (chat use isn't in the transcripts), and full (100%) readings are capped.
        func windowStart(at t: Int) -> Int? {
            var end: Int?, start = 0
            for (m, _) in mins where m > t - 24 * 60 && m <= t { if end == nil || m >= end! { start = (m / 10) * 10; end = start + 300 } }
            if let e = end, t < e { return start }
            return nil
        }
        var hist: [(Double, Double)] = []
        if let first = mins.first?.0 {
            for s in samples {
                guard let p = s.five, p >= 5, p < 98 else { continue }
                let t = Int(s.t.timeIntervalSince1970 / 60)
                guard t >= first, let st = windowStart(at: t) else { continue }
                let used = sum(st, t)
                if used > 0 { hist.append((s.t.timeIntervalSince1970, used / (p / 100))) }
            }
        }
        func calibrate() {
            let cals = ((cache.cal5 ?? []).map { ($0.t, $0.used / ($0.pct / 100)) } + hist)
                .filter { $0.0 > now.timeIntervalSince1970 - 14 * 86_400 }.sorted { $0.0 < $1.0 }
            if let b = median(cals.suffix(7).map(\.1)) { cache.budget5 = b }
        }
        calibrate()

        var five = Window()
        if let a = app.five, a.resetsAt > now, a.resetsAt.timeIntervalSince(now) <= 5 * 3600 + 120 {
            let start = Int(a.resetsAt.timeIntervalSince1970 / 60) - 300
            let obs = Int(a.observedAt.timeIntervalSince1970 / 60)
            let before = sum(start, obs), after = sum(obs + 1, nowMin)
            // Remember each reading; the plan size is the median of the last few (one early reading alone is noisy).
            if before > 0, a.utilization >= 0.05, a.utilization < 0.98 {
                var cal = (cache.cal5 ?? []).filter { abs($0.t - a.observedAt.timeIntervalSince1970) > 1 }
                cal.append(Cal(t: a.observedAt.timeIntervalSince1970, pct: a.utilization * 100, used: before))
                cache.cal5 = Array(cal.sorted { $0.t < $1.t }.suffix(12))
                calibrate()
            }
            var pct = a.utilization * 100
            var extra = 0.0
            if after > 0, let b = cache.budget5, b > 0 { extra = after / b * 100 }
            pct += extra
            five = Window(pct: min(pct, 100), approx: extra >= 1, tokens: sum(start, nowMin), reset: a.resetsAt,
                          active: true, seen: a.observedAt, source: "Claude app")
        } else {
            // No fresh reading: the window starts with your first message (to the 10 minutes, like the Claude app's
            // own reset times) and resets 5 hours later. Chat use isn't in the transcripts, so it can start earlier.
            let start = windowStart(at: nowMin) ?? 0
            if start > 0 {
                five.active = true
                five.tokens = sum(start, nowMin)
                five.reset = Date(timeIntervalSince1970: Double(start + 300) * 60)
            }
            // Fill level from the plan size the Claude app taught us; else from recent limit hits.
            let recentHits = cache.hits.filter { $0.kind == "five_hour" && $0.at > now.timeIntervalSince1970 - 10 * 86_400 }
            let budget = cache.budget5 ?? median(recentHits.map { h in let r = Int(h.resetsAt / 60); return sum(r - 300, Int(h.at / 60)) })
            if let b = budget, b > 0 { five.pct = five.active ? min(five.tokens / b * 100, 100) : 0; five.source = "estimate" }
            // The Claude app's own log, if it checked during this window, beats the estimate.
            if five.active, let s = samples.last(where: { $0.five != nil }), let p = s.five,
               s.t.timeIntervalSince1970 >= Double(start) * 60, s.t <= now {
                let after = sum(Int(s.t.timeIntervalSince1970 / 60) + 1, nowMin)
                let extra = (budget ?? 0) > 0 ? after / budget! * 100 : 0
                five.pct = min(p + extra, 100); five.approx = extra >= 1; five.seen = s.t; five.source = "Claude app"
            }
        }

        // Week: resets at the same moment every week (the Claude app knows when).
        var seven = Window()
        let week = 7.0 * 86_400
        var anchor = app.weekReset?.timeIntervalSince1970
        if anchor == nil, let h = cache.hits.last(where: { $0.kind.hasPrefix("seven_day") }) { anchor = h.resetsAt }
        var weekStart = Double(nowMin - 7 * 1440) * 60
        if var r = anchor {
            while r < now.timeIntervalSince1970 { r += week }
            seven.reset = Date(timeIntervalSince1970: r)
            weekStart = r - week
        }
        seven.tokens = sum(Int(weekStart / 60), nowMin)
        seven.active = seven.tokens > 0

        // The weekly %: the Claude app logs what it saw each time it checks your plan. Those readings teach us how
        // many tokens make up 1% of *your* week (plans differ, and change), and the latest one this week is the
        // starting point; Claude Code use since then is added on top.
        if anchor != nil, let first = mins.first?.0 {
            var byWeek: [Int: [ClaudeAppUsage.Sample]] = [:]
            for s in samples where s.t.timeIntervalSince1970 < now.timeIntervalSince1970 {
                let k = Int(ceil((weekStart - s.t.timeIntervalSince1970) / week))   // 0 = this week, 1 = last week…
                if Int((weekStart - Double(k) * week) / 60) >= first { byWeek[k, default: []].append(s) }
            }
            for k in byWeek.keys.sorted() {
                let ss = byWeek[k]!.sorted { $0.t < $1.t }
                // A drop inside one "week" means the reset moved (or the plan changed) — don't learn from it.
                let wk = ss.compactMap(\.week)
                if zip(wk, wk.dropFirst()).contains(where: { $1 < $0 - 2 }) { continue }
                let ws = weekStart - Double(k) * week
                let ratios = ss.compactMap { s -> Double? in
                    guard let p = s.week, p >= 5 else { return nil }
                    let used = sum(Int(ws / 60), Int(s.t.timeIntervalSince1970 / 60))
                    return used > 0 ? used / (p / 100) : nil
                }
                if let m = median(ratios) { cache.budget7 = m; break }
            }
        }
        if cache.budget7 == nil, let h = cache.hits.last(where: { $0.kind == "seven_day" }), anchor != nil {
            var ws = weekStart
            while ws > h.at { ws -= week }
            let used = sum(Int(ws / 60), Int(h.at / 60))
            if used > 0 { cache.budget7 = used }                                  // hitting the limit = 100%
        }
        if let last = samples.last(where: { $0.week != nil && $0.t.timeIntervalSince1970 >= weekStart && $0.t <= now }), let p = last.week {
            let after = sum(Int(last.t.timeIntervalSince1970 / 60) + 1, nowMin)
            let extra = (cache.budget7 ?? 0) > 0 ? after / cache.budget7! * 100 : 0
            seven.pct = min(p + extra, 100); seven.approx = extra >= 1; seven.seen = last.t; seven.source = "Claude app"
            seven.active = true
        } else if let b = cache.budget7, b > 0, anchor != nil {
            seven.pct = min(seven.tokens / b * 100, 100); seven.source = "estimate"
        }
        let weekBlocked = cache.hits.contains { $0.kind.hasPrefix("seven_day") && $0.resetsAt > now.timeIntervalSince1970 }
        if seven.source == "estimate", let p = seven.pct, p >= 97, !weekBlocked { seven.pct = nil }
        // Sanity: an estimate that says "full" while you clearly aren't blocked is wrong; show usage instead.
        let blocked = cache.hits.contains { $0.kind == "five_hour" && $0.resetsAt > now.timeIntervalSince1970 }
        if five.source == "estimate", let p = five.pct, p >= 97, !blocked { five.pct = nil }
        return (five, seven)
    }

    // MARK: Snapshot

    private func makeSnapshot() -> Snapshot {
        var s = Snapshot()
        s.ready = true
        (s.five, s.seven) = planWindows(now: Date())
        let cal = Calendar.current
        let now = Date()
        let startToday = cal.startOfDay(for: now)
        let nowHour = Int(now.timeIntervalSince1970 / 3600)

        for (k, b) in cache.hours {
            guard let h = Int(k) else { continue }
            let date = Date(timeIntervalSince1970: Double(h) * 3600)
            let dayOffset = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: startToday).day ?? 99
            if dayOffset == 0 {
                s.today.tokens += b.tokens; s.today.prompts += b.prompts
                s.todayHours[cal.component(.hour, from: date)] += b.tokens
            }
            if (0...6).contains(dayOffset) {
                s.week.tokens += b.tokens; s.week.prompts += b.prompts
                s.weekDays[6 - dayOffset] += b.tokens
            }
            let back = nowHour - h
            if (0..<5).contains(back) {
                s.last5h.tokens += b.tokens; s.last5h.prompts += b.prompts
                s.last5hHours[4 - back] += b.tokens
            }
        }
        return s
    }
}
