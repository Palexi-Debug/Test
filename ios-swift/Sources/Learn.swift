import Foundation
import SwiftSoup
import SwiftUI

// MARK: - Modelle (Lerngruppen, Klausuren, Hausaufgaben)

struct StudyGroup: Codable, Hashable, Identifiable {
    var id: String
    var semester: String
    var name: String
    var sysId: String
    var teachers: [String]      // "Vorname Nachname (KRZ)"
}

struct GroupExam: Codable, Hashable, Identifiable {
    var id: String
    var courseId: String
    var courseName: String
    var date: Date
    var type: String
    var duration: String
    var hours: String
}

struct HomeworkItem: Codable, Hashable, Identifiable {
    var id: String
    var course: String
    var date: Date
    var topic: String
    var text: String
    var done: Bool
    var courseId: String? = nil
}

// MARK: - Parser (Portierung aus liblanis: study_groups/parser.dart, lessons/student_parser.dart)

enum LearnParsers {
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM.yyyy"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static func date(_ s: String) -> Date? {
        guard let re = try? NSRegularExpression(pattern: "\\d{2}\\.\\d{2}\\.\\d{4}"),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let r = Range(m.range, in: s) else { return nil }
        return dateFormatter.date(from: String(s[r]))
    }

    /// "Nachname, Vorname" -> "Vorname Nachname"
    private static func flipName(_ s: String) -> String {
        let p = s.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return p.count > 1 && !p[1].isEmpty ? "\(p[1]) \(p[0])" : s
    }

    static func studyGroups(html: String) throws -> (groups: [StudyGroup], exams: [GroupExam]) {
        let doc = try SwiftSoup.parse(html)
        var exams: [GroupExam] = []
        var groups: [StudyGroup] = []

        if let ex = try doc.getElementById("klausuren") {
            let head: [String] = try ex.select("thead tr th").array().map { Parsers.text($0) }
            for row in try ex.select("tbody tr").array() {
                guard (try? row.attr("data-type")) == "klausur" else { continue }
                let cid = (try? row.attr("data-lerngruppe")) ?? ""
                let id = (try? row.attr("data-id")) ?? ""
                if cid.isEmpty || id.isEmpty { continue }
                let cells = row.children().array()
                func cell(_ k: String) -> Element? {
                    guard let i = head.firstIndex(of: k), i < cells.count else { return nil }
                    return cells[i]
                }
                guard let d = date(Parsers.text(cell("Datum"))) else { continue }
                if let c = cell("Kurs") { _ = try? c.select("small").remove() }
                let name = Parsers.text(cell("Kurs"))
                exams.append(GroupExam(
                    id: id, courseId: cid, courseName: name.isEmpty ? "Unbekannt" : name, date: d,
                    type: Parsers.text(cell("Art")), duration: Parsers.text(cell("Dauer")),
                    hours: Parsers.text(cell("Stunden"))))
            }
        }

        if let lg = try doc.getElementById("LGs") {
            let head: [String] = try lg.select("thead tr th").array().map { Parsers.text($0) }
            for row in try lg.select("tbody tr").array() {
                let id = (try? row.attr("data-id")) ?? ""
                if id.isEmpty { continue }
                let cells = row.children().array()
                func cell(_ k: String) -> Element? {
                    guard let i = head.firstIndex(of: k), i < cells.count else { return nil }
                    return cells[i]
                }
                var teachers: [String] = []
                if let tc = cell("Lehrkraft") {
                    for t in tc.children().array() {
                        let krz = Parsers.text(try? t.select("button.btn.btn-primary.dropdown-toggle").first())
                        if krz.isEmpty { continue }
                        var name = ""
                        let links: [Element] = (try? t.select("ul.dropdown-menu a").array()) ?? []
                        for a in links {
                            let s = Parsers.text(a)
                            if s.isEmpty || s.contains("[AT]") || s.contains("@") || s.contains("[DOT]") { continue }
                            name = flipName(s)
                            break
                        }
                        teachers.append(name.isEmpty ? krz : "\(name) (\(krz))")
                    }
                }
                var sys = ""
                if let kn = cell("Kursname") {
                    let raw = Parsers.text(try? kn.select("small").first())
                    sys = raw.hasPrefix("(") && raw.hasSuffix(")") && raw.count > 2
                        ? String(raw.dropFirst().dropLast()) : raw
                    _ = try? kn.select("small").remove()
                }
                let nm = Parsers.text(cell("Kursname"))
                groups.append(StudyGroup(
                    id: id, semester: Parsers.text(cell("Halbjahr")),
                    name: nm.isEmpty ? "Unbekannt" : nm, sysId: sys, teachers: teachers))
            }
        }
        return (groups, exams.sorted { $0.date < $1.date })
    }

    /// Zahl am Anfang eines Texts („2“, „2 Std.“), sonst 0.
    static func leadingInt(_ s: String) -> Int {
        let digits = s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(while: { $0.isNumber })
        return Int(digits) ?? 0
    }

    struct AttendanceResult {
        var courses: [CourseAttendance] = []
        var debug = ""
        var hasCounts: Bool { courses.contains { $0.counts.values.contains { $0 > 0 } } }
    }

    /// Tabelle „anwesend“ aus meinunterricht.php (Kurs/Lehrkraft + je eine Spalte pro Anwesenheitsart).
    static func attendance(html: String) -> AttendanceResult {
        var res = AttendanceResult()
        guard let doc = try? SwiftSoup.parse(html) else { res.debug = "Seite nicht lesbar"; return res }
        var tableOpt: Element? = (try? doc.getElementById("anwesend")) ?? nil
        if tableOpt == nil {
            // Notfall: irgendeine Tabelle mit Spalte „Kurs“ und „anwesend“
            for t in (try? doc.select("table").array()) ?? [] {
                let h = ((try? t.select("th").array()) ?? []).map { Parsers.text($0).lowercased() }
                if h.contains("kurs") && h.contains(where: { $0.contains("anwesend") }) { tableOpt = t; break }
            }
        }
        guard let table = tableOpt else {
            res.debug = "Tabelle „anwesend“ nicht gefunden (Seite \(html.count) Zeichen)"
            return res
        }
        let headRow = ((try? table.select("thead > tr").first()) ?? nil) ?? ((try? table.select("tr").first()) ?? nil)
        let head: [String] = (headRow?.children().array() ?? []).map { Parsers.text($0).lowercased() }
        var rows = (try? table.select("tbody > tr").array()) ?? []
        if rows.isEmpty { rows = Array(((try? table.select("tr").array()) ?? []).dropFirst()) }
        res.debug = "Kopf: \(head)\nZeilen: \(rows.count)"
        for (n, row) in rows.enumerated() {
            let cells = row.children().array()
            for c in cells { _ = try? c.select("div.hidden.hidden_encoded").remove() }
            let texts = cells.map { Parsers.text($0) }
            if n < 2 { res.debug += "\nZeile \(n + 1): \(texts)" }
            var name = "", teacher = ""
            var counts: [String: Int] = [:]
            for (i, key) in head.enumerated() where i < texts.count {
                if key == "kurs" { name = texts[i]; continue }
                if key == "lehrkraft" { teacher = texts[i]; continue }
                if key.isEmpty { continue }
                counts[key] = leadingInt(texts[i])
            }
            if name.isEmpty { name = texts.first ?? "" }
            if name.isEmpty { continue }
            res.courses.append(CourseAttendance(name: name, teacher: teacher, counts: counts))
        }
        return res
    }

    /// Kurse („Mappen“) der Seite mit Link zur Kursseite.
    static func courseLinks(html: String) -> [(name: String, href: String)] {
        guard let doc = try? SwiftSoup.parse(html),
              let mappen = (try? doc.getElementById("mappen")) ?? nil else { return [] }
        var out: [(String, String)] = []
        for a in (try? mappen.select("a.btn.btn-primary").array()) ?? [] {
            let href = (try? a.attr("href")) ?? ""
            if href.isEmpty { continue }
            var card: Element? = a
            var name = ""
            for _ in 0..<6 {
                card = card?.parent()
                if let h2 = (try? card?.select("h2").first()) ?? nil { name = Parsers.text(h2); break }
            }
            out.append((name.isEmpty ? href : name, href))
        }
        return out
    }

    /// Anwesenheit eines Kurses von dessen Kursseite („attendanceTable“: Art → Anzahl).
    static func courseAttendance(html: String) -> [String: Int] {
        guard let doc = try? SwiftSoup.parse(html),
              let sec = (try? doc.getElementById("attendanceTable")) ?? nil else { return [:] }
        var out: [String: Int] = [:]
        for row in (try? sec.select("table > tbody > tr").array()) ?? [] {
            let c = row.children().array()
            guard c.count >= 2 else { continue }
            _ = try? row.select(".hidden_encoded").remove()
            out[Parsers.text(c[0]).lowercased()] = leadingInt(Parsers.text(c[1]))
        }
        return out
    }

    static func homework(html: String) throws -> [HomeworkItem] {
        let doc = try SwiftSoup.parse(html)
        var names: [String: String] = [:]
        if let m = try doc.getElementById("mappen"), let row = try m.getElementsByClass("row").first() {
            for c in row.children().array() {
                guard let a = try c.select("a.btn.btn-primary").first() else { continue }
                let href = (try? a.attr("href")) ?? ""
                names[href] = Parsers.text(try? c.select("h2").first())
            }
        }
        var out: [HomeworkItem] = []
        for tr in try doc.select("tr.printable").array() {
            guard let dEl = try tr.select(".datum").first(),
                  let d = date(Parsers.text(dEl)) else { continue }
            guard let hw = try tr.select(".realHomework").first() else { continue }
            let link = try tr.select("td > h3 > a").first()
            let href = (try? link?.attr("href")) ?? ""
            let course = names[href] ?? Parsers.text(link)
            let entry = (try? tr.attr("data-entry")) ?? ""
            let done = try tr.select(".undone").array().isEmpty
            out.append(HomeworkItem(
                id: entry.isEmpty ? "\(course)-\(d.timeIntervalSince1970)" : entry,
                course: course.isEmpty ? "Unterricht" : course, date: d,
                topic: ExtraParsers.unescape(Parsers.text(try? tr.select(".thema").first())),
                text: ExtraParsers.unescape(Parsers.text(hw)), done: done,
                courseId: href.components(separatedBy: "id=").dropFirst().first.map { String($0.prefix { $0 != "&" }) }))
        }
        return out.sorted { $0.date > $1.date }
    }
}

// MARK: - Portal-Abruf

extension PortalClient {
    private func getFollowing(_ url: String) async throws -> String {
        var current = url
        for _ in 0..<4 {
            let r = try await send(current)
            guard let loc = r.location, !loc.isEmpty else { return r.body }
            if let u = URL(string: loc, relativeTo: URL(string: current)) { current = u.absoluteString }
            else { return r.body }
        }
        return try await send(current).body
    }

    /// Hausaufgabe als erledigt / offen markieren (wie auf Android: sus_homeworkDone).
    func setHomework(courseId: String, entry: String, done: Bool) async throws -> Bool {
        let r = try await send("https://start.schulportal.hessen.de/meinunterricht.php", method: "POST",
                               form: ["a": "sus_homeworkDone", "entry": entry, "id": courseId,
                                      "b": done ? "done" : "undone"],
                               headers: ["X-Requested-With": "XMLHttpRequest",
                                         "Origin": "https://start.schulportal.hessen.de",
                                         "Referer": "https://start.schulportal.hessen.de/meinunterricht.php"])
        return r.body.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    func studyGroupsHTML() async throws -> String {
        try await getFollowing("https://start.schulportal.hessen.de/lerngruppen.php")
    }

    func courseHTML(_ href: String) async throws -> String {
        let url = href.hasPrefix("http") ? href
            : "https://start.schulportal.hessen.de/" + (href.hasPrefix("/") ? String(href.dropFirst()) : href)
        return try await getFollowing(url)
    }

    func lessonsHTML() async throws -> String {
        let t = Int(Date().timeIntervalSince1970 * 1000)
        return try await getFollowing("https://start.schulportal.hessen.de/meinunterricht.php?cacheBreaker=\(t)")
    }
}

// MARK: - Ansicht

private enum LearnFmt {
    static func make(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "de_DE")
        d.dateFormat = f
        return d
    }
    static let short = make("EEE, d. MMM")
    static let long = make("EEEE, d. MMMM yyyy")
}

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
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title).fontWeight(on ? .semibold : .regular)
                if count > 0 {
                    Text("\(count)").font(.caption.bold())
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill((on ? Color.white : Color.accentColor).opacity(0.25)))
                }
            }
            .font(.subheadline)
            .foregroundColor(on ? .white : .primary)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glassPillIf(on, tint: .accentColor)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StatusBanner(date: model.snapshot.learnAt)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        tabChip(0, "checklist", "Hausaufgaben", count: openCount)
                        tabChip(1, "person.3", "Lerngruppen", count: (model.snapshot.groups ?? []).count)
                        tabChip(2, "doc.text", "Klausuren", count: upcomingExams)
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical, 8)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        switch tab {
                        case 0: homeworkList
                        case 1: groupList
                        default: examList
                        }
                    }
                    .padding(.horizontal).padding(.bottom, 16)
                }
                .refreshable { await model.refresh() }
            }
            .zoomed()
            .background(GlassBackdrop())
            .navigationTitle("Unterricht")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
    }

    private func empty(_ text: String) -> some View {
        Text(model.loading ? "Lade …" : text)
            .foregroundColor(.secondary).padding(.top, 30).frame(maxWidth: .infinity)
    }

    private func hwCard(_ h: HomeworkItem) -> some View {
        HomeworkCard(h: h, onToggle: {
            Task { await model.setHomework(h, done: !h.done) }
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
                let ex = (model.snapshot.exams ?? []).filter { $0.courseId == g.id && $0.date >= Calendar.current.startOfDay(for: Date()) }
                ForEach(ex) { e in
                    Label("\(e.type.isEmpty ? "Klausur" : e.type): \(LearnFmt.short.string(from: e.date))",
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
        let past = exams.filter { $0.date < start }.reversed()
        if exams.isEmpty { empty("Keine Klausuren eingetragen.") }
        if !upcoming.isEmpty {
            Text("Anstehend").font(.headline).padding(.horizontal, 4)
            ForEach(upcoming) { examCard($0, tint: .red) }
        }
        if !past.isEmpty {
            Text("Vergangen").font(.headline).padding(.horizontal, 4).padding(.top, 6)
            ForEach(Array(past)) { examCard($0, tint: nil) }
        }
    }

    private func examCard(_ e: GroupExam, tint: Color?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(e.courseName).font(.headline)
            Text(LearnFmt.long.string(from: e.date)).font(.subheadline)
            Text([e.type, e.duration, e.hours.isEmpty ? "" : "Std. \(e.hours)"]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.footnote).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).glassCard(tint: tint)
    }
}
