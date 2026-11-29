import Foundation
import UserNotifications

/// Erinnerungen für Klausuren und Termine als lokale Mitteilungen:
/// am Vortag um 16 Uhr ("Morgen: …") und am Tag um 6 Uhr ("Heute: …").
/// Sie werden bei jeder Aktualisierung neu geplant (die App muss dafür gelegentlich laufen).
enum Reminders {
    private static let keywords = ["klausur", "arbeit", "test", "prüfung", "pruefung", "abitur",
                                   "lernzielkontrolle", "vergleichsarbeit", "schulaufgabe", "exam", "lk "]

    private static func important(_ text: String) -> Bool {
        let t = text.lowercased() + " "
        return keywords.contains { t.contains($0) }
    }

    static func clear() async {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    static func apply(_ s: Snapshot) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let d = UserDefaults.standard
        guard d.bool(forKey: "ap.remind") else { return }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }
        let all = d.bool(forKey: "ap.remindAll")

        var items: [(id: String, title: String, day: Date)] = []
        let cal = Calendar.current
        for e in s.events ?? [] where all || important(e.title + " " + e.category) {
            items.append((id: "ev-\(e.id)", title: e.title, day: cal.startOfDay(for: e.start)))
        }
        for x in s.exams ?? [] {
            let t = (x.type.isEmpty ? "Klausur" : x.type) + ": " + x.courseName
            items.append((id: "ex-\(x.id)", title: t, day: cal.startOfDay(for: x.date)))
        }

        let now = Date()
        items = items.filter { $0.day > cal.startOfDay(for: now) || cal.isDateInToday($0.day) }
            .sorted { $0.day < $1.day }
        var count = 0
        for it in items {
            guard count < 28 else { break }
            let eve = cal.date(byAdding: .day, value: -1, to: it.day)
                .flatMap { cal.date(bySettingHour: 16, minute: 0, second: 0, of: $0) }
            let morning = cal.date(bySettingHour: 6, minute: 0, second: 0, of: it.day)
            let plan: [(Date?, String, String)] = [(eve, "Morgen: ", "v"), (morning, "Heute: ", "t")]
            for (whenOpt, prefix, tag) in plan {
                guard let when = whenOpt, when > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = prefix + it.title
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: when)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let req = UNNotificationRequest(identifier: "\(it.id)-\(tag)", content: content, trigger: trigger)
                try? await center.add(req)
                count += 1
            }
        }
    }
}
