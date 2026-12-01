import Foundation

/// Reads the 5-hour usage the Claude desktop app already keeps on your Mac (the number behind
/// its usage ring), straight from its local storage — read-only, no network, no login.
///
/// The app stores small JSON records like {"resetsAt":…, "utilization":0.17, "observedAt":…} in a
/// Chromium LevelDB database. This file is a tiny read-only LevelDB reader (table + log files,
/// Snappy decompression) that finds the newest such record.
enum ClaudeAppUsage {
    struct Reading { let utilization: Double; let resetsAt: Date; let observedAt: Date }
    struct State { var five: Reading?; var weekReset: Date? }

    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/Local Storage/leveldb")
    }

    private static var cached = State()
    private static var cachedStamp = ""

    private static var historyURL: URL {
        directory.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("plan-usage-history.json")
    }

    /// Changes whenever the Claude app writes a new reading (sizes and dates of its files only; nothing is read).
    static func stamp() -> String {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        var parts: [String] = []
        for f in (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? [] where f.pathExtension == "log" || f.pathExtension == "ldb" {
            let v = try? f.resourceValues(forKeys: Set(keys))
            parts.append("\(f.lastPathComponent):\(v?.fileSize ?? 0):\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
        }
        let v = try? historyURL.resourceValues(forKeys: Set(keys))
        parts.append("h:\(v?.fileSize ?? -1):\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
        return parts.sorted().joined(separator: "|")
    }

    /// What the Claude app last saw: the 5-hour usage, and when the weekly limit resets.
    /// Re-reads only when the app's storage files change (call from a background queue).
    static func read() -> State {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey])
            .filter({ $0.pathExtension == "ldb" || $0.pathExtension == "log" }) else { return State() }
        let stamp = files.map { f -> String in
            let v = try? f.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return "\(f.lastPathComponent):\(v?.fileSize ?? 0):\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }.sorted().joined(separator: "|")
        if stamp == cachedStamp { return cached }
        var st = State()
        var weekAnchors: [Double] = []
        for f in files {
            guard let data = try? Data(contentsOf: f, options: .mappedIfSafe), data.count < 64 << 20 else { continue }
            let pairs = f.pathExtension == "ldb" ? LevelDB.tableEntries(data) : LevelDB.logEntries(data)
            for (k, v) in pairs {
                if let r = parse(v), st.five == nil || r.observedAt > st.five!.observedAt { st.five = r }
                weekAnchors += anchors(k) + anchors(v)
            }
        }
        // The weekly limit resets at the same moment every week; any past reset time pins it down.
        if let a = weekAnchors.max() {
            var r = a
            let now = Date().timeIntervalSince1970
            while r < now { r += 7 * 86_400 }
            st.weekReset = Date(timeIntervalSince1970: r)
        }
        cached = st; cachedStamp = stamp
        return st
    }

    /// One reading from the Claude app's own usage log: the 5-hour and weekly % it saw at time `t`.
    struct Sample { let t: Date; let five: Double?; let week: Double? }

    private static var historyCache: [Sample] = []
    private static var historyStamp = ""

    /// The Claude app appends a sample to plan-usage-history.json each time it checks your plan
    /// (at most every few minutes, kept for 30 days). Read-only; re-read only when the file changes.
    static func history() -> [Sample] {
        let url = historyURL
        let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let stamp = "\(v?.fileSize ?? -1):\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        if stamp == historyStamp { return historyCache }
        historyStamp = stamp
        guard let data = try? Data(contentsOf: url), data.count < 8 << 20,
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = j["samples"] as? [[String: Any]] else { historyCache = []; return [] }
        // Only the account the app used most recently (a Mac can be signed in to more than one).
        let org = raw.last?["org"] as? String
        historyCache = raw.compactMap { s in
            guard let t = (s["t"] as? NSNumber)?.doubleValue else { return nil }
            if let o = org, let so = s["org"] as? String, so != o { return nil }
            let u = s["u"] as? [String: Any] ?? s                       // version 1 kept fh/sd at the top level
            return Sample(t: Date(timeIntervalSince1970: t / 1000),
                          five: (u["fh"] as? NSNumber)?.doubleValue, week: (u["sd"] as? NSNumber)?.doubleValue)
        }.sorted { $0.t < $1.t }
        return historyCache
    }

    private static let needle = Array("\"utilization\"".utf8)
    private static let weekKey = Array("7d".utf8)

    /// Decodes a Chromium localStorage value (0x01 = Latin-1, 0x00 = UTF-16LE).
    private static func text(_ raw: [UInt8]) -> [UInt8] {
        if raw.first == 0 { return stride(from: 1, to: raw.count - 1, by: 2).map { raw[$0] } }
        if raw.first == 1 { return Array(raw.dropFirst()) }
        return raw
    }

    private static func parse(_ raw: [UInt8]) -> Reading? {
        guard raw.count > 20, raw.count < 4096 else { return nil }
        let bytes = text(raw)
        guard bytes.firstRange(of: needle) != nil,
              let j = try? JSONSerialization.jsonObject(with: Data(bytes)) as? [String: Any],
              let u = (j["utilization"] as? NSNumber)?.doubleValue,
              let reset = (j["resetsAt"] as? NSNumber)?.doubleValue,
              let seen = (j["observedAt"] as? NSNumber)?.doubleValue else { return nil }
        return Reading(utilization: u, resetsAt: Date(timeIntervalSince1970: reset), observedAt: Date(timeIntervalSince1970: seen))
    }

    /// Weekly reset times the app mentions, e.g. "…:7d:1794387600:…" or "\"7d\":{\"validUntil\":1795597200".
    private static func anchors(_ raw: [UInt8]) -> [Double] {
        guard raw.count < 8192, raw.firstRange(of: weekKey) != nil || text(raw).firstRange(of: weekKey) != nil else { return [] }
        let s = String(decoding: text(raw), as: UTF8.self)
        var out: [Double] = []
        for pattern in ["7d:(1[0-9]{9})", "\"7d\":\\{\"validUntil\":(1[0-9]{9})"] {
            guard let re = try? NSRegularExpression(pattern: pattern) else { continue }
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
                if let r = Range(m.range(at: 1), in: s), let v = Double(s[r]) { out.append(v) }
            }
        }
        return out
    }
}

/// Minimal read-only LevelDB: just enough to list values from .ldb tables and .log files.
enum LevelDB {
    /// Reads a LevelDB varint. Anything above 1 GB is treated as corruption, which keeps later arithmetic overflow-free.
    private static func varint(_ b: [UInt8], _ i: inout Int) -> Int? {
        var r = 0, s = 0
        while i < b.count, s <= 35 {
            let c = Int(b[i]); i += 1
            r |= (c & 0x7f) << s; s += 7
            if c < 0x80 { return r <= 1 << 30 ? r : nil }
        }
        return nil
    }

    static func snappy(_ b: [UInt8]) -> [UInt8]? {
        var i = 0
        guard let n = varint(b, &i), n < 64 << 20 else { return nil }
        var out = [UInt8](); out.reserveCapacity(n)
        while i < b.count {
            let tag = Int(b[i]); i += 1
            switch tag & 3 {
            case 0:
                var len = tag >> 2
                if len >= 60 {
                    let nb = len - 59
                    guard i + nb <= b.count else { return nil }
                    len = 0
                    for k in 0..<nb { len |= Int(b[i + k]) << (8 * k) }
                    i += nb
                }
                len += 1
                guard i + len <= b.count else { return nil }
                out.append(contentsOf: b[i..<i + len]); i += len
            default:
                var len = 0, off = 0
                if tag & 3 == 1 {
                    guard i < b.count else { return nil }
                    len = ((tag >> 2) & 7) + 4; off = ((tag >> 5) << 8) | Int(b[i]); i += 1
                } else if tag & 3 == 2 {
                    guard i + 2 <= b.count else { return nil }
                    len = (tag >> 2) + 1; off = Int(b[i]) | Int(b[i + 1]) << 8; i += 2
                } else {
                    guard i + 4 <= b.count else { return nil }
                    len = (tag >> 2) + 1; off = Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24; i += 4
                }
                guard off > 0, off <= out.count else { return nil }
                for _ in 0..<len { out.append(out[out.count - off]) }
            }
        }
        return out
    }

    private static func block(_ d: [UInt8], _ off: Int, _ size: Int) -> [UInt8]? {
        guard off >= 0, size >= 0, off + size < d.count else { return nil }
        let raw = Array(d[off..<off + size])
        return d[off + size] == 1 ? snappy(raw) : raw
    }

    private static func entries(_ blk: [UInt8]) -> [([UInt8], [UInt8])] {
        guard blk.count >= 4 else { return [] }
        let n = Int(blk[blk.count - 4]) | Int(blk[blk.count - 3]) << 8 | Int(blk[blk.count - 2]) << 16 | Int(blk[blk.count - 1]) << 24
        let end = blk.count - 4 - 4 * n
        guard end > 0 else { return [] }
        var out: [([UInt8], [UInt8])] = []
        var i = 0, key = [UInt8]()
        while i < end {
            guard let sh = varint(blk, &i), let ns = varint(blk, &i), let vl = varint(blk, &i),
                  sh <= key.count, i + ns + vl <= blk.count else { break }
            key = Array(key[0..<sh]) + blk[i..<i + ns]; i += ns
            out.append((key, Array(blk[i..<i + vl]))); i += vl
        }
        return out
    }

    static func tableEntries(_ data: Data) -> [([UInt8], [UInt8])] {
        let d = [UInt8](data)
        guard d.count > 48 else { return [] }
        let foot = Array(d[(d.count - 48)...])
        var j = 0
        guard varint(foot, &j) != nil, varint(foot, &j) != nil, let io = varint(foot, &j), let isz = varint(foot, &j),
              let index = block(d, io, isz) else { return [] }
        var vals: [([UInt8], [UInt8])] = []
        for (_, handle) in entries(index) {
            var q = 0
            guard let bo = varint(handle, &q), let bs = varint(handle, &q), let blk = block(d, bo, bs) else { continue }
            vals += entries(blk).map { (Array($0.0.dropLast(8)), $0.1) }   // drop the 8-byte sequence suffix
        }
        return vals
    }

    static func logEntries(_ data: Data) -> [([UInt8], [UInt8])] {
        let d = [UInt8](data)
        var vals: [([UInt8], [UInt8])] = []
        var i = 0, buf = [UInt8]()
        while i + 7 <= d.count {
            let len = Int(d[i + 4]) | Int(d[i + 5]) << 8, type = d[i + 6]
            if len == 0 && type == 0 { i = (i / 32768 + 1) * 32768; continue }
            guard i + 7 + len <= d.count else { break }
            let rec = Array(d[(i + 7)..<(i + 7 + len)])
            i += 7 + len
            if type == 1 || type == 2 { buf = rec } else { buf += rec }
            if (type == 1 || type == 4), buf.count > 12 {
                var j = 12
                while j < buf.count {
                    let t = buf[j]; j += 1
                    guard let kl = varint(buf, &j), j + kl <= buf.count else { break }
                    let key = Array(buf[j..<j + kl]); j += kl
                    if t == 1 {
                        guard let vl = varint(buf, &j), j + vl <= buf.count else { break }
                        vals.append((key, Array(buf[j..<j + vl]))); j += vl
                    }
                }
            }
            if 32768 - (i % 32768) < 7 { i = (i / 32768 + 1) * 32768 }
        }
        return vals
    }
}
