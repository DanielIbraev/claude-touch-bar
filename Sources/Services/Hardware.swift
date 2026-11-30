import AppKit
import AudioToolbox
import CoreAudio
import Darwin
import IOKit.ps

// MARK: - Private Touch Bar API (same approach MTMR / Pock use)

/// Wraps the private AppKit/DFRFoundation calls that let a background app own the whole Touch Bar.
enum TouchBarPrivate {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)

    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ present: Bool) {
        typealias Fn = @convention(c) (NSString, ObjCBool) -> Void
        guard let h = dfr, let sym = dlsym(h, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        unsafeBitCast(sym, to: Fn.self)(id.rawValue as NSString, ObjCBool(present))
    }

    static func setShowsCloseBox(_ show: Bool) {
        typealias Fn = @convention(c) (ObjCBool) -> Void
        guard let h = dfr, let sym = dlsym(h, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(sym, to: Fn.self)(ObjCBool(show))
    }

    private static func callClass(_ cls: AnyClass, _ name: String, _ arg: AnyObject) {
        let sel = NSSelectorFromString(name)
        guard let m = class_getClassMethod(cls, sel) else { NSLog("ClaudeBar: missing \(name)"); return }
        typealias Fn = @convention(c) (AnyClass, Selector, AnyObject) -> Void
        unsafeBitCast(method_getImplementation(m), to: Fn.self)(cls, sel, arg)
    }

    /// placement 1 = take the full width (hides the system Control Strip).
    static func present(_ bar: NSTouchBar, fullWidth: Bool, trayID: NSTouchBarItem.Identifier) {
        let sel = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        if let m = class_getClassMethod(NSTouchBar.self, sel) {
            typealias Fn = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString) -> Void
            unsafeBitCast(method_getImplementation(m), to: Fn.self)(NSTouchBar.self, sel, bar, fullWidth ? 1 : 0, trayID.rawValue as NSString)
            return
        }
        let legacy = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        if let m = class_getClassMethod(NSTouchBar.self, legacy) {
            typealias Fn = @convention(c) (AnyClass, Selector, NSTouchBar, NSString) -> Void
            unsafeBitCast(method_getImplementation(m), to: Fn.self)(NSTouchBar.self, legacy, bar, trayID.rawValue as NSString)
        }
    }

    static func dismiss(_ bar: NSTouchBar) { callClass(NSTouchBar.self, "dismissSystemModalTouchBar:", bar) }
    static func minimize(_ bar: NSTouchBar) { callClass(NSTouchBar.self, "minimizeSystemModalTouchBar:", bar) }
    static func addTrayItem(_ item: NSTouchBarItem) { callClass(NSTouchBarItem.self, "addSystemTrayItem:", item) }
    static func removeTrayItem(_ item: NSTouchBarItem) { callClass(NSTouchBarItem.self, "removeSystemTrayItem:", item) }
}

// MARK: - Display brightness (built-in panel)

enum Brightness {
    private static let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }

    static func get() -> Float? {
        typealias Fn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
        guard let h = ds, let sym = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        var v: Float = 0
        return unsafeBitCast(sym, to: Fn.self)(display, &v) == 0 ? v : nil
    }

    static func set(_ value: Float) {
        typealias Fn = @convention(c) (UInt32, Float) -> Int32
        guard let h = ds, let sym = dlsym(h, "DisplayServicesSetBrightness") else { return }
        let v = min(1, max(0, value))
        let id = display
        _ = unsafeBitCast(sym, to: Fn.self)(id, v)
        // Tell the system so Control Center / Settings stay in sync.
        if let notify = dlsym(h, "DisplayServicesBrightnessChanged") {
            typealias N = @convention(c) (UInt32, Double) -> Void
            unsafeBitCast(notify, to: N.self)(id, Double(v))
        }
    }
}

// MARK: - Output volume (CoreAudio)

enum Volume {
    private static func device() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    // MARK: Microphone (default input device)

    private static func inputDevice() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private static var savedMicVolume: Float32 = 0.7

    static var micMuted: Bool {
        guard let dev = inputDevice() else { return false }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        if AudioObjectHasProperty(dev, &addr) {
            var m = UInt32(0); var size = UInt32(4)
            if AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &m) == noErr, m != 0 { return true }
        }
        var vAddr = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var v = Float32(1); var vs = UInt32(4)
        if AudioObjectHasProperty(dev, &vAddr), AudioObjectGetPropertyData(dev, &vAddr, 0, nil, &vs, &v) == noErr { return v < 0.01 }
        return false
    }

    static func setMicMuted(_ muted: Bool) {
        guard let dev = inputDevice() else { return }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var settable: DarwinBoolean = false
        if AudioObjectHasProperty(dev, &addr), AudioObjectIsPropertySettable(dev, &addr, &settable) == noErr, settable.boolValue {
            var m = UInt32(muted ? 1 : 0)
            AudioObjectSetPropertyData(dev, &addr, 0, nil, 4, &m)
            return
        }
        // Fallback: drive the input volume to zero and back.
        var vAddr = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var v = Float32(0); var vs = UInt32(4)
        if muted {
            if AudioObjectGetPropertyData(dev, &vAddr, 0, nil, &vs, &v) == noErr, v > 0.01 { savedMicVolume = v }
            v = 0
        } else {
            v = savedMicVolume
        }
        AudioObjectSetPropertyData(dev, &vAddr, 0, nil, 4, &v)
    }

    static func get() -> Float? {
        guard let dev = device() else { return nil }
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectHasProperty(dev, &addr) else { return nil }
        var v = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &v) == noErr ? v : nil
    }

    static func set(_ value: Float) {
        guard let dev = device() else { return }
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var v = Float32(min(1, max(0, value)))
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if v > 0, isMuted { setMuted(false) }
    }

    static var isMuted: Bool {
        guard let dev = device() else { return false }
        var addr = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(dev, &addr) else { return false }
        var m = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &m) == noErr && m != 0
    }

    static func setMuted(_ muted: Bool) {
        guard let dev = device() else { return }
        var addr = address(kAudioDevicePropertyMute)
        var m = UInt32(muted ? 1 : 0)
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
    }
}

// MARK: - Misc system actions

enum SystemActions {
    static func lockScreen() {
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
            return
        }
        run("/usr/bin/pmset", ["displaysleepnow"])
    }

    static func sleepDisplay() { run("/usr/bin/pmset", ["displaysleepnow"]) }

    static func screenshot() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    static func toggleDarkMode() {
        let src = "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
        DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if let err { NSLog("ClaudeBar dark mode: \(err)") }
        }
    }

    static var isDarkMode: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func openApp(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
    }

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> Process? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
        return p
    }

    /// Walk up the process tree from `pid` and bring the first real app (Terminal, iTerm, VS Code, Claude…) forward.
    static func activateOwner(of pid: Int32?) {
        var p = pid ?? 0
        for _ in 0..<16 where p > 1 {
            if let app = NSRunningApplication(processIdentifier: p), app.activationPolicy == .regular {
                app.activate()
                return
            }
            guard let parent = parentPID(p), parent != p else { break }
            p = parent
        }
        openApp("/Applications/Claude.app")
    }

    private static func parentPID(_ pid: Int32) -> Int32? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }
}

/// Keeps the Mac awake while on (wraps /usr/bin/caffeinate).
final class Caffeine {
    private var process: Process?
    private(set) var until: Date?
    var isOn: Bool { process?.isRunning == true }

    func toggle() {
        if isOn { stop() } else { until = nil; process = SystemActions.run("/usr/bin/caffeinate", ["-di"]) }
    }

    /// Keep awake for `seconds`, then stop on its own.
    func start(for seconds: Double) {
        stop()
        until = Date().addingTimeInterval(seconds)
        process = SystemActions.run("/usr/bin/caffeinate", ["-di", "-t", "\(Int(seconds))"])
    }

    func stop() {
        process?.terminate()
        process = nil
        until = nil
    }
}

// MARK: - Keyboard events (Esc, F-keys, shortcuts, media keys)

enum Keyboard {
    /// Posting key events needs Accessibility permission; ask once if we don't have it.
    @discardableResult
    static func ensureTrusted(prompt: Bool = true) -> Bool {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(opts)
    }

    static let codes: [String: CGKeyCode] = [
        "esc": 53, "escape": 53, "return": 36, "enter": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51,
        "left": 123, "right": 124, "down": 125, "up": 126, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109,
        "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113,
        "a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "i": 34, "j": 38, "k": 40, "l": 37, "m": 46,
        "n": 45, "o": 31, "p": 35, "q": 12, "r": 15, "s": 1, "t": 17, "u": 32, "v": 9, "w": 13, "x": 7, "y": 16, "z": 6,
        "0": 29, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
        "-": 27, "=": 24, "[": 33, "]": 30, ";": 41, "'": 39, ",": 43, ".": 47, "/": 44, "`": 50, "\\": 42,
    ]

    /// "cmd+shift+4", "esc", "f5", "ctrl+left"
    static func press(combo: String) {
        guard ensureTrusted() else { return }
        var flags = CGEventFlags()
        var key: CGKeyCode?
        for part in combo.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "cmd", "command", "⌘": flags.insert(.maskCommand)
            case "shift", "⇧": flags.insert(.maskShift)
            case "alt", "opt", "option", "⌥": flags.insert(.maskAlternate)
            case "ctrl", "control", "⌃": flags.insert(.maskControl)
            case "fn": flags.insert(.maskSecondaryFn)
            default: key = codes[part]
            }
        }
        guard let key else { NSLog("ClaudeBar: unknown key in \(combo)"); return }
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    enum MediaKey: Int32 { case playPause = 16, next = 17, previous = 18 }

    /// Hardware media key: controls whatever is playing (Spotify, Music, browsers…). Returns false without permission.
    @discardableResult
    static func media(_ key: MediaKey) -> Bool {
        guard ensureTrusted(prompt: false) else { return false }
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            let data1 = Int((key.rawValue << 16) | ((down ? 0xA : 0xB) << 8))
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0,
                               windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
        return true
    }
}

// MARK: - Night Shift (CoreBrightness, private)

enum NightShift {
    private static let client: NSObject? = {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        guard let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()

    static var available: Bool { client != nil }

    /// Status struct starts with BOOL active, BOOL enabled, …
    static var isOn: Bool {
        guard let c = client else { return false }
        let sel = NSSelectorFromString("getBlueLightStatus:")
        guard let m = class_getInstanceMethod(type(of: c), sel) else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> ObjCBool
        let buf = UnsafeMutableRawPointer.allocate(byteCount: 128, alignment: 8)
        defer { buf.deallocate() }
        buf.initializeMemory(as: UInt8.self, repeating: 0, count: 128)
        guard unsafeBitCast(method_getImplementation(m), to: Fn.self)(c, sel, buf).boolValue else { return false }
        return buf.load(fromByteOffset: 1, as: UInt8.self) != 0
    }

    static func set(_ on: Bool) {
        guard let c = client else { return }
        let sel = NSSelectorFromString("setEnabled:")
        guard let m = class_getInstanceMethod(type(of: c), sel) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, ObjCBool) -> ObjCBool
        _ = unsafeBitCast(method_getImplementation(m), to: Fn.self)(c, sel, ObjCBool(on))
    }
}

// MARK: - Keyboard backlight (CoreBrightness, private)

enum KeyboardLight {
    private static let client: NSObject? = {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()

    private static var keyboardID: UInt64? {
        guard let c = client, c.responds(to: NSSelectorFromString("copyKeyboardBacklightIDs")),
              let ids = c.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber] else { return nil }
        return ids.first?.uint64Value
    }

    static var available: Bool { keyboardID != nil }

    static func get() -> Float? {
        guard let c = client, let id = keyboardID else { return nil }
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        guard let m = class_getInstanceMethod(type(of: c), sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, UInt64) -> Float
        return unsafeBitCast(method_getImplementation(m), to: Fn.self)(c, sel, id)
    }

    static func set(_ v: Float) {
        guard let c = client, let id = keyboardID else { return }
        let sel = NSSelectorFromString("setBrightness:forKeyboard:")
        guard let m = class_getInstanceMethod(type(of: c), sel) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, Float, UInt64) -> ObjCBool
        _ = unsafeBitCast(method_getImplementation(m), to: Fn.self)(c, sel, min(1, max(0, v)), id)
    }
}

// MARK: - Output devices (switch speakers / headphones / AirPods)

enum AudioDevices {
    struct Device { let id: AudioDeviceID; let name: String }

    static var outputs: [Device] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var sAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
            var sSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &sAddr, 0, nil, &sSize) == noErr, sSize > 0 else { return nil }
            return Device(id: id, name: name(id))
        }
    }

    static func name(_ id: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr, let n = name?.takeRetainedValue() else { return "Output" }
        return n as String
    }

    static var current: AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    static func setCurrent(_ id: AudioDeviceID) {
        var dev = id
        for sel in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
        }
    }

    static func symbol(for name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("headphone") || n.contains("beats") || n.contains("buds") { return "headphones" }
        if n.contains("display") || n.contains("hdmi") || n.contains("tv") { return "tv" }
        if n.contains("macbook") || n.contains("built-in") || n.contains("internal") { return "laptopcomputer" }
        return "hifispeaker.fill"
    }
}
