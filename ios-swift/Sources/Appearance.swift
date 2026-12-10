import SwiftUI
import UIKit

// MARK: - Einstellungen zum Aussehen

enum ThemeMode: String, CaseIterable, Identifiable {
    case system = "System", light = "Hell", dark = "Dunkel"
    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AnimLevel: String, CaseIterable, Identifiable {
    case off = "Aus", subtle = "Dezent", lively = "Lebendig"
    var id: String { rawValue }
}

@MainActor
final class Appearance: ObservableObject {
    private static let d = UserDefaults.standard

    @Published var accentHex: String { didSet { Self.d.set(accentHex, forKey: "ap.accent") } }
    @Published var mode: ThemeMode { didSet { Self.d.set(mode.rawValue, forKey: "ap.mode") } }
    @Published var anim: AnimLevel { didSet { Self.d.set(anim.rawValue, forKey: "ap.anim") } }
    @Published var subsInPlan: Bool { didSet { Self.d.set(subsInPlan, forKey: "ap.subsInPlan") } }
    @Published var dimCancelled: Bool { didSet { Self.d.set(dimCancelled, forKey: "ap.dimCancelled") } }
    @Published var remind: Bool { didSet { Self.d.set(remind, forKey: "ap.remind") } }
    @Published var remindAll: Bool { didSet { Self.d.set(remindAll, forKey: "ap.remindAll") } }
    @Published var uiScale: Double { didSet { Self.d.set(uiScale, forKey: "ap.uiScale") } }
    @Published var hiddenLessons: [String] { didSet { Self.d.set(hiddenLessons, forKey: HiddenLessons.key) } }

    init() {
        let d = Self.d
        accentHex = d.string(forKey: "ap.accent") ?? "0A84FF"
        mode = ThemeMode(rawValue: d.string(forKey: "ap.mode") ?? "") ?? .system
        anim = AnimLevel(rawValue: d.string(forKey: "ap.anim") ?? "") ?? .subtle
        subsInPlan = d.object(forKey: "ap.subsInPlan") as? Bool ?? true
        dimCancelled = d.object(forKey: "ap.dimCancelled") as? Bool ?? true
        remind = d.bool(forKey: "ap.remind")
        remindAll = d.bool(forKey: "ap.remindAll")
        uiScale = d.object(forKey: "ap.uiScale") as? Double ?? 1.0
        hiddenLessons = d.stringArray(forKey: HiddenLessons.key) ?? []
    }

    func hideLesson(_ key: String) {
        if !hiddenLessons.contains(key) { hiddenLessons.append(key) }
    }

    func showLesson(_ key: String) {
        hiddenLessons.removeAll { $0 == key }
    }

    var accent: Color { Color(hex: accentHex) }

    var accentBinding: Binding<Color> {
        Binding(get: { Color(hex: self.accentHex) },
                set: { self.accentHex = $0.hexString })
    }

    /// Animation für Layout-Änderungen je nach Einstellung.
    var layoutAnimation: Animation? {
        switch anim {
        case .off: return nil
        case .subtle: return .easeInOut(duration: 0.2)
        case .lively: return .spring(response: 0.4, dampingFraction: 0.7)
        }
    }
}

extension Color {
    init(hex: String) {
        let v = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0x0A84FF
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }

    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()),
                      Int((b * 255).rounded()))
    }
}

// MARK: - Formatierung

enum Fmt {
    static func make(_ f: String, _ locale: String = "de_DE") -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: locale)
        d.dateFormat = f
        return d
    }
    static let day = make("EEEE, d. MMMM")
    static let short = make("EEE, d. MMM")
    static let long = make("EEEE, d. MMMM yyyy")
    static let time = make("HH:mm")
    static let key = make("dd.MM.yyyy", "en_US_POSIX")
    static let iso = make("yyyy-MM-dd", "en_US_POSIX")
    static func minutes(_ m: Int) -> String { String(format: "%d:%02d", m / 60, m % 60) }
}

let dayNames = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
let dayShort = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]



// MARK: - Einheitliche Größe (Zoom) für alle Seiten außer „Heute“

private struct ZoomedModifier: ViewModifier {
    @EnvironmentObject var ap: Appearance

    func body(content: Content) -> some View {
        let s = CGFloat(ap.uiScale)
        if abs(s - 1) < 0.01 {
            content
        } else {
            GeometryReader { geo in
                content
                    .frame(width: geo.size.width / s, height: geo.size.height / s)
                    .scaleEffect(s, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .clipped()
        }
    }
}

extension View {
    /// Skaliert den Inhalt mit der Größen-Einstellung (Titelleiste/Toolbar bleiben unverändert).
    func zoomed() -> some View { modifier(ZoomedModifier()) }
}
