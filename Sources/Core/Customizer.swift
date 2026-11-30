import AppKit
import SwiftUI

/// The "Customize…" window: a visual editor for ~/.claudebar/config.json.
/// Pick a page, add / remove / drag widgets, tweak their options, see a live preview, hit Save —
/// the Touch Bar (or notch island) reloads instantly. No JSON needed.

struct EditableWidget: Identifiable, Equatable {
    let id = UUID()
    var type: String
    var options: [String: String]       // everything except "type", as text

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.type == b.type && a.options == b.options }

    init(type: String, options: [String: String] = [:]) { self.type = type; self.options = options }

    init(_ c: WidgetConfig) {
        type = c.type
        var o: [String: String] = [:]
        for (k, v) in c.options where k != "type" {
            if let s = v as? String { o[k] = s }
            else if let n = v as? NSNumber { o[k] = CFGetTypeID(n) == CFBooleanGetTypeID() ? (n.boolValue ? "true" : "false") : n.stringValue }
            else if let d = try? JSONSerialization.data(withJSONObject: v), let s = String(data: d, encoding: .utf8) { o[k] = s }
        }
        options = o
    }

    var json: Any {
        if options.isEmpty { return type }
        var d: [String: Any] = ["type": type]
        for (k, v) in options where !v.isEmpty || k == "label" {
            if v == "true" { d[k] = true } else if v == "false" { d[k] = false }
            else if let n = Double(v), !["label", "text", "keys", "symbol", "location", "command", "target", "format"].contains(k) { d[k] = n }
            else if (v.hasPrefix("[") || v.hasPrefix("{")), let o = try? JSONSerialization.jsonObject(with: Data(v.utf8)) { d[k] = o }
            else { d[k] = v }
        }
        return d
    }

    var config: WidgetConfig { (WidgetConfig(json) ?? WidgetConfig(type: type)) }
    var width: CGFloat {
        if let w = Double(options["width"] ?? "") { return CGFloat(w) }
        if options["style"] == "compact" { return 50 }
        return Registry.all.first { $0.name == type }?.type.defaultWidth ?? 80
    }
}

struct EditablePage: Identifiable {
    let id = UUID()
    var name: String
    var items: [EditableWidget]
    var isIslandRow = false
}

/// Options worth exposing per widget type (anything else can still be added by name).
enum WidgetOptions {
    static let common = ["width", "tap", "hold", "priority"]
    static let specific: [String: [String]] = [
        "claude-usage": ["mode"], "claude-new": ["dir", "command", "app"],
        "now-playing": ["player", "showApp"], "clock": ["format", "battery"], "world-clock": ["timezone", "label"],
        "pomodoro": ["minutes"], "brightness": ["style"], "volume": ["style"], "keyboard-light": ["style"],
        "caffeinate": ["holdMinutes", "label"], "key": ["keys", "symbol", "label"], "app": ["app"],
        "button": ["symbol", "label", "emoji", "color"], "script": ["command", "interval", "symbol", "label", "timeout"],
        "text": ["text", "size", "color"], "weather": ["location", "unit", "label"], "crypto": ["symbol", "currency"],
        "page": ["target", "symbol"], "cpu": ["topProcess"], "fkeys": ["count"], "claude-avatar": ["panel"],
    ]
    static let hints: [String: String] = [
        "width": "points (bar is 1004 wide)", "tap": "e.g. url:https://claude.ai · open:Safari · shell:say hi · keys:cmd+shift+4",
        "hold": "action on long-press", "priority": "low · normal · high", "style": "slider · compact", "mode": "today · 5h · week",
        "format": "e.g. HH:mm:ss", "timezone": "e.g. Asia/Tokyo", "location": "city name", "unit": "c · f", "symbol": "SF Symbol name",
        "keys": "e.g. cmd+shift+4", "app": "name or bundle id", "command": "shell command", "interval": "seconds",
        "target": "page name", "minutes": "focus length", "player": "app to open when idle",
    ]
}

final class CustomizerModel: ObservableObject {
    @Published var pages: [EditablePage] = []
    @Published var selectedPage: UUID?
    @Published var selectedWidget: UUID?
    @Published var accent = Color(Theme.accent)
    @Published var keepAwake = false
    @Published var chime = false
    @Published var fps = 24.0
    @Published var escButton = "auto"
    @Published var islandMode = "auto"
    @Published var preview: NSImage?
    @Published var status = ""
    private var islandExtra: [String: Any] = [:]

    init() { load() }

    func load() {
        let (c, err) = AppConfig.load()
        accent = Color(c.accent ?? Theme.accent)
        keepAwake = c.keepAwake
        chime = c.chime
        fps = c.fps
        escButton = c.escButton
        islandMode = c.island["mode"] as? String ?? "auto"
        islandExtra = c.island
        var ps = c.pages.map { EditablePage(name: $0.name, items: $0.items.map(EditableWidget.init)) }
        let rows = (c.island["rows"] as? [[Any]]) ?? IslandController.defaultRows
        for (i, r) in rows.enumerated() {
            ps.append(EditablePage(name: "Island row \(i + 1)", items: r.compactMap(WidgetConfig.init).map(EditableWidget.init), isIslandRow: true))
        }
        pages = ps
        selectedPage = pages.first?.id
        status = err ?? ""
        renderPreview()
    }

    var pageIndex: Int? { pages.firstIndex { $0.id == selectedPage } }

    func add(_ type: String) {
        guard let i = pageIndex else { return }
        let w = EditableWidget(type: type, options: type == "page" ? ["target": "main"] : [:])
        pages[i].items.append(w)
        selectedWidget = w.id
        renderPreview()
    }

    func remove(_ id: UUID) {
        guard let i = pageIndex else { return }
        pages[i].items.removeAll { $0.id == id }
        renderPreview()
    }

    func move(from: IndexSet, to: Int) {
        guard let i = pageIndex else { return }
        pages[i].items.move(fromOffsets: from, toOffset: to)
        renderPreview()
    }

    func addPage() {
        let p = EditablePage(name: "page\(pages.filter { !$0.isIslandRow }.count + 1)", items: [EditableWidget(type: "page", options: ["target": "main"])])
        let insertAt = pages.firstIndex { $0.isIslandRow } ?? pages.count
        pages.insert(p, at: insertAt)
        selectedPage = p.id
        renderPreview()
    }

    func deletePage() {
        guard let i = pageIndex, pages.filter({ !$0.isIslandRow }).count > 1 || pages[i].isIslandRow else { return }
        pages.remove(at: i)
        selectedPage = pages.first?.id
        renderPreview()
    }

    var usedWidth: CGFloat {
        guard let i = pageIndex else { return 0 }
        let items = pages[i].items
        return items.reduce(0) { $0 + ($1.type == "spacer" && $1.options["width"] == nil ? 0 : $1.width) } + CGFloat(max(0, items.count - 1)) * 8
    }

    /// Renders the selected page with demo data (synchronously, then hands the clock back to the live app).
    func renderPreview() {
        guard let i = pageIndex else { preview = nil; return }
        let page = PageConfig(name: pages[i].name, items: pages[i].items.map(\.config))
        let saved = Theme.accent
        Theme.accent = NSColor(accent)
        let bar = PreviewBar(page: page, env: Env())
        var rep = bar.render(at: 0)
        for k in 1...20 { rep = bar.render(at: Double(k) / 12) }
        Clock.demoTime = nil
        Theme.accent = saved
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        preview = img
    }

    func save() {
        var root: [String: Any] = [
            "accent": NSColor(accent).usingColorSpace(.sRGB).map { String(format: "#%02X%02X%02X", Int($0.redComponent * 255), Int($0.greenComponent * 255), Int($0.blueComponent * 255)) } ?? "#D97757",
            "escButton": escButton, "fps": Int(fps), "keepAwake": keepAwake, "chime": chime,
        ]
        root["pages"] = pages.filter { !$0.isIslandRow }.map { ["name": $0.name, "items": $0.items.map(\.json)] as [String: Any] }
        var island = islandExtra
        island["mode"] = islandMode
        island["rows"] = pages.filter(\.isIslandRow).map { $0.items.map(\.json) }
        root["island"] = island
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]) else { status = "Couldn't save"; return }
        let header = "// ClaudeBar config — edited with Customize…  (all widgets: https://github.com/DanielIbraev/claude-touch-bar#widgets)\n"
        try? FileManager.default.copyItem(at: AppConfig.url, to: AppConfig.url.appendingPathExtension("bak"))
        do {
            try (header + String(decoding: data, as: UTF8.self) + "\n").write(to: AppConfig.url, atomically: true, encoding: .utf8)
            status = "Saved — your Touch Bar updated."
        } catch { status = "Couldn't save: \(error.localizedDescription)" }
    }

    func resetToDefault() {
        try? AppConfig.defaultJSON.write(to: AppConfig.url, atomically: true, encoding: .utf8)
        load()
        status = "Reset to the default layout."
    }
}

struct CustomizerView: View {
    @ObservedObject var model: CustomizerModel
    @State private var addFilter = ""

    var body: some View {
        VStack(spacing: 0) {
            previewStrip
            Divider()
            HSplitView {
                pageList.frame(minWidth: 170, maxWidth: 210)
                widgetList.frame(minWidth: 260)
                inspector.frame(minWidth: 290)
            }
            Divider()
            footer
        }
        .frame(minWidth: 920, minHeight: 600)
    }

    private var previewStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Preview").font(.headline)
                Spacer()
                let w = model.usedWidth
                Text("\(Int(w)) / 1004 pt used").font(.caption).foregroundColor(w > 1004 ? .red : .secondary)
            }
            if let img = model.preview {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                    .background(Color.black).cornerRadius(8)
            }
        }
        .padding(14)
    }

    private var pageList: some View {
        VStack(alignment: .leading) {
            Text("Pages").font(.headline).padding([.top, .horizontal])
            List(selection: $model.selectedPage) {
                Section(header: Text("Touch Bar")) {
                    ForEach(model.pages.filter { !$0.isIslandRow }) { p in Text(p.name).tag(Optional(p.id)) }
                }
                Section(header: Text("Notch island (Macs without a Touch Bar)")) {
                    ForEach(model.pages.filter(\.isIslandRow)) { p in Text(p.name).tag(Optional(p.id)) }
                }
            }
            HStack {
                Button("+ Page") { model.addPage() }
                Button("Delete") { model.deletePage() }
            }.padding([.horizontal, .bottom])
        }
        .onChange(of: model.selectedPage) { _ in model.selectedWidget = nil; model.renderPreview() }
    }

    private var widgetList: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Widgets on this page").font(.headline)
                Spacer()
                Menu("+ Add widget") {
                    ForEach(Registry.all, id: \.name) { w in
                        Button("\(w.name) — \(w.summary)") { model.add(w.name) }
                    }
                }.frame(width: 130)
            }.padding([.top, .horizontal])
            if let i = model.pageIndex {
                if !model.pages[i].isIslandRow {
                    TextField("Page name", text: $model.pages[i].name).padding(.horizontal)
                }
                List(selection: $model.selectedWidget) {
                    ForEach(model.pages[i].items) { w in
                        HStack {
                            Text(w.type).font(.system(.body, design: .monospaced))
                            Spacer()
                            Text(w.type == "spacer" && w.options["width"] == nil ? "flex" : "\(Int(w.width))").foregroundColor(.secondary)
                            Button { model.remove(w.id) } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless)
                        }.tag(Optional(w.id))
                    }
                    .onMove { model.move(from: $0, to: $1) }
                }
                Text("Drag to reorder.").font(.caption).foregroundColor(.secondary).padding([.horizontal, .bottom])
            }
        }
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let pi = model.pageIndex, let wi = model.pages[pi].items.firstIndex(where: { $0.id == model.selectedWidget }) {
                let type = model.pages[pi].items[wi].type
                Text(type).font(.system(.title3, design: .monospaced))
                Text(Registry.all.first { $0.name == type }?.summary ?? "").font(.caption).foregroundColor(.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach((WidgetOptions.specific[type] ?? []) + WidgetOptions.common, id: \.self) { key in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(key).font(.caption.bold())
                                TextField(WidgetOptions.hints[key] ?? "", text: Binding(
                                    get: { model.pages[pi].items[wi].options[key] ?? "" },
                                    set: { v in
                                        if v.isEmpty && key != "label" { model.pages[pi].items[wi].options[key] = nil }
                                        else { model.pages[pi].items[wi].options[key] = v }
                                    }))
                                .onSubmit { model.renderPreview() }
                            }
                        }
                    }
                }
                Button("Update preview") { model.renderPreview() }
            } else {
                Text("General").font(.headline)
                Toggle("Keep the Touch Bar awake while I use my Mac", isOn: $model.keepAwake)
                Text("Stops macOS dimming it after a minute. It still sleeps with your screen.").font(.caption).foregroundColor(.secondary)
                Toggle("Chime when Claude finishes", isOn: $model.chime)
                ColorPicker("Accent color", selection: $model.accent).onChange(of: model.accent) { _ in model.renderPreview() }
                Picker("On-screen Esc key", selection: $model.escButton) {
                    Text("Auto").tag("auto"); Text("Always").tag("always"); Text("Never").tag("never")
                }
                Picker("Notch island", selection: $model.islandMode) {
                    Text("Auto (Macs without a Touch Bar)").tag("auto"); Text("On").tag("on"); Text("Off").tag("off")
                }
                HStack { Text("Animation FPS"); Slider(value: $model.fps, in: 10...60, step: 2); Text("\(Int(model.fps))") }
                Text("Select a widget to edit its options.").font(.caption).foregroundColor(.secondary)
                Spacer()
            }
        }
        .padding()
    }

    private var footer: some View {
        HStack {
            Text(model.status).font(.caption).foregroundColor(.secondary)
            Spacer()
            Button("Reset to default") { model.resetToDefault() }
            Button("Edit JSON (advanced)") { NSWorkspace.shared.open(AppConfig.url) }
            Button("Save") { model.save() }.keyboardShortcut("s").buttonStyle(.borderedProminent)
        }
        .padding(12)
    }
}

final class CustomizerWindow {
    static var shared: NSWindow?

    static func show() {
        if let w = shared { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let model = CustomizerModel()
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 660), styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = "Customize ClaudeBar"
        w.contentView = NSHostingView(rootView: CustomizerView(model: model))
        w.center()
        w.isReleasedWhenClosed = false
        shared = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}
