import Foundation

enum LessonState { case normal, cancelled, changed(Substitution) }

/// Vom Nutzer ausgeblendete Stunden: "c|Fach|Lehrer" = Fach immer, "s|Fach|Tag|Start" = nur diese Stunde.
enum HiddenLessons {
    static let key = "ap.hiddenLessons"

    static var all: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func courseKey(_ l: Lesson) -> String { "c|\(l.name)|\(l.teacher)" }

    static func slotKey(_ l: Lesson, day: Int) -> String { "s|\(l.name)|\(day)|\(l.startMin)" }

    static func isHidden(_ l: Lesson, day: Int) -> Bool {
        let a = all
        if a.isEmpty { return false }
        return a.contains(courseKey(l)) || a.contains(slotKey(l, day: day))
    }

    static func label(_ k: String) -> String {
        let p = k.components(separatedBy: "|")
        if p.count >= 3, p[0] == "c" {
            return p[2].isEmpty ? "\(p[1]) (immer)" : "\(p[1]) · \(p[2]) (immer)"
        }
        if p.count >= 4, p[0] == "s", let d = Int(p[2]), let m = Int(p[3]), d >= 0, d < dayShort.count {
            return "\(p[1]) · \(dayShort[d]) \(Fmt.minutes(m))"
        }
        return k
    }
}

/// Gemeinsame Stundenplan-Logik (G/U-Woche, Vertretungen, aktuelle Stunde).
enum PlanLogic {
    static func monday(_ t: Timetable) -> Date {
        if let s = t.weekDate, let d = Fmt.iso.date(from: s) { return d }
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        return cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
    }

    static func weekLetter(_ t: Timetable) -> String {
        let w = t.weekBadge.uppercased()
        return w.hasPrefix("G") ? "G" : (w.hasPrefix("U") ? "U" : "")
    }

    static func visible(_ l: Lesson, _ t: Timetable) -> Bool {
        let b = l.badge.uppercased()
        guard b == "G" || b == "U" else { return true }
        let letter = weekLetter(t)
        return letter.isEmpty || letter == b
    }

    static func plan(_ t: Timetable, own: Bool) -> [[Lesson]] {
        own ? (t.own ?? t.all) : t.all
    }

    static func dayCount(_ t: Timetable, own: Bool) -> Int {
        min(max(plan(t, own: own).count, 5), 7)
    }

    static func lessons(_ t: Timetable, own: Bool, day: Int) -> [Lesson] {
        let p = plan(t, own: own)
        guard day >= 0, day < p.count else { return [] }
        return p[day].filter { visible($0, t) && !HiddenLessons.isHidden($0, day: day) }.sorted { $0.startMin < $1.startMin }
    }

    static func hourNumbers(_ l: Lesson, _ t: Timetable) -> [Int] {
        t.rows.filter { $0.startMin < l.endMin && $0.endMin > l.startMin }
            .compactMap { Int($0.label.filter(\.isNumber)) }
    }

    static func state(_ l: Lesson, dayIndex: Int, _ t: Timetable, _ subs: [Substitution]) -> LessonState {
        let cal = Calendar.current
        guard let date = cal.date(byAdding: .day, value: dayIndex, to: monday(t)) else { return .normal }
        let key = Fmt.key.string(from: date)
        let hours = hourNumbers(l, t)
        let name = l.name.lowercased()
        for s in subs where s.date == key {
            guard !Set(s.hours).isDisjoint(with: hours) else { continue }
            let subj = [s.fachAlt, s.fach].map { $0.lowercased() }
            guard subj.contains(name)
                    || (!l.teacher.isEmpty && s.lehrer.lowercased() == l.teacher.lowercased()) else { continue }
            return s.isCancel ? .cancelled : .changed(s)
        }
        return .normal
    }

    /// Betrifft die Vertretung eine meiner Stunden? (Fach oder Lehrkraft und Stunde passen.)
    static func isMine(_ s: Substitution, _ t: Timetable?) -> Bool {
        guard let t, let own = t.own, let d = Fmt.key.date(from: s.date) else { return true }
        let day = (Calendar.current.component(.weekday, from: d) + 5) % 7
        guard day >= 0, day < own.count else { return false }
        for l in own[day] {
            let hours = hourNumbers(l, t)
            guard !Set(s.hours).isDisjoint(with: hours) else { continue }
            let subj = [s.fachAlt, s.fach].map { $0.lowercased() }
            if subj.contains(l.name.lowercased())
                || (!l.teacher.isEmpty && s.lehrer.lowercased() == l.teacher.lowercased()) { return true }
        }
        return false
    }

    static var todayIndex: Int { (Calendar.current.component(.weekday, from: Date()) + 5) % 7 }

    static var nowMin: Int {
        let c = Calendar.current
        return c.component(.hour, from: Date()) * 60 + c.component(.minute, from: Date())
    }

    static func isNow(_ l: Lesson, dayIndex: Int) -> Bool {
        dayIndex == todayIndex && nowMin >= l.startMin && nowMin < l.endMin
    }

    static func isCancelled(_ s: LessonState) -> Bool {
        if case .cancelled = s { return true }
        return false
    }
}
