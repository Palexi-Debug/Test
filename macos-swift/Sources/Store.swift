import Foundation
import Security

/// Zugangsdaten im Schlüsselbund (klassischer macOS-Schlüsselbund, braucht keine
/// Entitlements). Schlägt das Speichern fehl, bleiben sie bis zum App-Ende im Speicher.
enum Keychain {
    private static let service = "de.palexi.schulportal"
    private static var memory: Credentials?

    static func save(_ c: Credentials) {
        memory = c
        guard let data = try? JSONEncoder().encode(c) else { return }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: "login"]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> Credentials? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: "login",
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
           let data = out as? Data,
           let c = try? JSONDecoder().decode(Credentials.self, from: data) { return c }
        return memory
    }

    static func delete() {
        memory = nil
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: "login"]
        SecItemDelete(q as CFDictionary)
    }
}

enum Cache {
    private static var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Schulportal", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("snapshot.json")
    }

    static func load() -> Snapshot {
        guard let d = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Snapshot.self, from: d) else { return Snapshot() }
        return s
    }

    static func save(_ s: Snapshot) {
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: url, options: .atomic) }
    }

    static func clear() { try? FileManager.default.removeItem(at: url) }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var creds: Credentials?
    @Published var snapshot: Snapshot
    @Published var loading = false
    @Published var message: String?
    @Published var subsDebug = ""
    @Published var attDebug = ""
    @Published var offline = false
    @Published var updateText: String?

    private let client = PortalClient()

    init() {
        creds = Keychain.load()
        snapshot = Cache.load()
        if creds != nil { Task { await refresh() } }
    }

    func login(_ c: Credentials) async -> String? {
        loading = true
        defer { loading = false }
        do {
            try await client.login(c)
        } catch {
            return error.localizedDescription
        }
        Keychain.save(c)
        creds = c
        await refresh()
        return nil
    }

    func logout() {
        Keychain.delete()
        Cache.clear()
        WidgetSync.clear()
        Task { await Reminders.clear() }
        creds = nil
        snapshot = Snapshot()
        message = nil
    }

    func refresh() async {
        guard let c = creds, !loading else { return }
        loading = true
        defer { loading = false }
        var problems: [String] = []
        do {
            try await client.login(c)
            offline = false
        } catch PortalError.network {
            offline = true
            message = "Offline – gespeicherte Daten werden angezeigt."
            return
        } catch PortalError.down {
            offline = true
            message = "Schulportal gerade nicht erreichbar – gespeicherte Daten werden angezeigt."
            return
        } catch {
            message = error.localizedDescription
            return
        }

        do {
            let html = try await client.timetableHTML()
            snapshot.timetable = try Parsers.timetable(html: html)
            snapshot.timetableAt = Date()
        } catch { problems.append("Stundenplan: \(error.localizedDescription)") }

        do {
            snapshot.substitutions = try await loadSubstitutions(c)
            snapshot.substitutionsAt = Date()
        } catch { problems.append("Vertretungen: \(error.localizedDescription)") }

        do {
            let cal = Calendar.current
            let from = cal.date(byAdding: .day, value: -14, to: Date()) ?? Date()
            let to = cal.date(byAdding: .day, value: 200, to: Date()) ?? Date()
            snapshot.events = try await client.calendar(from: from, to: to)
            snapshot.eventsAt = Date()
        } catch { problems.append("Termine: \(error.localizedDescription)") }

        do {
            snapshot.messages = try await client.messageHeaders()
            snapshot.messagesAt = Date()
        } catch { problems.append("Nachrichten: \(error.localizedDescription)") }

        do {
            let g = try LearnParsers.studyGroups(html: try await client.studyGroupsHTML())
            snapshot.groups = g.groups
            snapshot.exams = g.exams
        } catch { problems.append("Lerngruppen: \(error.localizedDescription)") }

        do {
            let lhtml = try await client.lessonsHTML()
            snapshot.homework = try LearnParsers.homework(html: lhtml)
            var att = LearnParsers.attendance(html: lhtml)
            if !att.hasCounts {
                // Übersichtstabelle leer/unlesbar: jede Kursseite einzeln lesen (wie Android-Detailansicht)
                var viaCourses: [CourseAttendance] = []
                for link in LearnParsers.courseLinks(html: lhtml) {
                    if let h = try? await client.courseHTML(link.href) {
                        let counts = LearnParsers.courseAttendance(html: h)
                        if !counts.isEmpty { viaCourses.append(CourseAttendance(name: link.name, teacher: "", counts: counts)) }
                    }
                }
                att.debug += "\nKursseiten: \(viaCourses.count) mit Daten"
                if !viaCourses.isEmpty { att.courses = viaCourses }
            }
            snapshot.attendance = att.courses
            attDebug = att.debug
            snapshot.learnAt = Date()
        } catch { problems.append("Hausaufgaben: \(error.localizedDescription)") }

        Cache.save(snapshot)
        WidgetSync.push(snapshot)
        message = problems.isEmpty ? nil : problems.joined(separator: "\n")
        await Reminders.apply(snapshot)
    }

    /// Hausaufgabe abhaken: sofort in der Anzeige, dann am Portal; bei Fehler zurückdrehen.
    func setHomework(_ h: HomeworkItem, done: Bool) async {
        guard let cid = h.courseId, !cid.isEmpty, !h.id.isEmpty else {
            message = "Hausaufgabe lässt sich hier nicht abhaken (Kurs-ID fehlt)."
            return
        }
        func apply(_ v: Bool) {
            if let i = snapshot.homework?.firstIndex(where: { $0.id == h.id }) {
                snapshot.homework?[i].done = v
                Cache.save(snapshot)
            }
        }
        apply(done)
        do {
            var ok: Bool
            do { ok = try await client.setHomework(courseId: cid, entry: h.id, done: done) }
            catch {
                guard let c = creds else { throw error }
                try await client.login(c)
                ok = try await client.setHomework(courseId: cid, entry: h.id, done: done)
            }
            if !ok { apply(!done); message = "Das Portal hat das Abhaken nicht angenommen." }
        } catch {
            apply(!done)
            message = "Hausaufgabe: \(error.localizedDescription)"
        }
    }

    /// Lädt eine ganze Unterhaltung (erneuert bei Bedarf die Sitzung).
    func loadConversation(_ id: String) async throws -> Conversation {
        do {
            return try await client.conversation(id: id)
        } catch {
            guard let c = creds else { throw error }
            try await client.login(c)
            return try await client.conversation(id: id)
        }
    }

    private func loadSubstitutions(_ c: Credentials, retry: Bool = true) async throws -> [Substitution] {
        let shell = try await client.substitutionsHTML()
        if shell.contains("Fehler - Schulportal Hessen - ") {
            if retry { try await client.login(c); return try await loadSubstitutions(c, retry: false) }
            throw PortalError.parse("Anmeldung abgelaufen")
        }
        let dates = Parsers.substitutionDates(shell: shell)
        var dbg = "Seite: \(shell.count) Zeichen, Tage: \(dates.isEmpty ? "keine" : dates.joined(separator: ", "))"
        snapshot.substitutionDates = dates
        var infos: [String: [DayInfo]] = [:]
        for d in dates { infos[d] = Parsers.dayInfos(shell: shell, date: d) }
        snapshot.dayInfos = infos
        let fromPage = Parsers.substitutionsNonAJAX(shell: shell)
        dbg += "\nTabellen auf der Seite: \(fromPage.count) Einträge"

        var all: [Substitution] = []
        var allSentinel = !dates.isEmpty
        for d in dates {
            var body = try await client.substitutionsDay(d, full: true)
            var how = "ganzer Plan"
            if Parsers.isSentinel(body) {
                body = try await client.substitutionsDay(d, full: false)
                how = "persönlich"
            }
            let t = body.trimmingCharacters(in: .whitespacesAndNewlines)
            dbg += "\n\(d) (\(how)): \(t.count) Zeichen „\(t.prefix(40))“"
            if body.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") {
                dbg += " [HTML statt Liste]"
                body = "-1"
            }
            if Parsers.isSentinel(body) {
                let page = fromPage.filter { $0.date == d }
                dbg += " → Seite: \(page.count)"
                all += page
            } else {
                allSentinel = false
                all += try Parsers.substitutionsDay(body: body, date: d)
            }
        }
        if dates.isEmpty { all = fromPage }
        if retry, allSentinel, fromPage.isEmpty {
            try await client.login(c)   // Sitzung abgelaufen: einmal neu anmelden
            return try await loadSubstitutions(c, retry: false)
        }
        subsDebug = dbg + "\nErgebnis: \(all.count) Einträge"
        return all
    }

    func checkForUpdate() async {
        updateText = await Updater.check()
    }
}
