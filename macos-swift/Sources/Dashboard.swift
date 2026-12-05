import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Kacheln und Layout

enum TileKind: String, Codable, CaseIterable, Identifiable {
    case now, today, subs, events, homework, exams, messages, week

    var id: String { rawValue }

    var title: String {
        switch self {
        case .now: return "Jetzt"
        case .today: return "Heutige Stunden"
        case .subs: return "Vertretungen heute"
        case .events: return "Nächste Termine"
        case .homework: return "Hausaufgaben"
        case .exams: return "Klausuren"
        case .messages: return "Nachrichten"
        case .week: return "Woche"
        }
    }

    var icon: String {
        switch self {
        case .now: return "clock"
        case .today: return "sun.max"
        case .subs: return "arrow.left.arrow.right"
        case .events: return "calendar.badge.clock"
        case .homework: return "book"
        case .exams: return "doc.text"
        case .messages: return "bubble.left.and.bubble.right"
        case .week: return "calendar"
        }
    }

    var defaultW: Int {
        switch self {
        case .week: return 4
        default: return 2
        }
    }

    var defaultH: Int {
        switch self {
        case .today, .events, .week: return 2
        default: return 1
        }
    }
}

extension TileKind {
    /// Standardfarbe im Stil "Bunt".
    var defaultHex: String {
        switch self {
        case .now: return "1E88E5"
        case .today: return "43A047"
        case .subs: return "FB8C00"
        case .events: return "8E24AA"
        case .homework: return "00ACC1"
        case .exams: return "E53935"
        case .messages: return "3949AB"
        case .week: return "6D4C41"
        }
    }
}

enum TilePalette {
    static let hexes = ["E53935", "FB8C00", "FDD835", "43A047", "00ACC1", "1E88E5", "8E24AA", "D81B60", "6D4C41"]
}

struct TileConfig: Codable, Identifiable, Equatable {
    var kind: TileKind
    var w: Int
    var h: Int
    var visible: Bool
    /// Feste Position je Spaltenzahl ("4" -> [x, y]); nil = automatisch einsortieren
    var pos: [String: [Int]]? = nil
    var id: String { kind.rawValue }
}

struct PlacedTile: Identifiable {
    let cfg: TileConfig
    let x: Int
    let y: Int
    let w: Int
    let h: Int
    var id: String { cfg.id }
}

@MainActor
final class DashboardLayout: ObservableObject {
    private static let key = "dashboard.tiles.v1"

    @Published var tiles: [TileConfig] { didSet { save() } }
    @Published var editing = false

    /// 0 = automatisch nach Breite, 1–7 = feste Spaltenzahl
    @Published var columnsMode: Int { didSet { UserDefaults.standard.set(columnsMode, forKey: "dashboard.columns") } }
    /// 0 flach, 1 mittel, 2 hoch
    @Published var rowSize: Int { didSet { UserDefaults.standard.set(rowSize, forKey: "dashboard.rowSize") } }
    /// 0 bunt, 1 einfarbig
    @Published var style: Int { didSet { UserDefaults.standard.set(style, forKey: "dashboard.style") } }
    /// 0 eckig, 1 rund, 2 sehr rund
    @Published var radius: Int { didSet { UserDefaults.standard.set(radius, forKey: "dashboard.radius") } }
    @Published var greeting: Bool { didSet { UserDefaults.standard.set(greeting, forKey: "dashboard.greeting") } }
    @Published var names: [String: String] { didSet { UserDefaults.standard.set(names, forKey: "dashboard.names") } }
    @Published var colors: [String: String] { didSet { UserDefaults.standard.set(colors, forKey: "dashboard.colors") } }

    static let rowHeights: [CGFloat] = [110, 150, 200]
    static let radii: [CGFloat] = [8, 18, 28]

    var rowHeight: CGFloat { Self.rowHeights[min(max(rowSize, 0), 2)] }
    var cornerRadius: CGFloat { Self.radii[min(max(radius, 0), 2)] }

    func title(_ k: TileKind) -> String {
        if let n = names[k.rawValue], !n.trimmingCharacters(in: .whitespaces).isEmpty { return n }
        return k.title
    }

    func tint(_ k: TileKind) -> Color? {
        if let h = colors[k.rawValue], !h.isEmpty { return Color(hex: h) }
        return style == 0 ? Color(hex: k.defaultHex) : nil
    }

    func setName(_ k: TileKind, _ n: String) {
        if n.isEmpty { names.removeValue(forKey: k.rawValue) } else { names[k.rawValue] = n }
    }

    func setColor(_ k: TileKind, _ hex: String?) {
        if let hex { colors[k.rawValue] = hex } else { colors.removeValue(forKey: k.rawValue) }
    }

    init() {
        let d = UserDefaults.standard
        columnsMode = d.object(forKey: "dashboard.columns") as? Int ?? 0
        rowSize = d.object(forKey: "dashboard.rowSize") as? Int ?? 1
        style = d.object(forKey: "dashboard.style") as? Int ?? 0
        radius = d.object(forKey: "dashboard.radius") as? Int ?? 1
        greeting = d.object(forKey: "dashboard.greeting") as? Bool ?? true
        names = d.dictionary(forKey: "dashboard.names") as? [String: String] ?? [:]
        colors = d.dictionary(forKey: "dashboard.colors") as? [String: String] ?? [:]
        if let d = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([TileConfig].self, from: d) {
            var list = saved
            for k in TileKind.allCases where !list.contains(where: { $0.kind == k }) {
                list.append(Self.make(k, visible: false))
            }
            tiles = list
        } else {
            tiles = Self.defaults
        }
    }

    static func make(_ k: TileKind, visible: Bool = true) -> TileConfig {
        TileConfig(kind: k, w: k.defaultW, h: k.defaultH, visible: visible)
    }

    static var defaults: [TileConfig] {
        TileKind.allCases.map { make($0, visible: $0 != .messages && $0 != .week) }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(tiles) { UserDefaults.standard.set(d, forKey: Self.key) }
    }

    func reset() {
        tiles = Self.defaults
        names = [:]
        colors = [:]
    }

    func resetAll() {
        reset()
        columnsMode = 0
        rowSize = 1
        style = 0
        radius = 1
        greeting = true
    }

    func setVisible(_ id: String, _ v: Bool) {
        guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
        tiles[i].visible = v
    }

    func setSpan(_ id: String, w: Int, h: Int) {
        guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
        tiles[i].w = min(max(w, 1), 7)
        tiles[i].h = min(max(h, 1), 4)
    }

    func shift(_ id: String, by d: Int) {
        let vis = tiles.indices.filter { tiles[$0].visible }
        guard let p = vis.firstIndex(where: { tiles[$0].id == id }) else { return }
        let q = p + d
        guard q >= 0, q < vis.count else { return }
        tiles.swapAt(vis[p], vis[q])
    }

    func move(_ id: String, before target: String) {
        guard id != target,
              let from = tiles.firstIndex(where: { $0.id == id }),
              let to = tiles.firstIndex(where: { $0.id == target }) else { return }
        let item = tiles.remove(at: from)
        let idx = tiles.firstIndex(where: { $0.id == target }) ?? to
        tiles.insert(item, at: from < to ? idx + 1 : idx)
    }

    private static func overlaps(_ a: PlacedTile, x: Int, y: Int, w: Int, h: Int) -> Bool {
        a.x < x + w && x < a.x + a.w && a.y < y + h && y < a.y + a.h
    }

    static func rectFree(_ items: [PlacedTile], ignoring id: String?, x: Int, y: Int, w: Int, h: Int) -> Bool {
        for it in items where it.id != id {
            if overlaps(it, x: x, y: y, w: w, h: h) { return false }
        }
        return true
    }

    /// Tauschen: Liegt das Ziel genau auf einer anderen Kachel und passen beide an den neuen Platz,
    /// wechseln sie die Positionen.
    static func swapPlan(_ items: [PlacedTile], moving p: PlacedTile, cols: Int, x: Int, y: Int)
        -> (other: PlacedTile, ox: Int, oy: Int)? {
        let hit = items.filter { $0.id != p.id && overlaps($0, x: x, y: y, w: p.w, h: p.h) }
        guard hit.count == 1, let o = hit.first else { return nil }
        let ox = min(max(p.x, 0), max(cols - o.w, 0))
        let oy = p.y
        let rest = items.filter { $0.id != p.id && $0.id != o.id }
        guard rectFree(rest, ignoring: nil, x: x, y: y, w: p.w, h: p.h),
              rectFree(rest, ignoring: nil, x: ox, y: oy, w: o.w, h: o.h) else { return nil }
        let moved = PlacedTile(cfg: p.cfg, x: x, y: y, w: p.w, h: p.h)
        if overlaps(moved, x: ox, y: oy, w: o.w, h: o.h) { return nil }
        return (other: o, ox: ox, oy: oy)
    }

    /// Nächster freier Platz zur Wunschposition (für das Ablegen beim Verschieben).
    static func nearestFree(_ items: [PlacedTile], ignoring id: String?, cols: Int,
                            w: Int, h: Int, x: Int, y: Int) -> (x: Int, y: Int) {
        let bottom = (items.map { $0.y + $0.h }.max() ?? 0) + h + 1
        var best: (x: Int, y: Int)?
        var bestD = Int.max
        for yy in 0..<bottom {
            for xx in 0...max(cols - w, 0) where rectFree(items, ignoring: id, x: xx, y: yy, w: w, h: h) {
                let d = (xx - x) * (xx - x) + (yy - y) * (yy - y)
                if d < bestD {
                    bestD = d
                    best = (x: xx, y: yy)
                }
            }
        }
        return best ?? (x: 0, y: bottom)
    }

    /// Setzt die sichtbaren Kacheln in ein Raster mit `cols` Spalten. Kacheln mit gespeicherter
    /// Position bleiben dort, alle anderen kommen auf den ersten freien Platz.
    func place(cols: Int, resizing: (id: String, w: Int, h: Int)? = nil) -> (items: [PlacedTile], rows: Int) {
        var out: [PlacedTile] = []
        var auto: [(cfg: TileConfig, w: Int, h: Int)] = []
        for t in tiles where t.visible {
            var tw = t.w
            var th = t.h
            if let o = resizing, o.id == t.id {
                tw = o.w
                th = o.h
            }
            let w = min(max(tw, 1), cols)
            let h = max(th, 1)
            if let p = t.pos?["\(cols)"], p.count == 2 {
                let x = min(max(p[0], 0), cols - w)
                let y = max(p[1], 0)
                if Self.rectFree(out, ignoring: nil, x: x, y: y, w: w, h: h) {
                    out.append(PlacedTile(cfg: t, x: x, y: y, w: w, h: h))
                    continue
                }
            }
            auto.append((cfg: t, w: w, h: h))
        }
        for a in auto {
            var placed = false
            var y = 0
            while !placed {
                for x in 0...(cols - a.w) where Self.rectFree(out, ignoring: nil, x: x, y: y, w: a.w, h: a.h) {
                    out.append(PlacedTile(cfg: a.cfg, x: x, y: y, w: a.w, h: a.h))
                    placed = true
                    break
                }
                y += 1
            }
        }
        return (out, out.map { $0.y + $0.h }.max() ?? 0)
    }

    /// Merkt sich die aktuelle Anordnung für diese Spaltenzahl, damit sich beim Bearbeiten
    /// nichts mehr von allein verschiebt.
    func freeze(_ items: [PlacedTile], cols: Int) {
        var t = tiles
        for it in items {
            guard let i = t.firstIndex(where: { $0.id == it.id }) else { continue }
            var p = t[i].pos ?? [:]
            p["\(cols)"] = [it.x, it.y]
            t[i].pos = p
        }
        tiles = t
    }

    func setPosition(_ id: String, cols: Int, x: Int, y: Int) {
        guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
        var p = tiles[i].pos ?? [:]
        p["\(cols)"] = [x, y]
        tiles[i].pos = p
    }
}

// MARK: - Verschieben per Geste

struct MoveGesture: ViewModifier {
    let active: Bool
    let onMove: (CGSize) -> Void
    let onEnd: (CGSize?) -> Void

    func body(content: Content) -> some View {
        content.overlay {
            if active {
                Color.clear.contentShape(Rectangle()).gesture(drag)
            }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { v in onMove(v.translation) }
            .onEnded { v in onEnd(v.translation) }
    }
}

// MARK: - Startseite

struct DashboardView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var layout: DashboardLayout
    @EnvironmentObject var ap: Appearance
    @State private var moving: MoveState?
    @State private var resize: ResizeState?
    /// Vollbild: Spaltenzahl einfrieren, damit die Kacheln nur größer werden und nicht umspringen.
    @State private var frozenCols: Int?
    @State private var lastCols = 4
    @State private var widthScale: CGFloat = 1
    @State private var showCustomize = false
    @State private var editTile: TileKind?

    struct MoveState {
        var id: String
        var dx: CGFloat
        var dy: CGFloat
    }

    struct ResizeState {
        var id: String
        var startW: Int
        var startH: Int
        var w: Int
        var h: Int
    }

    private let gap: CGFloat = 14
    private let pad: CGFloat = 16
    private var rowH: CGFloat { layout.rowHeight * widthScale }

    private func columns(_ width: CGFloat) -> Int {
        if layout.columnsMode > 0 { return min(layout.columnsMode, 7) }
        if let f = frozenCols { return min(max(f, 2), 7) }
        let n = Int((width - 2 * pad + gap) / (200 + gap))
        return min(max(n, 2), 7)
    }

    /// Merkt sich Spaltenzahl und Zeilen-Skalierung der aktuellen Fensterbreite.
    private func track(_ width: CGFloat) {
        let cols = columns(width)
        if frozenCols == nil { lastCols = cols }
        let innerW = max(width - 2 * pad, 200)
        let unitW = max((innerW - gap * CGFloat(cols - 1)) / CGFloat(cols), 20)
        let s = min(max(unitW / 230, 1), 1.45)
        if abs(s - widthScale) > 0.001 { widthScale = s }
    }

    private func size(w: Int, h: Int, unitW: CGFloat) -> CGSize {
        CGSize(width: CGFloat(w) * unitW + CGFloat(w - 1) * gap,
               height: CGFloat(h) * rowH + CGFloat(h - 1) * gap)
    }

    static func greetingText() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        if h < 11 { return "Guten Morgen" }
        if h < 17 { return "Guten Tag" }
        return "Guten Abend"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            if layout.greeting {
                Text(Self.greetingText()).font(.largeTitle.bold())
                Text(Fmt.day.string(from: Date())).font(.title3).foregroundColor(.secondary)
            } else {
                Text(Fmt.day.string(from: Date())).font(.title2.bold())
            }
        }
        .padding(.horizontal, 4)
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.timetableAt)
            GeometryReader { geo in
                let cols = columns(geo.size.width)
                let ov: (id: String, w: Int, h: Int)? = resize.map { (id: $0.id, w: $0.w, h: $0.h) }
                let placed = layout.place(cols: cols, resizing: ov)
                let innerW = max(geo.size.width - 2 * pad, 200)
                let unitW = max((innerW - gap * CGFloat(cols - 1)) / CGFloat(cols), 20)
                let rows = max(placed.rows, 1) + (layout.editing ? 2 : 0)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        if layout.editing {
                            Text("Bearbeiten: Kacheln frei ziehen oder auf eine andere legen, um zu tauschen (nichts rutscht von allein), über den Stift Name, Farbe und Größe ändern, grüne Ecke unten rechts ziehen: Größe ändern.")
                                .font(.footnote).foregroundColor(.secondary).padding(.horizontal, 4)
                        }
                        Group {
                        ZStack(alignment: .topLeading) {
                            if layout.editing { gridCells(cols: cols, rows: rows, unitW: unitW) }
                            ForEach(placed.items) { p in
                                tile(p, unitW: unitW, cols: cols, items: placed.items)
                                    .frame(width: size(w: p.w, h: p.h, unitW: unitW).width,
                                           height: size(w: p.w, h: p.h, unitW: unitW).height)
                                    .offset(x: CGFloat(p.x) * (unitW + gap) + (moving?.id == p.id ? (moving?.dx ?? 0) : 0),
                                            y: CGFloat(p.y) * (rowH + gap) + (moving?.id == p.id ? (moving?.dy ?? 0) : 0))
                                    .zIndex(resize?.id == p.id || moving?.id == p.id ? 1 : 0)
                            }
                            if let m = moving, let p = placed.items.first(where: { $0.id == m.id }) {
                                ghost(p, m, unitW: unitW, cols: cols, items: placed.items)
                            }
                        }
                        }
                        .frame(width: innerW,
                               height: CGFloat(rows) * rowH + CGFloat(rows - 1) * gap,
                               alignment: .topLeading)
                        if layout.editing { hiddenTiles }
                    }
                    .padding(pad)
                }
                .onAppear { track(geo.size.width) }
                .onChange(of: geo.size.width) { w in track(w) }
            }
        }
        .animation(ap.layoutAnimation, value: layout.tiles)
        .animation(ap.layoutAnimation, value: resize?.w ?? 0)
        .animation(ap.layoutAnimation, value: resize?.h ?? 0)
        .animation(ap.layoutAnimation, value: layout.columnsMode)
        .animation(ap.layoutAnimation, value: layout.rowSize)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in
            frozenCols = lastCols
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
            frozenCols = nil
        }
        .background(GlassBackdrop())
        .sheet(item: $editTile) { k in TileEditSheet(kind: k).environmentObject(layout).glassSheet() }
        .sheet(isPresented: $showCustomize) { DashboardCustomizeSheet().environmentObject(layout) }
        .navigationTitle("Heute")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if layout.editing {
                    Button("Zurücksetzen") { layout.reset() }
                }
                Button { showCustomize = true } label: { Image(systemName: "slider.horizontal.3") }
                    .help("Startseite anpassen")
                Button(layout.editing ? "Fertig" : "Bearbeiten") { layout.editing.toggle() }
                RefreshButton()
            }
        }
    }

    // MARK: Kachel mit Bearbeiten-Elementen

    @ViewBuilder
    private func tile(_ p: PlacedTile, unitW: CGFloat, cols: Int, items: [PlacedTile]) -> some View {
        let editing = layout.editing
        let r = layout.cornerRadius
        TileCard(kind: p.cfg.kind, title: layout.title(p.cfg.kind), tint: layout.tint(p.cfg.kind), radius: r)
            .modifier(MoveGesture(
                active: editing,
                onMove: { t in
                    if moving == nil { layout.freeze(items, cols: cols) }
                    moving = MoveState(id: p.id, dx: t.width, dy: t.height)
                },
                onEnd: { t in
                    if let t {
                        let target = dropTarget(p, MoveState(id: p.id, dx: t.width, dy: t.height),
                                                unitW: unitW, cols: cols, items: items)
                        layout.setPosition(p.id, cols: cols, x: target.x, y: target.y)
                        if let sw = target.swap {
                            layout.setPosition(sw.other.id, cols: cols, x: sw.ox, y: sw.oy)
                        }
                    }
                    moving = nil
                }))
            .overlay {
                if editing {
                    RoundedRectangle(cornerRadius: r, style: .continuous)
                        .stroke(Color.green, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) {
                if editing { controls(p) }
            }
            .overlay(alignment: .bottomTrailing) {
                if editing { resizeHandle(p, unitW: unitW, cols: cols, items: items) }
            }
            .overlay {
                if let rs = resize, rs.id == p.id {
                    Text("\(rs.w) × \(rs.h)")
                        .font(.headline.monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Color.green))
                        .allowsHitTesting(false)
                }
            }
    }

    // MARK: Verschieben

    private func dropTarget(_ p: PlacedTile, _ m: MoveState, unitW: CGFloat, cols: Int,
                            items: [PlacedTile]) -> (x: Int, y: Int, swap: (other: PlacedTile, ox: Int, oy: Int)?) {
        let cx = min(max(p.x + Int((m.dx / (unitW + gap)).rounded()), 0), max(cols - p.w, 0))
        let cy = max(p.y + Int((m.dy / (rowH + gap)).rounded()), 0)
        if let sw = DashboardLayout.swapPlan(items, moving: p, cols: cols, x: cx, y: cy) {
            return (x: cx, y: cy, swap: sw)
        }
        let f = DashboardLayout.nearestFree(items, ignoring: p.id, cols: cols, w: p.w, h: p.h, x: cx, y: cy)
        return (x: f.x, y: f.y, swap: nil)
    }

    private func ghost(_ p: PlacedTile, _ m: MoveState, unitW: CGFloat, cols: Int,
                       items: [PlacedTile]) -> some View {
        let t = dropTarget(p, m, unitW: unitW, cols: cols, items: items)
        let sz = size(w: p.w, h: p.h, unitW: unitW)
        let r = layout.cornerRadius
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .strokeBorder(Color.green, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(Color.green.opacity(0.12)))
                .frame(width: sz.width, height: sz.height)
                .offset(x: CGFloat(t.x) * (unitW + gap), y: CGFloat(t.y) * (rowH + gap))
            if let sw = t.swap {
                let os = size(w: sw.other.w, h: sw.other.h, unitW: unitW)
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .strokeBorder(Color.orange, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(Color.orange.opacity(0.12)))
                    .frame(width: os.width, height: os.height)
                    .offset(x: CGFloat(sw.ox) * (unitW + gap), y: CGFloat(sw.oy) * (rowH + gap))
            }
        }
        .allowsHitTesting(false)
    }

    private func gridCells(cols: Int, rows: Int, unitW: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<(cols * rows), id: \.self) { i in
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.secondary.opacity(0.08))
                    .frame(width: unitW, height: rowH)
                    .offset(x: CGFloat(i % cols) * (unitW + gap), y: CGFloat(i / cols) * (rowH + gap))
            }
        }
        .allowsHitTesting(false)
    }

    private func controls(_ p: PlacedTile) -> some View {
        HStack(spacing: 6) {
            Button { editTile = p.cfg.kind } label: { Image(systemName: "pencil") }
                .help("Name, Farbe und Größe")
            Divider().frame(height: 12)
            Text("B").font(.caption2.bold())
            Button { layout.setSpan(p.id, w: p.cfg.w - 1, h: p.cfg.h) } label: { Image(systemName: "minus") }
                .help("Schmaler")
            Button { layout.setSpan(p.id, w: p.cfg.w + 1, h: p.cfg.h) } label: { Image(systemName: "plus") }
                .help("Breiter")
            Text("H").font(.caption2.bold())
            Button { layout.setSpan(p.id, w: p.cfg.w, h: p.cfg.h - 1) } label: { Image(systemName: "minus") }
                .help("Niedriger")
            Button { layout.setSpan(p.id, w: p.cfg.w, h: p.cfg.h + 1) } label: { Image(systemName: "plus") }
                .help("Höher")
            Divider().frame(height: 12)
            Button { layout.setVisible(p.id, false) } label: { Image(systemName: "eye.slash") }
                .help("Ausblenden")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(6)
    }

    private func resizeHandle(_ p: PlacedTile, unitW: CGFloat, cols: Int, items: [PlacedTile]) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.footnote.bold())
                .foregroundColor(.white)
                .padding(10)
                .background(Circle().fill(Color.green))
                .padding(8)
        }
        .frame(width: 72, height: 72)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { v in
                    if resize == nil { layout.freeze(items, cols: cols) }
                    let st = resize ?? ResizeState(id: p.id, startW: p.w, startH: p.h, w: p.w, h: p.h)
                    let dw = Int((v.translation.width / (unitW + gap)).rounded())
                    let dh = Int((v.translation.height / (rowH + gap)).rounded())
                    var w = min(max(st.startW + dw, 1), max(cols - p.x, 1))
                    var h = min(max(st.startH + dh, 1), 4)
                    // nicht über andere Kacheln hinaus vergrößern
                    while w > st.startW,
                          !DashboardLayout.rectFree(items, ignoring: p.id, x: p.x, y: p.y, w: w, h: st.startH) { w -= 1 }
                    while h > st.startH,
                          !DashboardLayout.rectFree(items, ignoring: p.id, x: p.x, y: p.y, w: w, h: h) { h -= 1 }
                    resize = ResizeState(id: st.id, startW: st.startW, startH: st.startH, w: w, h: h)
                }
                .onEnded { _ in
                    if let rs = resize { layout.setSpan(rs.id, w: rs.w, h: rs.h) }
                    resize = nil
                }
        )
        .help("Größe ziehen")
    }

    private var hiddenTiles: some View {
        let hidden = layout.tiles.filter { !$0.visible }
        return VStack(alignment: .leading, spacing: 8) {
            Text(hidden.isEmpty ? "Alle Kacheln sind sichtbar." : "Ausgeblendet – zum Einblenden tippen:")
                .font(.footnote).foregroundColor(.secondary)
            HStack {
                ForEach(hidden) { c in
                    Button { layout.setVisible(c.id, true) } label: {
                        Label(layout.title(c.kind), systemImage: c.kind.icon)
                    }
                    .glassButtons()
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Kachel bearbeiten

struct TileEditSheet: View {
    let kind: TileKind
    @EnvironmentObject var layout: DashboardLayout
    @Environment(\.dismiss) private var dismiss

    private var cfg: TileConfig? { layout.tiles.first { $0.kind == kind } }

    private var nameBinding: Binding<String> {
        Binding(get: { layout.names[kind.rawValue] ?? "" }, set: { layout.setName(kind, $0) })
    }

    private var widthBinding: Binding<Int> {
        Binding(get: { cfg?.w ?? 1 },
                set: { layout.setSpan(kind.rawValue, w: $0, h: cfg?.h ?? 1) })
    }

    private var heightBinding: Binding<Int> {
        Binding(get: { cfg?.h ?? 1 },
                set: { layout.setSpan(kind.rawValue, w: cfg?.w ?? 1, h: $0) })
    }

    private var visibleBinding: Binding<Bool> {
        Binding(get: { cfg?.visible ?? true }, set: { layout.setVisible(kind.rawValue, $0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField(kind.title, text: nameBinding)
                }
                Section("Größe") {
                    Stepper("Breite: \(cfg?.w ?? 1)", value: widthBinding, in: 1...7)
                    Stepper("Höhe: \(cfg?.h ?? 1)", value: heightBinding, in: 1...4)
                }
                Section("Farbe") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 46))], spacing: 8) {
                        swatch(nil)
                        ForEach(TilePalette.hexes, id: \.self) { swatch($0) }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Toggle("Sichtbar", isOn: visibleBinding)
                }
            }
            .navigationTitle(layout.title(kind))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .frame(minWidth: 380, minHeight: 480)
    }

    private func swatch(_ hex: String?) -> some View {
        let selected = layout.colors[kind.rawValue] == hex
        return Button { layout.setColor(kind, hex) } label: {
            ZStack {
                Circle()
                    .fill(hex.map { Color(hex: $0) } ?? Color.gray.opacity(0.25))
                    .frame(width: 34, height: 34)
                if hex == nil {
                    Text("Auto").font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
                }
                if selected {
                    Circle().strokeBorder(Color.primary, lineWidth: 3).frame(width: 42, height: 42)
                }
            }
            .frame(width: 46, height: 46)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Startseite anpassen

struct DashboardCustomizeSheet: View {
    @EnvironmentObject var layout: DashboardLayout
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ap.backdrop") private var backdrop = false

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.bold()).foregroundColor(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 16)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Startseite anpassen").font(.title2.bold())
                Spacer()
                Button("Fertig") { dismiss() }.glassButtons(prominent: true).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            ScrollView {
                GlassContainer(spacing: 16) {
                    VStack(spacing: 14) {
                        group("Raster") {
                            Picker("Spalten", selection: $layout.columnsMode) {
                                Text("Automatisch").tag(0)
                                ForEach(1...7, id: \.self) { Text("\($0)").tag($0) }
                            }
                            Picker("Zeilenhöhe", selection: $layout.rowSize) {
                                Text("Flach").tag(0)
                                Text("Mittel").tag(1)
                                Text("Hoch").tag(2)
                            }
                            .pickerStyle(.segmented)
                        }
                        group("Aussehen") {
                            Picker("Stil", selection: $layout.style) {
                                Text("Bunt").tag(0)
                                Text("Einfarbig").tag(1)
                            }
                            .pickerStyle(.segmented)
                            Picker("Ecken", selection: $layout.radius) {
                                Text("Eckig").tag(0)
                                Text("Rund").tag(1)
                                Text("Sehr rund").tag(2)
                            }
                            .pickerStyle(.segmented)
                            Toggle("Begrüßung anzeigen", isOn: $layout.greeting)
                            Toggle("Farbverlauf im Hintergrund", isOn: $backdrop)
                        }
                        Button("Alles zurücksetzen", role: .destructive) { layout.resetAll() }
                            .glassButtons()
                    }
                    .padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 520)
        .glassSheet()
    }
}

// MARK: - Kachelinhalt

struct TileCard: View {
    let kind: TileKind
    var title: String? = nil
    var tint: Color? = nil
    var radius: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title ?? kind.title, systemImage: kind.icon)
                .font(.subheadline.bold()).foregroundColor(tint ?? .secondary)
            ScrollView(.vertical, showsIndicators: false) {
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(radius > 20 ? 18 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(tint: tint, cornerRadius: radius)
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .now: NowTile()
        case .today: TodayTile()
        case .subs: SubsTile()
        case .events: EventsTile()
        case .homework: HomeworkTile()
        case .exams: ExamsTile()
        case .messages: MessagesTile()
        case .week: WeekTile()
        }
    }
}

private func emptyText(_ s: String) -> some View {
    Text(s).foregroundColor(.secondary).font(.callout)
}

struct NowTile: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let t = model.snapshot.timetable {
            let ls = PlanLogic.lessons(t, own: true, day: PlanLogic.todayIndex)
            let nowMin = PlanLogic.nowMin
            let current = ls.first { $0.startMin <= nowMin && nowMin < $0.endMin }
            let next = ls.first { $0.startMin > nowMin }
            if let l = current ?? next {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(current != nil ? "Jetzt" : "Als Nächstes").font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        if current != nil { NowBadge() }
                    }
                    Text(l.name).font(.title2.bold())
                    Text([Fmt.minutes(l.startMin) + " – " + Fmt.minutes(l.endMin), l.room, l.teacher]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .foregroundColor(.secondary)
                    if current != nil {
                        ProgressView(value: Double(nowMin - l.startMin),
                                     total: Double(max(l.endMin - l.startMin, 1)))
                        Text("noch \(l.endMin - nowMin) Min.").font(.footnote).foregroundColor(.secondary)
                    } else {
                        Text("in \(l.startMin - nowMin) Min.").font(.footnote).foregroundColor(.secondary)
                    }
                }
            } else {
                emptyText(ls.isEmpty ? "Heute kein Unterricht." : "Heute ist der Unterricht vorbei.")
            }
        } else {
            emptyText("Noch keine Daten.")
        }
    }
}

struct TodayTile: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var ap: Appearance

    var body: some View {
        if let t = model.snapshot.timetable {
            let ls = PlanLogic.lessons(t, own: true, day: PlanLogic.todayIndex)
            let subs = ap.subsInPlan ? model.snapshot.substitutions : []
            if ls.isEmpty {
                emptyText("Heute kein Unterricht.")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(ls) { l in
                        LessonCard(l: l, st: PlanLogic.state(l, dayIndex: PlanLogic.todayIndex, t, subs),
                                   now: PlanLogic.isNow(l, dayIndex: PlanLogic.todayIndex),
                                   flat: true, dim: ap.dimCancelled)
                    }
                }
            }
        } else {
            emptyText("Noch keine Daten.")
        }
    }
}

struct SubsTile: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let key = Fmt.key.string(from: Date())
        let subs = model.snapshot.substitutions.filter { $0.date == key }
        if subs.isEmpty {
            emptyText("Keine Vertretung heute.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(subs) { s in SubstitutionCard(s: s, flat: true) }
            }
        }
    }
}

struct EventsTile: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let start = Calendar.current.startOfDay(for: Date())
        let ev = Array((model.snapshot.events ?? []).filter { $0.end >= start }.prefix(6))
        if ev.isEmpty {
            emptyText("Keine anstehenden Termine.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(ev) { e in EventCard(event: e, flat: true) }
            }
        }
    }
}

struct HomeworkTile: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let open = (model.snapshot.homework ?? []).filter { !$0.done }
        if open.isEmpty {
            emptyText("Keine offenen Hausaufgaben.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(open.prefix(8))) { h in HomeworkCard(h: h, flat: true) }
            }
        }
    }
}

struct ExamsTile: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let start = Calendar.current.startOfDay(for: Date())
        let up = (model.snapshot.exams ?? []).filter { $0.date >= start }
        if up.isEmpty {
            emptyText("Keine anstehenden Klausuren.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(up.prefix(6))) { e in ExamCard(e: e, tint: .red, flat: true) }
            }
        }
    }
}

struct MessagesTile: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let all = (model.snapshot.messages ?? []).filter { !$0.hidden }
        let unread = all.filter { $0.unread }
        let shown = Array((unread.isEmpty ? all : unread).prefix(6))
        if all.isEmpty {
            emptyText("Keine Nachrichten.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(unread.isEmpty ? "Keine ungelesenen Nachrichten" : "\(unread.count) ungelesen")
                    .font(.caption.bold()).foregroundColor(.secondary)
                ForEach(shown) { m in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.title).font(m.unread ? .headline : .body).lineLimit(2)
                        Text(m.sender + " · " + m.date).font(.caption).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .card(flat: true, tint: m.unread ? .accentColor : nil)
                }
            }
        }
    }
}

struct WeekTile: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var ap: Appearance

    var body: some View {
        if let t = model.snapshot.timetable {
            ScrollView(.horizontal, showsIndicators: false) {
                WeekGrid(t: t, subs: ap.subsInPlan ? model.snapshot.substitutions : [],
                         own: true, flat: true, colWidth: 190, showNow: false, dim: ap.dimCancelled)
            }
        } else {
            emptyText("Noch keine Daten.")
        }
    }
}
