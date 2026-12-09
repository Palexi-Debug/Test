import SwiftUI
import AppKit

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
        let c = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.systemBlue
        let r = Int((c.redComponent * 255).rounded())
        let g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        return String(format: "%02X%02X%02X", r, g, b)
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

// MARK: - Liquid-Glass-Design

/// Transluzente Karte. Mit dem neuesten SDK (macOS 26) echtes Liquid Glass,
/// sonst Material mit feiner Lichtkante und weichem Schatten.
struct GlassCard: ViewModifier {
    var tint: Color?
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            // Echtes, getöntes Liquid Glass
            content
                .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.45)) } ?? Glass.regular.tint(Color.primary.opacity(0.05)), in: shape)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.06), .white.opacity(0.28)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 0.9)
                    .allowsHitTesting(false)
                )
                .shadow(color: .black.opacity(0.14), radius: 12, x: 0, y: 5)
        } else {
            fallback(content, shape)
        }
        #else
        fallback(content, shape)
        #endif
    }

    private func fallback(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .background(shape.fill((tint ?? .clear).opacity(tint == nil ? 0 : 0.14)))
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.10), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func glassCard(tint: Color? = nil, cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCard(tint: tint, cornerRadius: cornerRadius))
    }
}

/// Echtes Liquid Glass (iOS/macOS 26) für Container, Knöpfe und Chips; davor Material bzw. Standardknöpfe.
struct GlassContainer<Content: View>: View {
    var spacing: CGFloat = 14
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct GlassPill: ViewModifier {
    var tint: Color?
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *) {
            content.glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: shape)
        } else {
            content.background(shape.fill(tint ?? Color.gray.opacity(0.12)))
        }
        #else
        content.background(shape.fill(tint ?? Color.gray.opacity(0.12)))
        #endif
    }
}

struct GlassButtons: ViewModifier {
    var prominent: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *) {
            if prominent { content.buttonStyle(.glassProminent) } else { content.buttonStyle(.glass) }
        } else {
            if prominent { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(.bordered) }
        }
        #else
        if prominent { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(.bordered) }
        #endif
    }
}

extension View {
    func glassPill(tint: Color? = nil, cornerRadius: CGFloat = 12) -> some View {
        modifier(GlassPill(tint: tint, cornerRadius: cornerRadius))
    }

    @ViewBuilder
    func glassPillIf(_ on: Bool, tint: Color? = nil, cornerRadius: CGFloat = 16) -> some View {
        if on { glassPill(tint: tint, cornerRadius: cornerRadius) } else { self }
    }

    func glassButtons(prominent: Bool = false) -> some View {
        modifier(GlassButtons(prominent: prominent))
    }
}

/// Optionaler Farbverlauf im Hintergrund (Einstellung „Farbverlauf im Hintergrund“, Standard aus).
struct GlassBackdrop: View {
    @EnvironmentObject var ap: Appearance
    @AppStorage("ap.backdrop") private var on = false

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if on {
                RadialGradient(colors: [ap.accent.opacity(0.50), .clear], center: UnitPoint(x: 0.05, y: 0.0), startRadius: 0, endRadius: 560)
                RadialGradient(colors: [Color.purple.opacity(0.40), .clear], center: UnitPoint(x: 0.98, y: 0.25), startRadius: 0, endRadius: 600)
                RadialGradient(colors: [Color.teal.opacity(0.38), .clear], center: UnitPoint(x: 0.15, y: 1.0), startRadius: 0, endRadius: 600)
                RadialGradient(colors: [Color.orange.opacity(0.30), .clear], center: UnitPoint(x: 0.95, y: 0.95), startRadius: 0, endRadius: 520)
            }
        }
        .ignoresSafeArea()
    }
}

/// Fenster (Sheets) mit Glas-/Materialhintergrund statt flachem Grau.
struct GlassSheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.3, *) {
            content.presentationBackground(.ultraThinMaterial)
        } else {
            content
        }
    }
}

extension View {
    func glassSheet() -> some View { modifier(GlassSheet()) }
}

/// Seitenleiste mit Glas: Eintrag ausgewählt = getöntes Liquid-Glass-Pillchen.
struct GlassSidebar: View {
    @Binding var selection: AppSection?
    @EnvironmentObject var ap: Appearance

    var body: some View {
        ScrollView {
            GlassContainer(spacing: 10) {
                VStack(spacing: 4) {
                    ForEach(AppSection.allCases) { s in row(s) }
                }
                .padding(10)
            }
        }
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private func row(_ s: AppSection) -> some View {
        let on = selection == s
        let label = HStack(spacing: 10) {
            Image(systemName: s.icon).frame(width: 22)
            Text(s.title)
            Spacer(minLength: 0)
        }
        .font(.body.weight(on ? .semibold : .regular))
        .foregroundColor(on ? .white : .primary)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        Button { selection = s } label: {
            if on {
                label.glassPill(tint: ap.accent.opacity(0.9), cornerRadius: 14)
            } else {
                label
            }
        }
        .buttonStyle(.plain)
    }
}

/// Schwebendes, pulsierendes Badge für die laufende Stunde.
struct NowBadge: View {
    @EnvironmentObject var ap: Appearance
    @State private var pulse = false

    var body: some View {
        Text("JETZT")
            .font(.caption2.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.green))
            .foregroundColor(.white)
            .scaleEffect(pulse ? (ap.anim == .lively ? 1.14 : 1.06) : 1.0)
            .shadow(color: .green.opacity(0.55), radius: pulse ? 9 : 3)
            .onAppear {
                guard ap.anim != .off else { return }
                withAnimation(.easeInOut(duration: ap.anim == .lively ? 0.8 : 1.3).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

struct StatusBanner: View {
    @EnvironmentObject var model: AppModel
    var date: Date?

    var body: some View {
        if model.offline || model.message != nil {
            VStack(alignment: .leading, spacing: 2) {
                if let m = model.message { Text(m) }
                if model.offline, let d = date {
                    Text("Veraltet · Stand \(d.formatted(date: .omitted, time: .shortened))")
                }
            }
            .font(.footnote)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: .orange, cornerRadius: 12)
            .padding(.horizontal)
            .padding(.top, 6)
        }
    }
}

/// Gemeinsamer Rahmen für Seiten: Banner, Titel, Aktualisieren-Knopf.
struct RefreshButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Button { Task { await model.refresh() } } label: {
            if model.loading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
        }
        .help("Aktualisieren (⌘R)")
    }
}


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
