import SwiftUI
import UIKit

// MARK: - Liquid-Glass-Design

/// Transluzente Karte. Mit dem neuesten SDK (iOS 26) echtes Liquid Glass
/// (`glassEffect`), sonst Material mit feiner Lichtkante und weichem Schatten.
struct GlassCard: ViewModifier {
    var tint: Color?
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .background(shape.fill((tint ?? .clear).opacity(tint == nil ? 0 : 0.16)))
                .glassEffect(.regular, in: shape)
        } else {
            fallback(content, shape)
        }
        #else
        fallback(content, shape)
        #endif
    }

    private func fallback(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .background(shape.fill((tint ?? .clear).opacity(tint == nil ? 0 : 0.14)))
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.06)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 5)
    }
}

extension View {
    func glassCard(tint: Color? = nil, cornerRadius: CGFloat = 18) -> some View {
        modifier(GlassCard(tint: tint, cornerRadius: cornerRadius))
    }
}

/// Farbiger Hintergrund, damit das Glas etwas zum Durchscheinen hat.
struct GlassBackdrop: View {
    var body: some View {
        ZStack {
            Color(.systemBackground)
            LinearGradient(
                colors: [Color.accentColor.opacity(0.28), Color.purple.opacity(0.14), Color.clear],
                startPoint: .topLeading, endPoint: .bottom)
            Circle().fill(Color.accentColor.opacity(0.18)).frame(width: 280).blur(radius: 70)
                .offset(x: 140, y: -260)
        }
        .ignoresSafeArea()
    }
}

/// Schwebendes, pulsierendes Badge für die laufende Stunde.
struct NowBadge: View {
    @EnvironmentObject var ap: Appearance
    @State private var pulse = false

    var body: some View {
        Text("JETZT")
            .font(.caption2.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.green))
            .foregroundColor(.white)
            .scaleEffect(pulse ? (ap.anim == .lively ? 1.14 : 1.06) : 1.0)
            .shadow(color: .green.opacity(0.55), radius: pulse ? 9 : 3)
            .onAppear {
                guard ap.anim != .off else { return }
                withAnimation(.easeInOut(duration: ap.anim == .lively ? 0.8 : 1.3).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

// MARK: - Anmeldung

struct LoginView: View {
    @EnvironmentObject var model: AppModel
    @State private var school = "6110"
    @State private var user = ""
    @State private var password = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Schulportal Hessen") {
                    TextField("Schulnummer", text: $school).keyboardType(.numberPad)
                    TextField("Benutzername", text: $user)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Passwort", text: $password)
                }
                if let error { Text(error).foregroundColor(.red) }
                Section {
                    Button {
                        Task {
                            error = await model.login(Credentials(
                                school: school.trimmingCharacters(in: .whitespaces),
                                user: user.trimmingCharacters(in: .whitespaces),
                                password: password))
                        }
                    } label: {
                        HStack {
                            Text("Anmelden")
                            if model.loading { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(model.loading || school.isEmpty || user.isEmpty || password.isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackdrop())
            .navigationTitle("Anmelden")
        }
    }
}

// MARK: - Hauptansicht

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            NavigationStack { DashboardView() }
                .tabItem { Label("Heute", systemImage: "sun.max") }
            TimetableView()
                .tabItem { Label("Stundenplan", systemImage: "calendar") }
            SubstitutionsView()
                .tabItem { Label("Vertretungen", systemImage: "arrow.left.arrow.right") }
            MessagesView()
                .tabItem { Label("Nachrichten", systemImage: "bubble.left.and.bubble.right") }
            EventsView()
                .tabItem { Label("Termine", systemImage: "calendar.badge.clock") }
            LearnView()
                .tabItem { Label("Unterricht", systemImage: "book") }
        }
    }
}

struct StatusBanner: View {
    @EnvironmentObject var model: AppModel
    var date: Date?

    var body: some View {
        if model.offline || model.message != nil {
            VStack(alignment: .leading, spacing: 2) {
                if let m = model.message { Text(m) }
                if model.offline, let d = date {
                    Text("Veraltet · Stand \(d.formatted(date: .omitted, time: .shortened))")
                }
            }
            .font(.footnote)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: .orange, cornerRadius: 14)
            .padding(.horizontal)
            .padding(.top, 6)
        }
    }
}

// MARK: - Teilen (Bild)

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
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

// MARK: - Stundenplan

struct TimetableView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var ap: Appearance
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var day = min(max(Calendar.current.component(.weekday, from: Date()) + 5, 0) % 7, 4)
    @State private var useOwn = true
    @State private var shareFile: URL?
    @State private var shareError: String?

    private var tt: Timetable? { model.snapshot.timetable }
    private var subs: [Substitution] { ap.subsInPlan ? model.snapshot.substitutions : [] }

    private func own(_ t: Timetable) -> Bool { useOwn && t.own != nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StatusBanner(date: model.snapshot.timetableAt)
                if let t = tt {
                    let dayCount = PlanLogic.dayCount(t, own: own(t))
                    if sizeClass == .regular {
                        ScrollView([.horizontal, .vertical]) {
                            WeekGrid(t: t, subs: subs, own: own(t), flat: false, colWidth: 240,
                                     showNow: true, dim: ap.dimCancelled)
                                .padding()
                        }
                    } else {
                        Picker("Tag", selection: $day) {
                            ForEach(0..<dayCount, id: \.self) { Text(dayShort[$0]).tag($0) }
                        }
                        .pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 8)
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                let ls = PlanLogic.lessons(t, own: own(t), day: day)
                                if ls.isEmpty { Text("Keine Stunden").foregroundColor(.secondary).padding(.top, 30) }
                                ForEach(ls) { l in
                                    LessonCard(l: l, st: PlanLogic.state(l, dayIndex: day, t, subs),
                                               now: PlanLogic.isNow(l, dayIndex: day),
                                               flat: false, dim: ap.dimCancelled)
                                }
                            }
                            .padding(.horizontal).padding(.bottom, 16)
                        }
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
        NavigationStack {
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
                    .padding(.horizontal).padding(.bottom, 16)
                }
            }
            .background(GlassBackdrop())
            .navigationTitle("Vertretungen")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .refreshable { await model.refresh() }
        }
    }
}

// MARK: - Einstellungen

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lock: AppLock
    @EnvironmentObject var ap: Appearance
    @EnvironmentObject var layout: DashboardLayout
    @Environment(\.dismiss) private var dismiss
    @State private var lockError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Konto") {
                    if let c = model.creds {
                        LabeledContent("Schule", value: c.school)
                        LabeledContent("Benutzer", value: c.user)
                    }
                    Button("Abmelden", role: .destructive) { model.logout() }
                }
                Section("Aussehen") {
                    ColorPicker("Akzentfarbe", selection: ap.accentBinding, supportsOpacity: false)
                    Picker("Erscheinungsbild", selection: $ap.mode) {
                        ForEach(ThemeMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Animationen", selection: $ap.anim) {
                        ForEach(AnimLevel.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Text("Die Animationen steuern das „Jetzt“-Badge und das Verschieben der Kacheln.")
                        .font(.footnote).foregroundColor(.secondary)
                }
                Section("Startseite") {
                    Text("Kacheln ordnest du auf „Heute“ mit „Bearbeiten“: ziehen, Größe ändern, aus- und einblenden.")
                        .font(.footnote).foregroundColor(.secondary)
                    Button("Startseite zurücksetzen") { layout.reset() }
                }
                Section("Vertretungsplan") {
                    Toggle("Vertretungen im Stundenplan anzeigen", isOn: $ap.subsInPlan)
                    Toggle("Entfallene Stunden abdunkeln", isOn: $ap.dimCancelled)
                }
                Section("Erinnerungen") {
                    Toggle("Klausuren und Termine erinnern", isOn: $ap.remind)
                    Toggle("Auch normale Termine erinnern", isOn: $ap.remindAll)
                        .disabled(!ap.remind)
                    Text("Am Vortag um 16 Uhr und am Tag selbst um 6 Uhr als Mitteilung. Geplant wird bei jedem Öffnen und Aktualisieren der App.")
                        .font(.footnote).foregroundColor(.secondary)
                }
                Section("Sicherheit") {
                    Toggle("App-Sperre (Face ID / Code)", isOn: Binding(
                        get: { lock.enabled },
                        set: { on in
                            Task {
                                let ok = await lock.setEnabled(on)
                                lockError = ok ? nil : "Die App-Sperre konnte nicht geändert werden. Ist am Gerät ein Code eingerichtet?"
                            }
                        }))
                    if let e = lockError { Text(e).font(.footnote).foregroundColor(.red) }
                }
                Section("Widget") {
                    Text(SharedStore.available
                         ? "Homescreen-Widget „Stundenplan“: Widget hinzufügen (Home- oder Sperrbildschirm). Die Daten kommen aus der App und werden beim Öffnen der App aktualisiert."
                         : "Die App-Gruppe ist nicht verfügbar, das Widget kann keine Daten lesen. Beim Installieren per AltStore sollte sie automatisch angelegt werden.")
                        .font(.footnote).foregroundColor(.secondary)
                }
                Section("App") {
                    LabeledContent("Build", value: "\(Updater.currentBuild)")
                    Button("Nach Updates suchen") { Task { await model.checkForUpdate() } }
                    if let t = model.updateText { Text(t).font(.footnote).foregroundColor(.secondary) }
                }
                Section {
                    Text("Eigene iOS-App (SwiftUI) – iPhone und iPad. Inoffizieller Open-Source-Client für die Philipp-Reis-Schule. Enthalten: Heute (bearbeitbar), Stundenplan mit Bildexport, Vertretungen, Nachrichten (lesen), Termine, Unterricht (Hausaufgaben, Lerngruppen, Klausuren), Homescreen-Widget, Erinnerungen, App-Sperre.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackdrop())
            .navigationTitle("Einstellungen")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onChange(of: ap.remind) { _ in Task { await Reminders.apply(model.snapshot) } }
            .onChange(of: ap.remindAll) { _ in Task { await Reminders.apply(model.snapshot) } }
        }
    }
}
