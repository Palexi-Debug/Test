import Foundation

/// Daten, die die App für das Homescreen-Widget bereitstellt.
/// Liegt in der App-Gruppe (gemeinsamer Ordner von App und Widget).
struct FeedLesson: Codable, Hashable {
    var s: Int          // Start (Minuten seit Mitternacht)
    var e: Int          // Ende
    var n: String       // Fach
    var r: String       // Raum
    var x: Bool         // entfällt
}

struct Feed: Codable {
    var updated: Date
    var days: [String: [FeedLesson]]   // "yyyy-MM-dd" -> Stunden
}

enum SharedStore {
    static let defaultGroup = "group.de.palexi.schulportal"

    /// AltStore schreibt die tatsächliche (umbenannte) Gruppe in die Info.plist.
    static var groupID: String {
        if let a = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let g = a.first, !g.isEmpty { return g }
        return defaultGroup
    }

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("feed.json")
    }

    static var available: Bool { fileURL != nil }

    static func write(_ feed: Feed) {
        guard let url = fileURL, let d = try? JSONEncoder().encode(feed) else { return }
        try? d.write(to: url, options: .atomic)
    }

    static func read() -> Feed? {
        guard let url = fileURL, let d = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Feed.self, from: d)
    }

    static func clear() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
    }

    static func dayKey(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: d)
    }
}
