import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lock: AppLock
    @EnvironmentObject var ap: Appearance
    @EnvironmentObject var layout: DashboardLayout
    @State private var lockError: String?
    @AppStorage("ap.backdrop") private var backdrop = false

    var body: some View {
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
                Toggle("Farbverlauf im Hintergrund", isOn: $backdrop)
                Picker("Größe (außer „Heute“)", selection: $ap.uiScale) {
                    Text("Klein 90 %").tag(0.9)
                    Text("Normal 100 %").tag(1.0)
                    Text("Größer 115 %").tag(1.15)
                    Text("Groß 130 %").tag(1.3)
                    Text("Sehr groß 150 %").tag(1.5)
                }
                Text("Die Animationen steuern das „Jetzt“-Badge und das Verschieben der Kacheln.")
                    .font(.footnote).foregroundColor(.secondary)
            }

            Section("Startseite") {
                Text("Kacheln ordnest du direkt auf „Heute“ mit „Bearbeiten“: ziehen, in Breite und Höhe ziehen, aus- und einblenden.")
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
                Text("Am Vortag um 16 Uhr und am Tag selbst um 6 Uhr als Mitteilung. Geplant wird bei jeder Aktualisierung; die App muss dafür gelegentlich laufen. Erlaube Mitteilungen für „Schulportal“ in den Systemeinstellungen, falls nichts erscheint.")
                    .font(.footnote).foregroundColor(.secondary)
            }

            Section("Sicherheit") {
                Toggle("App-Sperre (Touch ID / Passwort)", isOn: Binding(
                    get: { lock.enabled },
                    set: { on in
                        Task {
                            let ok = await lock.setEnabled(on)
                            lockError = ok ? nil : "Die App-Sperre konnte nicht geändert werden."
                        }
                    }))
                if let e = lockError { Text(e).font(.footnote).foregroundColor(.red) }
            }

            Section("App") {
                LabeledContent("Build", value: "\(Updater.currentBuild)")
                Button("Nach Updates suchen") { Task { await model.checkForUpdate() } }
                if let t = model.updateText { Text(t).font(.footnote).foregroundColor(.secondary) }
                Button("Fehler melden (GitHub)") {
                    if let u = URL(string: "https://github.com/Palexi-Debug/Test/issues") { NSWorkspace.shared.open(u) }
                }
            }

            Section {
                Text("Eigene macOS-App (SwiftUI). Inoffizieller Open-Source-Client für die Philipp-Reis-Schule, basiert auf Lanis Mobile (GPLv3). Enthalten: Heute (bearbeitbar), Stundenplan mit Bildexport, Vertretungen, Nachrichten (lesen), Termine, Unterricht, Erinnerungen, App-Sperre. Kein Uhren-Sync.")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .zoomed()
        .background(GlassBackdrop())
        .navigationTitle("Einstellungen")
        .onChange(of: ap.remind) { _ in Task { await Reminders.apply(model.snapshot) } }
        .onChange(of: ap.remindAll) { _ in Task { await Reminders.apply(model.snapshot) } }
    }
}
