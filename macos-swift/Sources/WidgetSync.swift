import Foundation
import WidgetKit

/// Baut aus dem Stundenplan den Widget-Datensatz (wie auf Android: gefiltert nach
/// G/U-Woche, eigene Stunden, Vertretungen) und stößt das Widget zum Neuladen an.
enum WidgetSync {
    static func push(_ s: Snapshot) {
        guard let feed = build(s) else { return }
        SharedStore.write(feed)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func clear() {
        SharedStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func build(_ s: Snapshot) -> Feed? {
        guard let t = s.timetable else { return nil }
        let plan = t.own ?? t.all
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2

        let iso = DateFormatter()
        iso.dateFormat = "yyyy-MM-dd"
        iso.locale = Locale(identifier: "en_US_POSIX")
        let de = DateFormatter()
        de.dateFormat = "dd.MM.yyyy"
        de.locale = Locale(identifier: "en_US_POSIX")

        let monday: Date = {
            if let w = t.weekDate, let d = iso.date(from: w) { return d }
            return cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        }()
        let w = t.weekBadge.uppercased()
        let baseLetter = w.hasPrefix("G") ? "G" : (w.hasPrefix("U") ? "U" : "")

        var days: [String: [FeedLesson]] = [:]
        let today = cal.startOfDay(for: Date())
        for off in 0..<14 {
            guard let d = cal.date(byAdding: .day, value: off, to: today) else { continue }
            let wd = (cal.component(.weekday, from: d) + 5) % 7
            guard wd < 5, wd < plan.count else { continue }

            // G/U wechselt pro Woche, ausgehend von der angezeigten Woche
            let dm = cal.dateInterval(of: .weekOfYear, for: d)?.start ?? d
            let weeks = Int((dm.timeIntervalSince(monday) / 604_800).rounded())
            var letter = baseLetter
            if !letter.isEmpty, weeks % 2 != 0 { letter = letter == "G" ? "U" : "G" }

            let subs = s.substitutions.filter { $0.date == de.string(from: d) }
            var list: [FeedLesson] = []
            for l in plan[wd] {
                let b = l.badge.uppercased()
                if (b == "G" || b == "U"), !letter.isEmpty, letter != b { continue }
                var room = l.room
                var cancelled = false
                let hours = t.rows.filter { $0.startMin < l.endMin && $0.endMin > l.startMin }
                    .compactMap { Int($0.label.filter(\.isNumber)) }
                let name = l.name.lowercased()
                for sb in subs {
                    guard !Set(sb.hours).isDisjoint(with: hours) else { continue }
                    let subj = [sb.fachAlt, sb.fach].map { $0.lowercased() }
                    guard subj.contains(name)
                            || (!l.teacher.isEmpty && sb.lehrer.lowercased() == l.teacher.lowercased())
                    else { continue }
                    if sb.isCancel { cancelled = true } else if !sb.raum.isEmpty { room = sb.raum }
                    break
                }
                list.append(FeedLesson(s: l.startMin, e: l.endMin, n: l.name, r: room, x: cancelled))
            }
            days[iso.string(from: d)] = list.sorted { $0.s < $1.s }
        }
        return Feed(updated: Date(), days: days)
    }
}
