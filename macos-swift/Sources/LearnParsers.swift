import Foundation
import SwiftSoup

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


    /// Tabelle „anwesend“ aus meinunterricht.php (wie liblanis student_parser.dart).
    static func attendance(html: String) -> [CourseAttendance] {
        guard let doc = try? SwiftSoup.parse(html),
              let table = try? doc.getElementById("anwesend") else { return [] }
        // wie Android: nur die erste Kopfzeile, alle Zellen (th oder td)
        let head: [String] = ((try? table.select("thead > tr").first()?.children().array()) ?? [])
            .map { Parsers.text($0).lowercased() }
        var out: [CourseAttendance] = []
        for row in (try? table.select("tbody > tr").array()) ?? [] {
            let cells = row.children().array()
            var name = "", teacher = ""
            var counts: [String: Int] = [:]
            for (i, key) in head.enumerated() where i < cells.count {
                _ = try? cells[i].select("div.hidden.hidden_encoded").remove()
                let v = Parsers.text(cells[i])
                if key == "kurs" { name = v; continue }
                if key == "lehrkraft" { teacher = v; continue }
                counts[key] = Int(v) ?? 0
            }
            if name.isEmpty { continue }
            out.append(CourseAttendance(name: name, teacher: teacher, counts: counts))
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
                text: ExtraParsers.unescape(Parsers.text(hw)), done: done))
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

    func studyGroupsHTML() async throws -> String {
        try await getFollowing("https://start.schulportal.hessen.de/lerngruppen.php")
    }

    func lessonsHTML() async throws -> String {
        let t = Int(Date().timeIntervalSince1970 * 1000)
        return try await getFollowing("https://start.schulportal.hessen.de/meinunterricht.php?cacheBreaker=\(t)")
    }
}
