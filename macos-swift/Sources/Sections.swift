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
                    .glassPill(tint: sel ? Color.accentColor : nil)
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
        .zoomed()
        .background(GlassBackdrop())
        .navigationTitle(tt.map { $0.weekBadge.isEmpty ? "Stundenplan" : "Stundenplan · \($0.weekBadge)" } ?? "Stundenplan")
        .sheet(item: $picked) { p in
            if let t = tt {
                VStack(spacing: 0) {
                    LessonDetail(p: p, t: t, st: PlanLogic.state(p.l, dayIndex: p.day, t, subs))
                        .environmentObject(ap)
                    HStack {
                        Spacer()
                        Button("Fertig") { picked = nil }.glassButtons(prominent: true).keyboardShortcut(.defaultAction)
                    }
                    .padding([.horizontal, .bottom], 20)
                }
                .frame(width: 400)
                .glassSheet()
            }
        }
        .sheet(isPresented: $showHidden) {
            HiddenLessonsSheet().environmentObject(ap).glassSheet()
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
    @AppStorage("subs.onlyMine") private var onlyMine = false
    @State private var selected: String?
    @State private var query = ""

    private static let all = "*"

    private var dates: [String] {
        var seen = Set<String>()
        let list = (model.snapshot.substitutions.map(\.date) + (model.snapshot.substitutionDates ?? [])).filter { seen.insert($0).inserted }
        return list.sorted { (Fmt.key.date(from: $0) ?? .distantPast) < (Fmt.key.date(from: $1) ?? .distantPast) }
    }

    /// Standard: heute, sonst der nächste Tag mit Einträgen, sonst der letzte.
    private var current: String {
        if let s = selected, s == Self.all || dates.contains(s) { return s }
        let today = Calendar.current.startOfDay(for: Date())
        if let d = dates.first(where: { (Fmt.key.date(from: $0) ?? .distantPast) >= today }) { return d }
        return dates.last ?? Self.all
    }

    private func label(_ d: String) -> String {
        guard let date = Fmt.key.date(from: d) else { return d }
        let cal = Calendar.current
        let diff = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        if diff == 0 { return "Heute" }
        if diff == 1 { return "Morgen" }
        if diff == -1 { return "Gestern" }
        return Fmt.make("EE d.M.").string(from: date)
    }

    private func matches(_ s: Substitution) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            let hay = [s.klasse, s.fach, s.fachAlt, s.lehrer, s.vertreter, s.raum, s.art, s.hinweis]
                .joined(separator: " ").lowercased()
            if !hay.contains(q) { return false }
        }
        if onlyMine, !PlanLogic.isMine(s, model.snapshot.timetable) { return false }
        return true
    }

    private var shown: [Substitution] {
        let cur = current
        return model.snapshot.substitutions.filter { (cur == Self.all || $0.date == cur) && matches($0) }
    }

    private var infos: [(date: String, info: DayInfo)] {
        let cur = current
        let ds = cur == Self.all ? dates : [cur]
        return ds.flatMap { d in (model.snapshot.dayInfos?[d] ?? []).map { (date: d, info: $0) } }
    }

    private var problem: String? {
        model.message?.components(separatedBy: "\n").first { $0.hasPrefix("Vertretungen:") }
    }

    private func chip(_ id: String, _ title: String, count: Int) -> some View {
        let on = current == id
        return Button { selected = id } label: {
            HStack(spacing: 6) {
                Text(title).fontWeight(on ? .semibold : .regular)
                Text("\(count)").font(.caption.bold())
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill((on ? Color.white : Color.accentColor).opacity(0.25)))
            }
            .foregroundColor(on ? .white : .primary)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .glassPillIf(on, tint: .accentColor)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.substitutionsAt)
            ScrollView(.horizontal, showsIndicators: false) {
                GlassContainer(spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(dates, id: \.self) { d in
                            chip(d, label(d), count: model.snapshot.substitutions.filter { $0.date == d && matches($0) }.count)
                        }
                        if dates.count > 1 {
                            chip(Self.all, "Alle", count: model.snapshot.substitutions.filter(matches).count)
                        }
                        Divider().frame(height: 22)
                        Toggle("Nur meine Stunden", isOn: $onlyMine).toggleStyle(.checkbox)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let p = problem {
                        Label(p, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundColor(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                            .glassCard(tint: .orange, cornerRadius: 12)
                    }
                    if query.isEmpty {
                        ForEach(infos.filter { !$0.info.values.isEmpty }, id: \.info.id) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                let general = item.info.header.lowercased() == "allgemein"
                                let title = general ? label(item.date) : (current == Self.all ? "\(label(item.date)): \(item.info.header)" : item.info.header)
                                if !general || current == Self.all {
                                    Label(title, systemImage: "info.circle.fill")
                                        .font(.subheadline.bold()).foregroundColor(.accentColor)
                                }
                                ForEach(item.info.values, id: \.self) { Text($0).font(.callout) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .glassCard(tint: .accentColor, cornerRadius: 14)
                        }
                    }
                    if shown.isEmpty {
                        Text(model.loading ? "Lade …"
                             : (dates.isEmpty ? "Keine Vertretungen vom Schulportal erhalten"
                                : (onlyMine || !query.isEmpty ? "Keine passenden Vertretungen" : "Keine Vertretungen")))
                            .foregroundColor(.secondary).padding(.top, 30)
                            .frame(maxWidth: .infinity)
                    }
                    if model.snapshot.substitutions.isEmpty, !model.subsDebug.isEmpty {
                        Text("Diagnose:\n" + model.subsDebug)
                            .font(.caption.monospaced()).foregroundColor(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(shown) { s in
                        if current == Self.all {
                            SubstitutionCard(s: s, dateLabel: label(s.date))
                        } else {
                            SubstitutionCard(s: s)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .zoomed()
        .background(GlassBackdrop())
        .navigationTitle("Vertretungen")
        .searchable(text: $query, prompt: "Klasse, Fach, Lehrer …")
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
        .zoomed()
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

    private var openCount: Int { (model.snapshot.homework ?? []).filter { !$0.done }.count }
    private var upcomingExams: Int {
        let start = Calendar.current.startOfDay(for: Date())
        return (model.snapshot.exams ?? []).filter { $0.date >= start }.count
    }

    private func tabChip(_ i: Int, _ icon: String, _ title: String, count: Int) -> some View {
        let on = tab == i
        return Button { withAnimation(.easeInOut(duration: 0.2)) { tab = i } } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                Text(title).fontWeight(on ? .semibold : .regular)
                if count > 0 {
                    Text("\(count)").font(.caption.bold())
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill((on ? Color.white : Color.accentColor).opacity(0.25)))
                }
            }
            .foregroundColor(on ? .white : .primary)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .glassPillIf(on, tint: .accentColor)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.learnAt)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    tabChip(0, "checklist", "Hausaufgaben", count: openCount)
                    tabChip(1, "person.3", "Lerngruppen", count: (model.snapshot.groups ?? []).count)
                    tabChip(2, "doc.text", "Klausuren", count: upcomingExams)
                }
                .padding(.horizontal, 16)
            }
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
        .zoomed()
        .background(GlassBackdrop())
        .navigationTitle("Unterricht")
        .toolbar { ToolbarItem(placement: .primaryAction) { RefreshButton() } }
    }

    private func empty(_ text: String) -> some View {
        Text(model.loading ? "Lade …" : text)
            .foregroundColor(.secondary).padding(.top, 30).frame(maxWidth: .infinity)
    }

    private func hwCard(_ h: HomeworkItem) -> some View {
        HomeworkCard(h: h, onToggle: {
            let v = !h.done
            Task { await model.setHomework(h, done: v) }
        })
    }

    @ViewBuilder private var homeworkList: some View {
        let all = model.snapshot.homework ?? []
        let open = all.filter { !$0.done }
        let done = all.filter { $0.done }
        if all.isEmpty { empty("Keine Hausaufgaben in den aktuellen Einträgen.") }
        if !open.isEmpty {
            Text("Offen (\(open.count))").font(.headline).padding(.horizontal, 4)
            ForEach(open) { hwCard($0) }
        } else if !all.isEmpty {
            Label("Alles erledigt", systemImage: "checkmark.seal.fill")
                .foregroundColor(.green).padding(.horizontal, 4)
        }
        if !done.isEmpty {
            Text("Erledigt").font(.headline).padding(.horizontal, 4).padding(.top, 6)
            ForEach(done) { hwCard($0) }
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
