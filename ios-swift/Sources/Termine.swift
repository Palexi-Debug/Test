import SwiftUI

// MARK: - Termine (Agenda, Monat, Fehlzeiten) – aufgebaut wie der neue Kalender auf Android

struct EventsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case agenda = "Agenda", month = "Monat", absences = "Fehlzeiten"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .agenda: return "list.bullet.rectangle"
            case .month: return "calendar"
            case .absences: return "person.crop.circle.badge.clock"
            }
        }
    }

    @EnvironmentObject var model: AppModel
    @AppStorage("events.tab") private var tabRaw = Tab.agenda.rawValue
    @State private var focused = Date()
    @State private var selected = Date()
    @State private var query = ""
    @State private var opened: CalEvent?

    private var tab: Tab { Tab(rawValue: tabRaw) ?? .agenda }
    private let cal = Calendar.current

    private var events: [CalEvent] { model.snapshot.events ?? [] }

    private func overlaps(_ e: CalEvent, _ day: Date) -> Bool {
        let d0 = cal.startOfDay(for: day)
        guard let d1 = cal.date(byAdding: .day, value: 1, to: d0) else { return false }
        let end = e.end > e.start ? e.end : e.start
        return e.start < d1 && (end > d0 || cal.isDate(e.start, inSameDayAs: d0))
    }

    private func events(on day: Date) -> [CalEvent] {
        events.filter { overlaps($0, day) }.sorted { $0.start < $1.start }
    }

    private func dayLabel(_ d: Date) -> String {
        let diff = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: d)).day ?? 0
        let base = Fmt.day.string(from: d)
        if diff == 0 { return "Heute · " + base }
        if diff == 1 { return "Morgen · " + base }
        return base
    }

    private var searchResults: [CalEvent] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return events.filter {
            [$0.title, $0.place, $0.category, $0.description].joined(separator: " ").lowercased().contains(q)
        }.sorted { $0.start > $1.start }
    }

    var body: some View {
        NavigationStack { content }
    }

    private var content: some View {
        VStack(spacing: 0) {
            StatusBanner(date: tab == .absences ? model.snapshot.learnAt : model.snapshot.eventsAt)
            Picker("", selection: $tabRaw) {
                ForEach(Tab.allCases) { t in Label(t.rawValue, systemImage: t.icon).tag(t.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.top, 10).padding(.bottom, 6)

            if !query.trimmingCharacters(in: .whitespaces).isEmpty && tab != .absences {
                searchList
            } else {
                switch tab {
                case .agenda: agenda
                case .month: month
                case .absences: AbsencesView()
                }
            }
        }
        .zoomed()
        .background(GlassBackdrop())
        .navigationTitle("Termine")
        .searchable(text: $query, prompt: "Termine suchen")
        .refreshable { await model.refresh() }
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    focused = Date(); selected = Date()
                    if tab == .absences { tabRaw = Tab.agenda.rawValue }
                } label: { Label("Heute", systemImage: "calendar.badge.clock") }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
            }
        }
        .sheet(item: $opened) { e in EventDetailSheet(event: e) }
    }

    // MARK: Suche

    private var searchList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if searchResults.isEmpty {
                    Text("Nichts gefunden").foregroundColor(.secondary).padding(.top, 30).frame(maxWidth: .infinity)
                }
                ForEach(searchResults) { e in
                    EventRow(event: e, day: e.start, showDate: true) { opened = e }
                }
            }
            .padding(16).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
    }

    // MARK: Agenda

    private var agenda: some View {
        let start = cal.startOfDay(for: Date())
        var days: [(Date, [CalEvent])] = []
        for i in 0..<120 {
            if let d = cal.date(byAdding: .day, value: i, to: start) {
                let list = events(on: d)
                if !list.isEmpty { days.append((d, list)) }
            }
        }
        return ScrollView {
            if days.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.checkmark").font(.system(size: 46)).foregroundColor(.secondary)
                    Text(model.loading ? "Lade …" : "Keine Termine in den nächsten 4 Monaten")
                        .font(.headline).foregroundColor(.secondary)
                }
                .padding(.top, 60).frame(maxWidth: .infinity)
            } else {
                let cols = [GridItem(.adaptive(minimum: 360, maximum: 520), spacing: 16, alignment: .top)]
                LazyVGrid(columns: cols, alignment: .leading, spacing: 8) {
                    ForEach(days, id: \.0) { day, list in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(dayLabel(day))
                                .font(.subheadline.bold())
                                .foregroundColor(cal.isDateInToday(day) ? .accentColor : .secondary)
                                .padding(.horizontal, 4).padding(.top, 10)
                            ForEach(list) { e in
                                EventRow(event: e, day: day, showDate: false) { opened = e }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    // MARK: Monat

    private var monthDays: [Date?] {
        let comps = cal.dateComponents([.year, .month], from: focused)
        guard let first = cal.date(from: comps),
              let range = cal.range(of: .day, in: .month, for: first) else { return [] }
        let lead = (cal.component(.weekday, from: first) + 5) % 7   // Montag = 0
        var out: [Date?] = Array(repeating: nil, count: lead)
        for d in range { out.append(cal.date(byAdding: .day, value: d - 1, to: first)) }
        while out.count % 7 != 0 { out.append(nil) }
        return out
    }

    private func shiftMonth(_ by: Int) {
        if let d = cal.date(byAdding: .month, value: by, to: focused) { focused = d }
    }

    private var monthGrid: some View {
        VStack(spacing: 10) {
            HStack {
                Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text(Fmt.make("LLLL yyyy").string(from: focused)).font(.title3.bold())
                Spacer()
                Button { shiftMonth(1) } label: { Image(systemName: "chevron.right") }
            }
            .buttonStyle(.borderless)
            HStack(spacing: 0) {
                ForEach(dayShort, id: \.self) { d in
                    Text(d).font(.caption.bold()).foregroundColor(.secondary).frame(maxWidth: .infinity)
                }
            }
            let days = monthDays
            let rows = days.count / 7
            VStack(spacing: 4) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { c in
                            if let d = days[r * 7 + c] { dayCell(d) } else { Color.clear.frame(maxWidth: .infinity, minHeight: 52) }
                        }
                    }
                }
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 20)
    }

    private func dayCell(_ d: Date) -> some View {
        let evs = events(on: d)
        let isSel = cal.isDate(d, inSameDayAs: selected)
        let isToday = cal.isDateInToday(d)
        return Button { selected = d } label: {
            VStack(spacing: 4) {
                Text("\(cal.component(.day, from: d))")
                    .font(.callout.weight(isToday || isSel ? .bold : .regular))
                    .foregroundColor(isSel ? .white : (isToday ? .accentColor : .primary))
                HStack(spacing: 3) {
                    ForEach(Array(evs.prefix(4).enumerated()), id: \.offset) { _, e in
                        Circle().fill(isSel ? Color.white : Color(hex: e.colorHex)).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSel ? Color.accentColor : (isToday ? Color.accentColor.opacity(0.14) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var dayList: some View {
        let list = events(on: selected)
        return VStack(alignment: .leading, spacing: 6) {
            Text(dayLabel(selected)).font(.subheadline.bold()).foregroundColor(.accentColor)
                .padding(.horizontal, 4).padding(.top, 4)
            if list.isEmpty {
                Text("Keine Einträge").foregroundColor(.secondary).padding(20).frame(maxWidth: .infinity)
            }
            ForEach(list) { e in EventRow(event: e, day: selected, showDate: false) { opened = e } }
        }
    }

    private var month: some View {
        GeometryReader { geo in
            if geo.size.width >= 760 {
                HStack(alignment: .top, spacing: 16) {
                    ScrollView { monthGrid.padding(.bottom, 16) }.frame(maxWidth: .infinity)
                    ScrollView { dayList.padding(.bottom, 16) }.frame(width: min(geo.size.width * 0.42, 420))
                }
                .padding(16)
            } else {
                ScrollView {
                    VStack(spacing: 14) { monthGrid; dayList }.padding(16)
                }
            }
        }
    }
}

// MARK: - Zeile und Detail

struct EventRow: View {
    let event: CalEvent
    let day: Date
    let showDate: Bool
    let action: () -> Void

    private var timeText: String {
        let cal = Calendar.current
        if event.allDay { return "Ganztägig" }
        let s = cal.isDate(event.start, inSameDayAs: day), e = cal.isDate(event.end, inSameDayAs: day)
        if s && e { return Fmt.time.string(from: event.start) + " – " + Fmt.time.string(from: event.end) }
        if s { return "ab " + Fmt.time.string(from: event.start) }
        if e { return "bis " + Fmt.time.string(from: event.end) }
        return "Ganztägig"
    }

    var body: some View {
        let c = Color(hex: event.colorHex)
        Button(action: action) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(showDate ? Fmt.short.string(from: event.start) + " · " + timeText : timeText)
                        .font(.caption.bold()).foregroundColor(.secondary)
                    Text(event.title).font(.headline).multilineTextAlignment(.leading).lineLimit(2)
                    let sub = event.place.isEmpty ? event.category : event.place
                    if !sub.isEmpty { Text(sub).font(.footnote).foregroundColor(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundColor(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: c, cornerRadius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct EventDetailSheet: View {
    let event: CalEvent
    @Environment(\.dismiss) private var dismiss

    private var whenText: String {
        if event.allDay { return Fmt.long.string(from: event.start) + " · ganztägig" }
        if Calendar.current.isDate(event.start, inSameDayAs: event.end) {
            return Fmt.long.string(from: event.start) + "\n" + Fmt.time.string(from: event.start)
                + " – " + Fmt.time.string(from: event.end)
        }
        return Fmt.long.string(from: event.start) + " bis\n" + Fmt.long.string(from: event.end)
    }

    var body: some View {
        let c = Color(hex: event.colorHex)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 6, height: 44)
                Text(event.title).font(.title2.bold())
                Spacer()
                Button("Fertig") { dismiss() }.glassButtons(prominent: true)
            }
            Label(whenText, systemImage: "clock")
            if !event.place.isEmpty { Label(event.place, systemImage: "mappin.and.ellipse") }
            if !event.category.isEmpty {
                Text(event.category).font(.caption.bold())
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(c.opacity(0.25)))
            }
            if !event.description.isEmpty {
                ScrollView { Text(event.description).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        
        .presentationDetents([.medium, .large])
        .glassSheet()
    }
}

// MARK: - Fehlzeiten (wie „Anwesenheit“ in „Mein Unterricht“ auf Android)

enum Att {
    static func isPresent(_ k: String) -> Bool { k.lowercased().trimmingCharacters(in: .whitespaces) == "anwesend" }
    static func isUnexcused(_ k: String) -> Bool { let t = k.lowercased(); return t == "fehlend" || t.contains("unentsch") }
    static func isExcused(_ k: String) -> Bool { let t = k.lowercased(); return !t.contains("unentsch") && t.contains("entschuldigt") }
    static func order(_ k: String) -> Int { isPresent(k) ? 0 : isExcused(k) ? 1 : isUnexcused(k) ? 2 : 3 }

    struct Kind { let label: String; let color: Color; let icon: String }

    static func kind(_ key: String) -> Kind {
        let k = key.lowercased()
        if isPresent(k) { return Kind(label: "Anwesend", color: .green, icon: "checkmark.circle.fill") }
        if isUnexcused(k) { return Kind(label: "Unentschuldigt", color: .red, icon: "xmark.circle.fill") }
        if isExcused(k) { return Kind(label: "Entschuldigt", color: .yellow, icon: "calendar.badge.minus") }
        if k.contains("ausgesetzt") { return Kind(label: "Pflicht ausgesetzt", color: .gray, icon: "pause.circle.fill") }
        if k.contains("versp") { return Kind(label: "Verspätet", color: .orange, icon: "clock.fill") }
        return Kind(label: String(key.prefix(1)).uppercased() + String(key.dropFirst()), color: .secondary, icon: "circle")
    }

    static func sum(_ counts: [String: Int], _ test: (String) -> Bool) -> Int {
        counts.filter { test($0.key) }.reduce(0) { $0 + $1.value }
    }
}

struct AbsencesView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("events.onlyAbsences") private var onlyAbsences = false

    private var courses: [CourseAttendance] { model.snapshot.attendance ?? [] }

    private var totals: [String: Int] {
        var t: [String: Int] = [:]
        for c in courses { for (k, v) in c.counts { t[k, default: 0] += v } }
        return t
    }

    private func missed(_ c: CourseAttendance) -> Int {
        Att.sum(c.counts, Att.isUnexcused) + Att.sum(c.counts, Att.isExcused)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if courses.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "person.crop.circle.badge.checkmark")
                            .font(.system(size: 46)).foregroundColor(.secondary)
                        Text(model.loading ? "Lade …" : "Keine Anwesenheitsdaten")
                            .font(.headline).foregroundColor(.secondary)
                    }
                    .padding(.top, 60).frame(maxWidth: .infinity)
                } else {
                    summary
                    HStack {
                        Text("Nach Kurs").font(.subheadline.bold())
                        Spacer()
                        Toggle("Nur mit Fehlstunden", isOn: $onlyAbsences)
                    }
                    .padding(.horizontal, 4)
                    let shown = courses
                        .sorted {
                            let ua = Att.sum($0.counts, Att.isUnexcused), ub = Att.sum($1.counts, Att.isUnexcused)
                            if ua != ub { return ua > ub }
                            let xa = Att.sum($0.counts, Att.isExcused), xb = Att.sum($1.counts, Att.isExcused)
                            return xa != xb ? xa > xb : $0.name < $1.name
                        }
                        .filter { !onlyAbsences || missed($0) > 0 }
                    if shown.isEmpty {
                        Text("Keine Fehlstunden – stark!").foregroundColor(.secondary)
                            .padding(24).frame(maxWidth: .infinity)
                    }
                    let cols = [GridItem(.adaptive(minimum: 320, maximum: 520), spacing: 12, alignment: .top)]
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(shown) { c in courseCard(c) }
                    }
                }
                if !model.attDebug.isEmpty {
                    DisclosureGroup("Diagnose") {
                        Text(model.attDebug).font(.caption.monospaced()).foregroundColor(.secondary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.caption)
                }
            }
            .padding(16)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
    }

    private var summary: some View {
        let t = totals
        let present = Att.sum(t, Att.isPresent)
        let unexcused = Att.sum(t, Att.isUnexcused)
        let excused = Att.sum(t, Att.isExcused)
        let miss = unexcused + excused
        let denom = present + miss
        let quote = denom == 0 ? 1.0 : Double(present) / Double(denom)
        let keys = t.keys.sorted { Att.order($0) < Att.order($1) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.gray.opacity(0.25), lineWidth: 9)
                    Circle().trim(from: 0, to: quote)
                        .stroke(unexcused > 0 ? Color.red : Color.green,
                                style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int((quote * 100).rounded()))%").font(.title3.bold())
                }
                .frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Anwesenheit").font(.headline)
                    Text(miss == 0 ? "Keine Fehlstunden" : "\(miss) Fehlstunden insgesamt")
                    Text(unexcused > 0 ? "\(unexcused) davon unentschuldigt" : "Keine unentschuldigten")
                        .font(.callout.weight(.semibold))
                        .foregroundColor(unexcused > 0 ? .red : .green)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                ForEach(keys, id: \.self) { k in
                    let kind = Att.kind(k)
                    VStack(alignment: .leading, spacing: 3) {
                        Label(kind.label, systemImage: kind.icon).font(.caption).foregroundColor(kind.color)
                        Text("\(t[k] ?? 0)").font(.title2.bold()).foregroundColor(kind.color)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(kind.color.opacity(0.16)))
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
    }

    private func courseCard(_ c: CourseAttendance) -> some View {
        let keys = c.counts.keys.sorted { Att.order($0) < Att.order($1) }
        let total = c.counts.values.reduce(0, +)
        let hasMissed = missed(c) > 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(c.name).font(.headline).lineLimit(1)
                Spacer()
                Text(c.teacher).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
            }
            if total > 0 {
                GeometryReader { g in
                    HStack(spacing: 0) {
                        ForEach(keys.filter { (c.counts[$0] ?? 0) > 0 }, id: \.self) { k in
                            Att.kind(k).color
                                .frame(width: g.size.width * CGFloat(c.counts[k] ?? 0) / CGFloat(total))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .frame(height: 10)
            }
            HStack(spacing: 6) {
                ForEach(keys.filter { (c.counts[$0] ?? 0) > 0 || Att.isUnexcused($0) }, id: \.self) { k in
                    let kind = Att.kind(k)
                    Label("\(c.counts[k] ?? 0) \(kind.label)", systemImage: kind.icon)
                        .font(.caption).foregroundColor(kind.color)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(kind.color.opacity(0.16)))
                }
                if !hasMissed {
                    Label("Keine Fehlstunden", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundColor(.green)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color.green.opacity(0.16)))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 16)
    }
}
