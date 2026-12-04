import SwiftUI

// MARK: - Fachfarben

enum SubjectPalette {
    /// Stabile Farbe pro Fach (nicht `hashValue`, das ändert sich bei jedem Start).
    static func color(_ name: String) -> Color {
        let key = (name.split(separator: " ").first.map(String.init) ?? name).uppercased()
        var h: UInt32 = 5381
        for u in key.unicodeScalars { h = h &* 33 &+ u.value }
        return Color(hue: Double(h % 360) / 360, saturation: 0.55, brightness: 0.85)
    }
}

// MARK: - Zeigerhilfe (iPad-Maus/Trackpad, Mac)

struct HoverLift: ViewModifier {
    #if os(macOS)
    @State private var hovering = false
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content.hoverEffect(.highlight)
        #else
        content
            .scaleEffect(hovering ? 1.02 : 1)
            .shadow(color: .black.opacity(hovering ? 0.18 : 0), radius: 5, y: 2)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
        #endif
    }
}

// MARK: - Block einer Stunde

struct LessonBlock: View {
    let l: Lesson
    let st: LessonState
    var now = false
    var compact = false
    var dim = true

    private var base: Color {
        switch st {
        case .cancelled: return .red
        case .changed: return .orange
        case .normal: return SubjectPalette.color(l.name)
        }
    }

    private var detail: String {
        switch st {
        case .changed(let s):
            return compact ? s.raum : [s.fach, s.vertreter.isEmpty ? "" : "Vertr. \(s.vertreter)", s.raum]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        case .cancelled: return "Entfällt"
        case .normal:
            return compact ? l.room : [l.room, l.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    var body: some View {
        let cancelled = PlanLogic.isCancelled(st)
        HStack(spacing: 0) {
            Rectangle().fill(base).frame(width: compact ? 3 : 4)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(l.name).font(compact ? .caption2.bold() : .subheadline.bold())
                        .strikethrough(cancelled).lineLimit(1)
                    if !l.badge.isEmpty && !compact {
                        Text(l.badge).font(.caption2.bold()).padding(.horizontal, 4)
                            .background(Capsule().fill(base.opacity(0.3)))
                    }
                    Spacer(minLength: 0)
                    if now && !compact { Text("Jetzt").font(.caption2.bold()).foregroundColor(.green) }
                }
                Text(detail).font(compact ? .system(size: 9) : .caption)
                    .foregroundColor(cancelled ? .red : (isChanged ? .orange : .secondary))
                    .lineLimit(1)
            }
            .padding(.horizontal, compact ? 3 : 8).padding(.vertical, 3)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(base.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(now ? Color.green : Color.clear, lineWidth: 2))
        .opacity(cancelled && dim ? 0.6 : 1)
        .modifier(HoverLift())
    }

    private var isChanged: Bool {
        if case .changed = st { return true }
        return false
    }
}

// MARK: - Zeitraster (eine oder mehrere Tagesspalten)

struct TimeGrid: View {
    let t: Timetable
    let subs: [Substitution]
    let own: Bool
    let days: [Int]
    var scale: CGFloat = 1.1          // Punkte pro Minute
    var compact = false
    var dim = true
    var showDayHeaders = false
    var onPick: (Lesson, Int) -> Void = { _, _ in }

    private var axisW: CGFloat { compact ? 22 : 42 }

    /// Länge des Zeitrasters in Minuten (für "an die Fensterhöhe anpassen").
    var minutes: Int { span.end - span.start }

    private var span: (start: Int, end: Int) {
        var s = t.rows.map(\.startMin).min() ?? 480
        var e = t.rows.map(\.endMin).max() ?? 840
        for d in days {
            for l in PlanLogic.lessons(t, own: own, day: d) { s = min(s, l.startMin); e = max(e, l.endMin) }
        }
        return (s, e)
    }

    private func date(_ d: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: d, to: PlanLogic.monday(t)) ?? Date()
    }

    var body: some View {
        let sp = span
        let height = CGFloat(sp.end - sp.start) * scale
        VStack(spacing: 4) {
            if showDayHeaders {
                HStack(spacing: 0) {
                    Color.clear.frame(width: axisW, height: 1)
                    ForEach(days, id: \.self) { d in
                        let today = d == PlanLogic.todayIndex
                        VStack(spacing: 0) {
                            Text(compact ? dayShort[d] : dayNames[d]).font(.caption.bold())
                            Text("\(Calendar.current.component(.day, from: date(d)))")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        .foregroundColor(today ? .accentColor : .primary)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            HStack(alignment: .top, spacing: 0) {
                axis(sp, height)
                ForEach(days, id: \.self) { d in column(d, sp, height) }
            }
        }
    }

    private func axis(_ sp: (start: Int, end: Int), _ height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(t.rows, id: \.rowIndex) { r in
                VStack(spacing: 0) {
                    Text(r.label.filter(\.isNumber).isEmpty ? r.label : r.label.filter(\.isNumber))
                        .font(.caption.bold())
                    if !compact {
                        Text(Fmt.minutes(r.startMin)).font(.system(size: 9)).foregroundColor(.secondary)
                    }
                }
                .frame(width: axisW, height: CGFloat(r.endMin - r.startMin) * scale, alignment: .top)
                .offset(y: CGFloat(r.startMin - sp.start) * scale)
            }
        }
        .frame(width: axisW, height: height, alignment: .topLeading)
    }

    private struct PlacedLane: Identifiable {
        let l: Lesson
        let lane: Int
        let lanes: Int
        var id: String { l.id + "|\(l.startMin)" }
    }

    /// Verteilt Stunden, die sich zeitlich überschneiden, auf nebeneinanderliegende Spuren.
    private func lanes(_ ls: [Lesson]) -> [PlacedLane] {
        var out: [PlacedLane] = []
        var cluster: [(Lesson, Int)] = []
        var laneEnds: [Int] = []
        var clusterEnd = Int.min
        func flush() {
            let n = max(laneEnds.count, 1)
            for (l, lane) in cluster { out.append(PlacedLane(l: l, lane: lane, lanes: n)) }
            cluster = []
            laneEnds = []
        }
        for l in ls {
            if l.startMin >= clusterEnd {
                flush()
                clusterEnd = l.endMin
            } else {
                clusterEnd = max(clusterEnd, l.endMin)
            }
            var lane = laneEnds.count
            for (i, e) in laneEnds.enumerated() where e <= l.startMin {
                lane = i
                break
            }
            if lane == laneEnds.count { laneEnds.append(l.endMin) } else { laneEnds[lane] = l.endMin }
            cluster.append((l, lane))
        }
        flush()
        return out
    }

    private func column(_ d: Int, _ sp: (start: Int, end: Int), _ height: CGFloat) -> some View {
        let ls = PlanLogic.lessons(t, own: own, day: d)
        let isToday = d == PlanLogic.todayIndex
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(isToday ? Color.accentColor.opacity(0.07) : Color.clear)
            Rectangle().fill(Color.secondary.opacity(0.12)).frame(width: 0.5)
            ForEach(t.rows, id: \.rowIndex) { r in
                Rectangle().fill(Color.secondary.opacity(0.15)).frame(height: 0.5)
                    .offset(y: CGFloat(r.startMin - sp.start) * scale)
            }
            // Überschneidende Stunden stehen nebeneinander statt übereinander
            GeometryReader { geo in
                ForEach(lanes(ls)) { p in
                    let w = geo.size.width / CGFloat(p.lanes)
                    LessonBlock(l: p.l, st: PlanLogic.state(p.l, dayIndex: d, t, subs),
                                now: PlanLogic.isNow(p.l, dayIndex: d), compact: compact || p.lanes > 1, dim: dim)
                        .frame(width: max(w - 3, 10),
                               height: max(CGFloat(p.l.endMin - p.l.startMin) * scale - 3, 18))
                        .offset(x: CGFloat(p.lane) * w + 1.5,
                                y: CGFloat(p.l.startMin - sp.start) * scale + 1.5)
                        .onTapGesture { onPick(p.l, d) }
                }
            }
            if d == PlanLogic.todayIndex {
                TimelineView(.everyMinute) { _ in
                    let m = PlanLogic.nowMin
                    if m >= sp.start && m <= sp.end {
                        HStack(spacing: 0) {
                            Circle().fill(Color.red).frame(width: 7, height: 7)
                            Rectangle().fill(Color.red).frame(height: 1.5)
                        }
                        .offset(y: CGFloat(m - sp.start) * scale - 3.5)
                        .allowsHitTesting(false)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
    }
}

// MARK: - Ausgeblendete Stunden

struct HiddenLessonsSheet: View {
    @EnvironmentObject var ap: Appearance
    @Environment(\.dismiss) private var dismiss

    #if os(macOS)
    private static let minW: CGFloat = 400
    private static let minH: CGFloat = 340
    #else
    private static let minW: CGFloat = 0
    private static let minH: CGFloat = 0
    #endif

    var body: some View {
        NavigationStack {
            List {
                if ap.hiddenLessons.isEmpty {
                    Text("Es sind keine Stunden ausgeblendet.").foregroundColor(.secondary)
                }
                ForEach(ap.hiddenLessons, id: \.self) { k in
                    HStack {
                        Text(HiddenLessons.label(k))
                        Spacer()
                        Button("Einblenden") { ap.showLesson(k) }.buttonStyle(.borderless)
                    }
                }
                if ap.hiddenLessons.count > 1 {
                    Button("Alle einblenden", role: .destructive) { ap.hiddenLessons = [] }
                }
            }
            .navigationTitle("Ausgeblendete Stunden")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .frame(minWidth: Self.minW, minHeight: Self.minH)
    }
}

// MARK: - Detail

struct PickedLesson: Identifiable {
    let l: Lesson
    let day: Int
    var id: String { "\(day)-\(l.id)" }
}

struct LessonDetail: View {
    let p: PickedLesson
    let t: Timetable
    let st: LessonState
    @EnvironmentObject var ap: Appearance
    @Environment(\.dismiss) private var dismiss

    private func row(_ icon: String, _ text: String, _ color: Color = .primary) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 24).foregroundColor(.secondary)
            Text(text).foregroundColor(color)
            Spacer(minLength: 0)
        }
    }

    var body: some View {
        let l = p.l
        let d = Calendar.current.date(byAdding: .day, value: p.day, to: PlanLogic.monday(t)) ?? Date()
        let hours = PlanLogic.hourNumbers(l, t)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 3).fill(SubjectPalette.color(l.name)).frame(width: 6, height: 34)
                Text(l.name).font(.title2.bold())
                if !l.badge.isEmpty { Text("\(l.badge)-Woche").font(.caption.bold()).foregroundColor(.secondary) }
            }
            row("calendar", Fmt.day.string(from: d))
            row("clock", "\(Fmt.minutes(l.startMin)) – \(Fmt.minutes(l.endMin))"
                + (hours.isEmpty ? "" : " · Stunde \(hours.map(String.init).joined(separator: "–"))"))
            if !l.room.isEmpty { row("mappin.and.ellipse", "Raum \(l.room)") }
            if !l.teacher.isEmpty { row("person", l.teacher) }
            switch st {
            case .cancelled: row("xmark.circle.fill", "Entfällt", .red)
            case .changed(let s):
                row("arrow.triangle.2.circlepath", [s.art, s.fach, s.vertreter.isEmpty ? "" : "Vertr. \(s.vertreter)", s.raum.isEmpty ? "" : "Raum \(s.raum)"]
                    .filter { !$0.isEmpty }.joined(separator: " · "), .orange)
                if !s.hinweis.isEmpty { row("text.bubble", s.hinweis) }
            case .normal: EmptyView()
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    ap.hideLesson(HiddenLessons.slotKey(l, day: p.day))
                    dismiss()
                } label: { Label("Nur diese Stunde ausblenden", systemImage: "eye.slash") }
                Button {
                    ap.hideLesson(HiddenLessons.courseKey(l))
                    dismiss()
                } label: { Label("\(l.name) immer ausblenden", systemImage: "eye.slash.fill") }
            }
            .buttonStyle(.bordered)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - Stundenplan

struct TimetableView: View {
    enum Mode { case day, week }

    @EnvironmentObject var model: AppModel
    @EnvironmentObject var ap: Appearance
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var day = min(max(Calendar.current.component(.weekday, from: Date()) + 5, 0) % 7, 4)
    @State private var mode: Mode?
    @State private var useOwn = true
    @State private var shareFile: URL?
    @State private var shareError: String?
    @State private var picked: PickedLesson?
    @State private var showHidden = false

    private var tt: Timetable? { model.snapshot.timetable }
    private var subs: [Substitution] { ap.subsInPlan ? model.snapshot.substitutions : [] }
    private var effMode: Mode { mode ?? (sizeClass == .regular ? .week : .day) }

    private func own(_ t: Timetable) -> Bool { useOwn && t.own != nil }

    // Tagesleiste mit Datum
    private func strip(_ t: Timetable, _ count: Int) -> some View {
        let monday = PlanLogic.monday(t)
        return HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { d in
                let date = Calendar.current.date(byAdding: .day, value: d, to: monday) ?? monday
                let sel = d == day
                let today = d == PlanLogic.todayIndex
                Button { withAnimation(.easeInOut(duration: 0.2)) { day = d } } label: {
                    VStack(spacing: 2) {
                        Text(dayShort[d]).font(.caption2.bold())
                        Text("\(Calendar.current.component(.day, from: date))").font(.headline)
                        Circle().fill(today ? (sel ? Color.white : Color.accentColor) : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .foregroundColor(sel ? .white : .primary)
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(sel ? Color.accentColor : Color.gray.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal).padding(.vertical, 6)
    }

    // Pfeiltasten wechseln den Tag (Hardware-Tastatur)
    private func keyShortcuts(_ count: Int) -> some View {
        HStack {
            Button("") { day = max(day - 1, 0) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { day = min(day + 1, count - 1) }.keyboardShortcut(.rightArrow, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    // Zusammenfassung eines Tages
    private func summary(_ t: Timetable, _ d: Int) -> some View {
        let ls = PlanLogic.lessons(t, own: own(t), day: d)
        let states = ls.map { PlanLogic.state($0, dayIndex: d, t, subs) }
        let cancelled = states.filter { PlanLogic.isCancelled($0) }.count
        let changed = states.filter { if case .changed = $0 { return true } else { return false } }.count
        return HStack(spacing: 10) {
            if let f = ls.first, let e = ls.last {
                Text("\(ls.count) Stunden · \(Fmt.minutes(f.startMin))–\(Fmt.minutes(e.endMin))")
                    .font(.subheadline).foregroundColor(.secondary)
            } else {
                Text("Keine Stunden").font(.subheadline).foregroundColor(.secondary)
            }
            if cancelled > 0 { Label("\(cancelled) Entfall", systemImage: "xmark.circle").font(.caption.bold()).foregroundColor(.red) }
            if changed > 0 { Label("\(changed) Änderung", systemImage: "arrow.triangle.2.circlepath").font(.caption.bold()).foregroundColor(.orange) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal).padding(.bottom, 4)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StatusBanner(date: model.snapshot.timetableAt)
                if let t = tt {
                    let count = PlanLogic.dayCount(t, own: own(t))
                    if effMode == .week {
                        GeometryReader { geo in
                            let days = Array(0..<count)
                            let regular = sizeClass == .regular
                            let minutes = TimeGrid(t: t, subs: subs, own: own(t), days: days).minutes
                            // iPad: Raster füllt die Höhe (kein Scrollen nötig), iPhone: feste Größe
                            let fit = (geo.size.height - 64) / CGFloat(max(minutes, 1))
                            let scale = regular ? min(max(fit, 1.0), 2.8) : 0.95
                            ScrollView {
                                TimeGrid(t: t, subs: subs, own: own(t), days: days,
                                         scale: scale,
                                         compact: !regular, dim: ap.dimCancelled,
                                         showDayHeaders: true) { l, d in picked = PickedLesson(l: l, day: d) }
                                    .padding(.horizontal, regular ? 12 : 6).padding(.vertical, 8)
                            }
                        }
                    } else {
                        strip(t, count)
                        summary(t, day)
                        keyShortcuts(count)
                        TabView(selection: $day) {
                            ForEach(0..<count, id: \.self) { d in
                                ScrollView {
                                    TimeGrid(t: t, subs: subs, own: own(t), days: [d], scale: 1.15,
                                             compact: false, dim: ap.dimCancelled) { l, d in
                                        picked = PickedLesson(l: l, day: d)
                                    }
                                    .padding(.horizontal).padding(.vertical, 8)
                                }
                                .tag(d)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                    }
                    if let e = shareError {
                        Text(e).font(.footnote).foregroundColor(.red).padding(.bottom, 6)
                    }
                } else {
                    Spacer()
                    if model.loading { ProgressView("Lade Stundenplan …") }
                    else { Text("Noch keine Daten.").foregroundColor(.secondary) }
                    Spacer()
                }
            }
            .background(GlassBackdrop())
            .navigationTitle(tt.map { $0.weekBadge.isEmpty ? "Stundenplan" : "Stundenplan · \($0.weekBadge)" } ?? "Stundenplan")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if tt?.own != nil {
                        Picker("Plan", selection: $useOwn) {
                            Text("Mein Plan").tag(true)
                            Text("Alle").tag(false)
                        }.pickerStyle(.menu)
                    }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if tt != nil {
                        Button { mode = effMode == .week ? .day : .week } label: {
                            Image(systemName: effMode == .week ? "calendar.day.timeline.left" : "rectangle.grid.3x2")
                        }
                        if !ap.hiddenLessons.isEmpty {
                            Button { showHidden = true } label: { Image(systemName: "eye.slash") }
                        }
                        Button { shareImage() } label: { Image(systemName: "square.and.arrow.up") }
                    }
                    Button { Task { await model.refresh() } } label: {
                        if model.loading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }
                }
            }
            .refreshable { await model.refresh() }
            .sheet(isPresented: Binding(get: { shareFile != nil }, set: { if !$0 { shareFile = nil } })) {
                if let f = shareFile { ShareSheet(items: [f]) }
            }
            .sheet(item: $picked) { p in
                if let t = tt {
                    LessonDetail(p: p, t: t, st: PlanLogic.state(p.l, dayIndex: p.day, t, subs))
                        .environmentObject(ap)
                        .presentationDetents([.medium, .large])
                }
            }
            .sheet(isPresented: $showHidden) {
                HiddenLessonsSheet().environmentObject(ap)
            }
        }
    }

    @MainActor
    private func shareImage() {
        guard let t = tt else { return }
        shareError = nil
        let renderer = ImageRenderer(content: WeekImageView(
            t: t, subs: subs, own: own(t), dim: ap.dimCancelled, accent: ap.accent))
        renderer.scale = 3
        guard let img = renderer.uiImage, let png = img.pngData() else {
            shareError = "Bild konnte nicht erstellt werden."
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Stundenplan.png")
        do {
            try png.write(to: url, options: .atomic)
            shareFile = url
        } catch {
            shareError = "Bild konnte nicht gespeichert werden."
        }
    }
}
