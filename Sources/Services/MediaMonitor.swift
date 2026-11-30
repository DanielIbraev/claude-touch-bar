import AppKit

/// What's playing in Spotify or Apple Music (read via AppleScript, so it works on macOS 15.4+
/// where the private MediaRemote API is locked down). Only talks to a player that is already running.
final class MediaMonitor {
    struct Track: Equatable {
        var title: String
        var artist: String
        var album: String
        var playing: Bool
        var position: Double
        var duration: Double
        var player: String          // "Spotify" | "Music"
        var artworkURL: String
        var fetched: Double = Clock.t()

        /// Position extrapolated since the last poll.
        var livePosition: Double {
            guard playing else { return position }
            return min(duration, position + (Clock.t() - fetched))
        }

        static func == (a: Track, b: Track) -> Bool { a.title == b.title && a.artist == b.artist && a.player == b.player }
    }

    private(set) var track: Track?
    /// Set when macOS blocked us from asking the player (Automation permission denied).
    private(set) var needsPermission: String?
    private(set) var artwork: NSImage?
    private(set) var trackChangedAt = Clock.t()
    private var artworkKey = ""
    private var busy = false
    private let queue = DispatchQueue(label: "claudebar.media", qos: .utility)

    private static let players: [(name: String, bundle: String)] = [
        ("Spotify", "com.spotify.client"),
        ("Music", "com.apple.Music"),
    ]

    private var runningPlayer: String? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return Self.players.first { running.contains($0.bundle) }?.name
    }

    func poll() {
        if Clock.isDemo { return }
        guard !busy else { return }
        guard let player = runningPlayer else {
            if track != nil { track = nil; artwork = nil; artworkKey = "" }
            return
        }
        busy = true
        queue.async { [weak self] in
            let result = Self.query(player)
            let denied = Self.lastError.contains("-1743") || Self.lastError.lowercased().contains("not allowed")
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                self.needsPermission = denied ? player : nil
                if let result, result != self.track { self.trackChangedAt = Clock.t() }
                self.track = result
                if let t = result { self.loadArtwork(for: t) }
            }
        }
    }

    // MARK: Controls

    func playPause() {
        if track == nil, runningPlayer == nil { Self.openPreferredPlayer(nil); return }
        if !Keyboard.media(.playPause) { tell("playpause") }
        nudge { $0.playing.toggle() }
    }
    func next() { if !Keyboard.media(.next) { tell("next track") }; refreshSoon() }
    func previous() { if !Keyboard.media(.previous) { tell("previous track") }; refreshSoon() }

    private func tell(_ cmd: String) {
        guard let p = runningPlayer ?? track?.player else { return }
        queue.async { _ = Self.osascript("tell application \"\(p)\" to \(cmd)") }
    }

    private func nudge(_ f: (inout Track) -> Void) {
        guard var t = track else { return }
        t.position = t.livePosition
        t.fetched = Clock.t()
        f(&t)
        track = t
        refreshSoon()
    }

    private func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.poll() }
    }

    // MARK: AppleScript

    private static func query(_ player: String) -> Track? {
        let sep = "‖"
        let script: String
        if player == "Spotify" {
            script = """
            tell application "Spotify"
              if player state is stopped then return ""
              set t to current track
              return (name of t) & "\(sep)" & (artist of t) & "\(sep)" & (album of t) & "\(sep)" & (player state as string) & "\(sep)" & (player position as string) & "\(sep)" & ((duration of t) / 1000 as string) & "\(sep)" & (artwork url of t)
            end tell
            """
        } else {
            script = """
            tell application "Music"
              if player state is stopped then return ""
              set t to current track
              return (name of t) & "\(sep)" & (artist of t) & "\(sep)" & (album of t) & "\(sep)" & (player state as string) & "\(sep)" & (player position as string) & "\(sep)" & (duration of t as string) & "\(sep)" & ""
            end tell
            """
        }
        guard let out = osascript(script), !out.isEmpty else { return nil }
        let f = out.components(separatedBy: sep)
        guard f.count >= 7 else { return nil }
        let num = { (s: String) in Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return Track(title: f[0], artist: f[1], album: f[2], playing: f[3] == "playing",
                     position: num(f[4]), duration: num(f[5]), player: player, artworkURL: f[6])
    }

    private(set) static var lastError = ""

    @discardableResult
    static func osascript(_ source: String) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", source]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        lastError = String(decoding: errData, as: UTF8.self)
        guard p.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Opens Spotify if installed, else Music (used when tapping an idle now-playing widget).
    static func openPreferredPlayer(_ preferred: String?) {
        let ws = NSWorkspace.shared
        let order = (preferred.map { [$0] } ?? []) + ["com.spotify.client", "com.apple.Music"]
        for b in order {
            let id = b == "Spotify" ? "com.spotify.client" : (b == "Music" ? "com.apple.Music" : b)
            if let url = ws.urlForApplication(withBundleIdentifier: id) {
                ws.openApplication(at: url, configuration: .init())
                return
            }
        }
    }

    private func loadArtwork(for t: Track) {
        let key = t.player + t.title + t.album
        guard key != artworkKey else { return }
        artworkKey = key
        artwork = nil
        if t.player == "Spotify", let url = URL(string: t.artworkURL), !t.artworkURL.isEmpty {
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let img = NSImage(data: data) else { return }
                DispatchQueue.main.async { if self?.artworkKey == key { self?.artwork = img } }
            }.resume()
        } else if t.player == "Music" {
            let path = NSTemporaryDirectory() + "claudebar-artwork"
            queue.async { [weak self] in
                let ok = Self.osascript("""
                tell application "Music"
                  try
                    set d to raw data of artwork 1 of current track
                    set f to open for access (POSIX file "\(path)") with write permission
                    set eof f to 0
                    write d to f
                    close access f
                    return "ok"
                  end try
                end tell
                """) == "ok"
                let img = ok ? NSImage(contentsOfFile: path) : nil
                DispatchQueue.main.async { if self?.artworkKey == key { self?.artwork = img } }
            }
        }
    }

    // MARK: Demo

    func demo() {
        if track == nil {
            track = Track(title: "Midnight Drive (Pixel Remix)", artist: "Neon Arcade", album: "Retro Waves", playing: true,
                          position: 74, duration: 211, player: "Spotify", artworkURL: "", fetched: 0)
            artwork = MediaMonitor.demoArtwork()
        }
    }

    static func demoArtwork() -> NSImage {
        NSImage(size: NSSize(width: 64, height: 64), flipped: false) { r in
            NSGradient(colors: [Theme.rgb(0xFF5F6D), Theme.rgb(0x7B2FF7), Theme.rgb(0x1FA2FF)])?.draw(in: r, angle: 45)
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 22, dy: 22)).fill()
            return true
        }
    }
}
