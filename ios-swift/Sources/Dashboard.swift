import SwiftUI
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

struct TileConfig: Codable, Identifiable, Equatable {
    var kind: TileKind
    var w: Int
    var h: Int
    var visible: Bool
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

    init() {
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

    func reset() { tiles = Self.defaults }

    func setVisible(_ id: String, _ v: Bool) {
        guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
        tiles[i].visible = v
    }

    func setSpan(_ id: String, w: Int, h: Int) {
        guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
        tiles[i].w = min(max(w, 1), 4)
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

    /// Setzt die sichtbaren Kacheln in ein Raster mit `cols` Spalten
    /// (jede Kachel kommt dorthin, wo sie am höchsten sitzen kann).
    func place(cols: Int) -> (items: [PlacedTile], rows: Int) {
        var heights = Array(repeating: 0, count: cols)
        var out: [PlacedTile] = []
        for t in tiles where t.visible {
            let w = min(max(t.w, 1), cols)
            let h = max(t.h, 1)
            var bestX = 0
            var bestY = Int.max
            for x in 0...(cols - w) {
                let y = heights[x..<(x + w)].max() ?? 0
                if y < bestY {
                    bestY = y
                    bestX = x
                }
            }
            for i in bestX..<(bestX + w) { heights[i] = bestY + h }
            out.append(PlacedTile(cfg: t, x: bestX, y: bestY, w: w, h: h))
        }
        return (out, heights.max() ?? 0)
    }
}

// MARK: - Ziehen und Ablegen

@MainActor
struct TileDrop: DropDelegate {
    let target: String
    @Binding var dragging: String?
    let layout: DashboardLayout

    func dropEntered(info: DropInfo) {
        if let d = dragging, d != target { layout.move(d, before: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

struct EditDrag: ViewModifier {
    let active: Bool
    let id: String
    @Binding var dragging: String?
    let layout: DashboardLayout

    func body(content: Content) -> some View {
        if active {
            content
                .onDrag {
                    dragging = id
                    return NSItemProvider(object: id as NSString)
                }
                .onDrop(of: [UTType.text], delegate: TileDrop(target: id, dragging: $dragging, layout: layout))
        } else {
            content
        }
    }
}

// MARK: - Startseite

struct DashboardView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var layout: DashboardLayout
    @EnvironmentObject var ap: Appearance
    @State private var dragging: String?
    @State private var resize: ResizeState?
    @State private var showSettings = false

    struct ResizeState {
        var id: String
        var w: Int
        var h: Int
    }

    private let gap: CGFloat = 14
    private let rowH: CGFloat = 140
    private let pad: CGFloat = 16

    private func columns(_ width: CGFloat) -> Int { width < 560 ? 2 : (width < 900 ? 3 : 4) }

    private func size(w: Int, h: Int, unitW: CGFloat) -> CGSize {
        CGSize(width: CGFloat(w) * unitW + CGFloat(w - 1) * gap,
               height: CGFloat(h) * rowH + CGFloat(h - 1) * gap)
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.timetableAt)
            GeometryReader { geo in
                let cols = columns(geo.size.width)
                let placed = layout.place(cols: cols)
                let innerW = max(geo.size.width - 2 * pad, 200)
                let unitW = (innerW - gap * CGFloat(cols - 1)) / CGFloat(cols)
                let rows = max(placed.rows, 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(Fmt.day.string(from: Date())).font(.title2.bold()).padding(.horizontal, 4)
                        if layout.editing {
                            Text("Bearbeiten: Kacheln gedrückt halten und ziehen, über das Menü ⋯ verschieben, Größe ändern oder ausblenden, am grünen Eck-Symbol in Breite und Höhe ziehen.")
                                .font(.footnote).foregroundColor(.secondary).padding(.horizontal, 4)
                        }
                        ZStack(alignment: .topLeading) {
                            ForEach(placed.items) { p in
                                tile(p, unitW: unitW, cols: cols)
                                    .frame(width: size(w: p.w, h: p.h, unitW: unitW).width,
                                           height: size(w: p.w, h: p.h, unitW: unitW).height)
                                    .offset(x: CGFloat(p.x) * (unitW + gap), y: CGFloat(p.y) * (rowH + gap))
                                    .zIndex(resize?.id == p.id || dragging == p.id ? 1 : 0)
                            }
                        }
                        .frame(width: innerW,
                               height: CGFloat(rows) * rowH + CGFloat(rows - 1) * gap,
                               alignment: .topLeading)
                        if layout.editing { hiddenTiles }
                    }
                    .padding(pad)
                }
            }
        }
        .animation(ap.layoutAnimation, value: layout.tiles)
        .background(GlassBackdrop())
        .refreshable { await model.refresh() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .navigationTitle("Heute")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if layout.editing {
                    Button("Zurücksetzen") { layout.reset() }
                }
                Button(layout.editing ? "Fertig" : "Bearbeiten") { layout.editing.toggle() }
            }
        }
    }

    // MARK: Kachel mit Bearbeiten-Elementen

    @ViewBuilder
    private func tile(_ p: PlacedTile, unitW: CGFloat, cols: Int) -> some View {
        let editing = layout.editing
        TileCard(kind: p.cfg.kind)
            .overlay {
                if editing {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.green, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) {
                if editing { controls(p, cols: cols) }
            }
            .overlay(alignment: .bottomTrailing) {
                if editing { resizeHandle(p, unitW: unitW, cols: cols) }
            }
            .overlay(alignment: .topLeading) {
                if let r = resize, r.id == p.id {
                    let s = size(w: r.w, h: r.h, unitW: unitW)
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.green, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.green.opacity(0.10)))
                        .frame(width: s.width, height: s.height)
                        .allowsHitTesting(false)
                }
            }
            .modifier(EditDrag(active: editing, id: p.id, dragging: $dragging, layout: layout))
    }

    private func controls(_ p: PlacedTile, cols: Int) -> some View {
        Menu {
            Button { layout.shift(p.id, by: -1) } label: { Label("Nach vorn", systemImage: "chevron.left") }
            Button { layout.shift(p.id, by: 1) } label: { Label("Nach hinten", systemImage: "chevron.right") }
            Divider()
            Button { layout.setSpan(p.id, w: p.cfg.w + 1, h: p.cfg.h) } label: { Label("Breiter", systemImage: "plus") }
            Button { layout.setSpan(p.id, w: p.cfg.w - 1, h: p.cfg.h) } label: { Label("Schmaler", systemImage: "minus") }
            Button { layout.setSpan(p.id, w: p.cfg.w, h: p.cfg.h + 1) } label: { Label("Höher", systemImage: "plus") }
            Button { layout.setSpan(p.id, w: p.cfg.w, h: p.cfg.h - 1) } label: { Label("Niedriger", systemImage: "minus") }
            Divider()
            Button(role: .destructive) { layout.setVisible(p.id, false) } label: {
                Label("Ausblenden", systemImage: "eye.slash")
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.title3)
                .foregroundColor(.green)
                .padding(8)
        }
    }

    private func resizeHandle(_ p: PlacedTile, unitW: CGFloat, cols: Int) -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.caption.bold())
            .foregroundColor(.white)
            .padding(7)
            .background(Circle().fill(Color.green))
            .padding(6)
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { v in
                        let dw = Int((v.translation.width / (unitW + gap)).rounded())
                        let dh = Int((v.translation.height / (rowH + gap)).rounded())
                        resize = ResizeState(id: p.id,
                                             w: min(max(p.w + dw, 1), cols),
                                             h: min(max(p.h + dh, 1), 4))
                    }
                    .onEnded { _ in
                        if let r = resize { layout.setSpan(r.id, w: r.w, h: r.h) }
                        resize = nil
                    }
            )
            
    }

    private var hiddenTiles: some View {
        let hidden = layout.tiles.filter { !$0.visible }
        return VStack(alignment: .leading, spacing: 8) {
            Text(hidden.isEmpty ? "Alle Kacheln sind sichtbar." : "Ausgeblendet – zum Einblenden tippen:")
                .font(.footnote).foregroundColor(.secondary)
            HStack {
                ForEach(hidden) { c in
                    Button { layout.setVisible(c.id, true) } label: {
                        Label(c.kind.title, systemImage: c.kind.icon)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Kachelinhalt

struct TileCard: View {
    let kind: TileKind

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(kind.title, systemImage: kind.icon)
                .font(.subheadline.bold()).foregroundColor(.secondary)
            ScrollView(.vertical, showsIndicators: false) {
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(cornerRadius: 18)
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
