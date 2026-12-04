import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Stundenplan

struct TimetableView: View {
    enum Mode: String { case week, day }

    @EnvironmentObject var model: AppModel
    @EnvironmentObject var ap: Appearance
    @State private var useOwn = true
    @State private var info: String?
    @State private var mode: Mode = .week
    @State private var day = min(max(Calendar.current.component(.weekday, from: Date()) + 5, 0) % 7, 4)
    @State private var picked: PickedLesson?
    @State private var showHidden = false

    private var tt: Timetable? { model.snapshot.timetable }
    private var subs: [Substitution] { ap.subsInPlan ? model.snapshot.substitutions : [] }

    private func dayStrip(_ t: Timetable, _ count: Int) -> some View {
        let monday = PlanLogic.monday(t)
        return HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { d in
                let date = Calendar.current.date(byAdding: .day, value: d, to: monday) ?? monday
                let sel = d == min(day, count - 1)
                let today = d == PlanLogic.todayIndex
                Button { day = d } label: {
                    VStack(spacing: 2) {
                        Text(dayNames[d]).font(.caption.bold())
                        Text("\(Calendar.current.component(.day, from: date))").font(.title3.bold())
                        Circle().fill(today ? (sel ? Color.white : Color.accentColor) : Color.clear)
                            .frame(width: 5, height: 5)
                    }
                    .foregroundColor(sel ? .white : .primary)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(sel ? Color.accentColor : Color.gray.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: 900)
    }

    private func keyShortcuts(_ count: Int) -> some View {
        HStack {
            Button("") { day = max(min(day, count - 1) - 1, 0) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { day = min(day + 1, count - 1) }.keyboardShortcut(.rightArrow, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.timetableAt)
            if let t = tt {
                let own = useOwn && t.own != nil
                let count = PlanLogic.dayCount(t, own: own)
                if mode == .week {
                    GeometryReader { geo in
                        let days = Array(0..<count)
                        let minutes = TimeGrid(t: t, subs: subs, own: own, days: days).minutes
                        // Raster füllt die Fensterhöhe; bei kleinem Fenster wird gescrollt
                        let fit = (geo.size.height - 90) / CGFloat(max(minutes, 1))
                        let scale = min(max(fit, 1.0), 3.0)
                        ScrollView {
                            TimeGrid(t: t, subs: subs, own: own, days: days, scale: scale,
                                     dim: ap.dimCancelled, showDayHeaders: true) { l, d in
                                picked = PickedLesson(l: l, day: d)
                            }
                            .padding(16)
                        }
                    }
                } else {
                    dayStrip(t, count)
                    keyShortcuts(count)
                    ScrollView {
                        TimeGrid(t: t, subs: subs, own: own, days: [min(day, count - 1)], scale: 1.7,
                                 dim: ap.dimCancelled) { l, d in
                            picked = PickedLesson(l: l, day: d)
                        }
                        .frame(maxWidth: 800)
                        .padding(16)
                        .frame(maxWidth: .infinity)
                    }
                }
                if let i = info {
                    Text(i).font(.footnote).foregroundColor(.secondary).padding(.bottom, 8)
                }
            } else {
                Spacer()
                if model.loading { ProgressView("Lade Stundenplan …") }
                else { Text("Noch keine Daten.").foregroundColor(.secondary) }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlassBackdrop())
        .navigationTitle(tt.map { $0.weekBadge.isEmpty ? "Stundenplan" : "Stundenplan · \($0.weekBadge)" } ?? "Stundenplan")
        .sheet(item: $picked) { p in
            if let t = tt {
                VStack(spacing: 0) {
                    LessonDetail(p: p, t: t, st: PlanLogic.state(p.l, dayIndex: p.day, t, subs))
                        .environmentObject(ap)
                    HStack {
                        Spacer()
                        Button("Fertig") { picked = nil }.keyboardShortcut(.defaultAction)
                    }
                    .padding([.horizontal, .bottom], 20)
                }
                .frame(width: 400)
            }
        }
        .sheet(isPresented: $showHidden) {
            HiddenLessonsSheet().environmentObject(ap)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if tt != nil {
                    Picker("Ansicht", selection: $mode) {
                        Text("Woche").tag(Mode.week)
                        Text("Tag").tag(Mode.day)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }
                if tt?.own != nil {
                    Picker("Plan", selection: $useOwn) {
                        Text("Mein Plan").tag(true)
                        Text("Alle").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }
                if !ap.hiddenLessons.isEmpty {
                    Button { showHidden = true } label: { Label("Ausgeblendete Stunden", systemImage: "eye.slash") }
                        .help("Ausgeblendete Stunden anzeigen oder wieder einblenden")
                }
                if tt != nil {
                    Menu {
                        Button("Als Bild speichern …") { exportImage(copy: false) }
                        Button("Bild in die Zwischenablage") { exportImage(copy: true) }
                    } label: {
                        Label("Als Bild teilen", systemImage: "square.and.arrow.up")
                    }
                }
                RefreshButton()
            }
        }
    }

    @MainActor
    private func exportImage(copy: Bool) {
        guard let t = tt else { return }
        let own = useOwn && t.own != nil
        let content = WeekImageView(t: t, subs: subs, own: own, dim: ap.dimCancelled, accent: ap.accent)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        guard let img = renderer.nsImage else { info = "Bild konnte nicht erstellt werden."; return }
        if copy {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([img])
            info = "Stundenplan als Bild kopiert."
            return
        }
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            info = "Bild konnte nicht erstellt werden."
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Stundenplan.png"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try png.write(to: url)
                info = "Gespeichert: \(url.lastPathComponent)"
            } catch {
                info = "Speichern fehlgeschlagen."
            }
        }
    }
}

/// Fester, heller Bildexport der Woche (ohne Umgebungsobjekte, damit ImageRenderer ihn zeichnen kann).
struct WeekImageView: View {
    let t: Timetable
    let subs: [Substitution]
    let own: Bool
    let dim: Bool
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Stundenplan" + (t.weekBadge.isEmpty ? "" : " · \(t.weekBadge)"))
                    .font(.title.bold())
                Spacer()
                Text("Philipp-Reis-Schule").foregroundColor(.secondary)
            }
            WeekGrid(t: t, subs: subs, own: own, flat: true, colWidth: 210, showNow: false, dim: dim)
            Text("Rot: Entfall · Orange: Änderung · erstellt \(Fmt.long.string(from: Date()))")
                .font(.footnote).foregroundColor(.secondary)
        }
        .padding(24)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .tint(accent)
    }
}

// MARK: - Vertretungen

struct SubstitutionsView: View {
    @EnvironmentObject var model: AppModel

    private var grouped: [(String, [Substitution])] {
        var order: [String] = []
        var map: [String: [Substitution]] = [:]
        for s in model.snapshot.substitutions {
            if map[s.date] == nil { order.append(s.date) }
            map[s.date, default: []].append(s)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.substitutionsAt)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if grouped.isEmpty {
                        Text(model.loading ? "Lade …" : "Keine Vertretungen")
                            .foregroundColor(.secondary).padding(.top, 30)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(grouped, id: \.0) { date, items in
                        Text(date).font(.headline).padding(.horizontal, 4).padding(.top, 6)
                        ForEach(items) { s in SubstitutionCard(s: s) }
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .background(GlassBackdrop())
        .navigationTitle("Vertretungen")
        .toolbar { ToolbarItem(placement: .primaryAction) { RefreshButton() } }
    }
}

// MARK: - Termine

struct EventsView: View {
    @EnvironmentObject var model: AppModel

    private var grouped: [(Date, [CalEvent])] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let upcoming = (model.snapshot.events ?? []).filter { $0.end >= start }
        let dict = Dictionary(grouping: upcoming) { cal.startOfDay(for: max($0.start, start)) }
        return dict.keys.sorted().map { ($0, dict[$0] ?? []) }
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.eventsAt)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if grouped.isEmpty {
                        Text(model.loading ? "Lade …" : "Keine anstehenden Termine")
                            .foregroundColor(.secondary).padding(.top, 30)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(grouped, id: \.0) { day, items in
                        Text(Fmt.day.string(from: day)).font(.headline)
                            .padding(.horizontal, 4).padding(.top, 6)
                        ForEach(items) { e in EventCard(event: e) }
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .background(GlassBackdrop())
        .navigationTitle("Termine")
        .toolbar { ToolbarItem(placement: .primaryAction) { RefreshButton() } }
    }
}

// MARK: - Nachrichten

struct MessagesView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: MessageHeader?

    private var items: [MessageHeader] { (model.snapshot.messages ?? []).filter { !$0.hidden } }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                StatusBanner(date: model.snapshot.messagesAt)
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if items.isEmpty {
                            Text(model.loading ? "Lade …" : "Keine Nachrichten")
                                .foregroundColor(.secondary).padding(.top, 30)
                        }
                        ForEach(items) { m in
                            Button { selected = m } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Circle().fill(m.unread ? Color.accentColor : Color.clear)
                                        .frame(width: 10, height: 10).padding(.top, 6)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.title).font(m.unread ? .headline : .body)
                                            .foregroundColor(.primary).multilineTextAlignment(.leading)
                                        Text(m.sender).font(.subheadline).foregroundColor(.secondary)
                                        Text(m.date).font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .glassCard(tint: selected?.id == m.id ? .accentColor : nil, cornerRadius: 12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }
            }
            .frame(minWidth: 280, idealWidth: 340, maxWidth: 460)

            Group {
                if let m = selected {
                    ConversationView(header: m).id(m.id)
                } else {
                    VStack {
                        Spacer()
                        Text("Nachricht auswählen").foregroundColor(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(minWidth: 320)
        }
        .background(GlassBackdrop())
        .navigationTitle("Nachrichten")
        .toolbar { ToolbarItem(placement: .primaryAction) { RefreshButton() } }
    }
}

struct ConversationView: View {
    @EnvironmentObject var model: AppModel
    let header: MessageHeader
    @State private var conv: Conversation?
    @State private var error: String?

    private func bubble(_ m: ChatMessage) -> some View {
        VStack(alignment: m.own ? .trailing : .leading, spacing: 4) {
            HStack {
                Text(m.own ? "Du" : m.author).font(.caption.bold())
                Text(m.date).font(.caption).foregroundColor(.secondary)
            }
            Text(m.text).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: m.own ? .trailing : .leading)
        .padding(12)
        .glassCard(tint: m.own ? .accentColor : nil, cornerRadius: 14)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                Text(header.title).font(.title3.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let c = conv {
                    bubble(c.parent)
                    ForEach(c.replies) { r in bubble(r) }
                    if c.noReply {
                        Text("Auf diese Nachricht kann nicht geantwortet werden.")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    Text("Antworten ist in der macOS-App noch nicht möglich.")
                        .font(.footnote).foregroundColor(.secondary)
                } else if let e = error {
                    Text(e).foregroundColor(.red).padding(.top, 30)
                    Button("Erneut versuchen") { Task { await load() } }
                } else {
                    ProgressView("Lade Nachricht …").padding(.top, 30)
                }
            }
            .padding(16)
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        do { conv = try await model.loadConversation(header.id) }
        catch { self.error = error.localizedDescription }
    }
}

// MARK: - Unterricht

struct LearnView: View {
    @EnvironmentObject var model: AppModel
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.learnAt)
            Picker("", selection: $tab) {
                Text("Hausaufgaben").tag(0)
                Text("Lerngruppen").tag(1)
                Text("Klausuren").tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 520)
            .padding(.vertical, 10)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    switch tab {
                    case 0: homeworkList
                    case 1: groupList
                    default: examList
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .background(GlassBackdrop())
        .navigationTitle("Unterricht")
        .toolbar { ToolbarItem(placement: .primaryAction) { RefreshButton() } }
    }

    private func empty(_ text: String) -> some View {
        Text(model.loading ? "Lade …" : text)
            .foregroundColor(.secondary).padding(.top, 30).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var homeworkList: some View {
        let all = model.snapshot.homework ?? []
        let open = all.filter { !$0.done }
        let done = all.filter { $0.done }
        if all.isEmpty { empty("Keine Hausaufgaben in den aktuellen Einträgen.") }
        if !open.isEmpty {
            Text("Offen (\(open.count))").font(.headline).padding(.horizontal, 4)
            ForEach(open) { HomeworkCard(h: $0) }
        }
        if !done.isEmpty {
            Text("Erledigt").font(.headline).padding(.horizontal, 4).padding(.top, 6)
            ForEach(done) { HomeworkCard(h: $0) }
        }
    }

    @ViewBuilder private var groupList: some View {
        let groups = model.snapshot.groups ?? []
        if groups.isEmpty { empty("Keine Lerngruppen gefunden.") }
        ForEach(groups) { g in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(g.name).font(.headline)
                    Spacer()
                    if !g.semester.isEmpty { Text(g.semester).font(.caption.bold()).foregroundColor(.secondary) }
                }
                if !g.sysId.isEmpty { Text(g.sysId).font(.footnote).foregroundColor(.secondary) }
                if !g.teachers.isEmpty {
                    Text(g.teachers.joined(separator: ", ")).font(.subheadline).foregroundColor(.secondary)
                }
                let start = Calendar.current.startOfDay(for: Date())
                let ex = (model.snapshot.exams ?? []).filter { $0.courseId == g.id && $0.date >= start }
                ForEach(ex) { e in
                    Label("\(e.type.isEmpty ? "Klausur" : e.type): \(Fmt.short.string(from: e.date))",
                          systemImage: "doc.text").font(.footnote).foregroundColor(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).glassCard()
        }
    }

    @ViewBuilder private var examList: some View {
        let start = Calendar.current.startOfDay(for: Date())
        let exams = model.snapshot.exams ?? []
        let upcoming = exams.filter { $0.date >= start }
        let past = Array(exams.filter { $0.date < start }.reversed())
        if exams.isEmpty { empty("Keine Klausuren eingetragen.") }
        if !upcoming.isEmpty {
            Text("Anstehend").font(.headline).padding(.horizontal, 4)
            ForEach(upcoming) { ExamCard(e: $0, tint: .red) }
        }
        if !past.isEmpty {
            Text("Vergangen").font(.headline).padding(.horizontal, 4).padding(.top, 6)
            ForEach(past) { ExamCard(e: $0, tint: nil) }
        }
    }
}
