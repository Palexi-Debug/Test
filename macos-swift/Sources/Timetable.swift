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

