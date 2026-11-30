import Foundation

/// Tallies Claude Code token usage from the local transcripts in ~/.claude/projects.
/// Reads incrementally (remembers byte offsets per file) and caches hourly buckets on disk,
/// so only the very first scan is slow.
final class UsageMonitor {
    struct Bucket: Codable { var tokens: Int64 = 0; var prompts: Int = 0 }

    private struct Cache: Codable {
        var version = 1
        var offsets: [String: UInt64] = [:]
        var hours: [String: Bucket] = [:]       // key = hours since 1970 (UTC)
    }

    struct Snapshot {
        var ready = false
        var today = Bucket()
        var last5h = Bucket()
        var week = Bucket()
        var todayHours = [Int64](repeating: 0, count: 24)
        var last5hHours = [Int64](repeating: 0, count: 5)
        var weekDays = [Int64](repeating: 0, count: 7)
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
        return s
    }()
    var onUpdate: (() -> Void)?

    private let queue = DispatchQueue(label: "claudebar.usage", qos: .utility)
    private var cache = Cache()
    private var loaded = false
    private var running = false
    private var seenIDs: [String: Set<String>] = [:]
    private let root: URL
    private let cacheURL: URL
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoPlain = ISO8601DateFormatter()

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        root = home.appendingPathComponent(".claude/projects")
        cacheURL = home.appendingPathComponent(".claudebar/usage-cache.json")
    }

    func refresh() {
        guard !running else { return }
        running = true
        queue.async { [self] in
            if !loaded { load(); loaded = true }
            scan()
            save()
            let snap = makeSnapshot()
            DispatchQueue.main.async {
                self.realSnapshot = snap
                self.running = false
                self.onUpdate?()
            }
        }
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: cacheURL),
              let c = try? JSONDecoder().decode(Cache.self, from: data), c.version == 1 else { return }
        cache = c
    }

    private func save() {
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: cacheURL, options: .atomic) }
    }

    // MARK: Scanning

    private func scan() {
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-8 * 86_400)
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

    private func contains(_ line: UnsafeRawBufferPointer, _ pat: [UInt8]) -> Bool {
        pat.withUnsafeBytes { p in memmem(line.baseAddress, line.count, p.baseAddress, p.count) != nil }
    }

    private func handle(_ line: UnsafeRawBufferPointer, ids: inout Set<String>) {
        let isAssistant = contains(line, Self.patAssistant) && contains(line, Self.patUsage)
        let isPrompt = !isAssistant && line.count < 200_000 && contains(line, Self.patUser) && !contains(line, Self.patToolResult)
        guard isAssistant || isPrompt else { return }

        let data = Data(bytes: line.baseAddress!, count: line.count)
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ts = j["timestamp"] as? String,
              let date = iso.date(from: ts) ?? isoPlain.date(from: ts) else { return }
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

    // MARK: Snapshot

    private func makeSnapshot() -> Snapshot {
        var s = Snapshot()
        s.ready = true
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
