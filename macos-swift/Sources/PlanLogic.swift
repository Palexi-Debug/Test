import Foundation

enum LessonState { case normal, cancelled, changed(Substitution) }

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
        return p[day].filter { visible($0, t) }.sorted { $0.startMin < $1.startMin }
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
