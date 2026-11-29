import SwiftUI
import AppKit

@main
struct SchulportalApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var lock = AppLock()
    @StateObject private var ap = Appearance()
    @StateObject private var layout = DashboardLayout()

    var body: some Scene {
        WindowGroup {
            Group {
                if model.creds == nil {
                    LoginView()
                } else {
                    RootView()
                }
            }
            .environmentObject(model)
            .environmentObject(lock)
            .environmentObject(ap)
            .environmentObject(layout)
            .tint(ap.accent)
            .preferredColorScheme(ap.mode.scheme)
            .frame(minWidth: 820, minHeight: 560)
            .overlay {
                if lock.locked, model.creds != nil {
                    LockView()
                        .environmentObject(lock)
                        .environmentObject(ap)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                lock.didEnterBackground()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                lock.didBecomeActive()
                if model.creds != nil { Task { await model.refresh() } }
            }
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Aktualisieren") { Task { await model.refresh() } }
                    .keyboardShortcut("r", modifiers: .command)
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
        VStack(spacing: 18) {
            Image(systemName: "book.closed.fill").font(.system(size: 46)).foregroundColor(.accentColor)
            Text("Schulportal Hessen").font(.title2.bold())
            Form {
                TextField("Schulnummer", text: $school)
                TextField("Benutzername", text: $user)
                SecureField("Passwort", text: $password)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: 380, maxHeight: 190)
            if let error { Text(error).foregroundColor(.red).font(.callout) }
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
                    if model.loading { ProgressView().controlSize(.small) }
                }
                .frame(minWidth: 140)
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(model.loading || school.isEmpty || user.isEmpty || password.isEmpty)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlassBackdrop())
    }
}

// MARK: - Hauptansicht

enum AppSection: String, CaseIterable, Identifiable {
    case today, timetable, subs, messages, events, learn, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Heute"
        case .timetable: return "Stundenplan"
        case .subs: return "Vertretungen"
        case .messages: return "Nachrichten"
        case .events: return "Termine"
        case .learn: return "Unterricht"
        case .settings: return "Einstellungen"
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.max"
        case .timetable: return "calendar"
        case .subs: return "arrow.left.arrow.right"
        case .messages: return "bubble.left.and.bubble.right"
        case .events: return "calendar.badge.clock"
        case .learn: return "book"
        case .settings: return "gearshape"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var selection: AppSection? = .today

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(AppSection.allCases) { s in
                    Label(s.title, systemImage: s.icon).tag(s)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 260)
        } detail: {
            switch selection ?? .today {
            case .today: DashboardView()
            case .timetable: TimetableView()
            case .subs: SubstitutionsView()
            case .messages: MessagesView()
            case .events: EventsView()
            case .learn: LearnView()
            case .settings: SettingsView()
            }
        }
        .task {
            // Alle 15 Minuten im Hintergrund aktualisieren, solange die App läuft.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 900_000_000_000)
                if model.creds != nil { await model.refresh() }
            }
        }
    }
}
