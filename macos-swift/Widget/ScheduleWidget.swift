import SwiftUI
import WidgetKit

// MARK: - Zeitleiste

struct ScheduleEntry: TimelineEntry {
    let date: Date
    let feed: Feed?
    let available: Bool
}

struct ScheduleProvider: TimelineProvider {
    static let sample = Feed(updated: Date(), days: [
        SharedStore.dayKey(Date()): [
            FeedLesson(s: 480, e: 525, n: "Mathematik", r: "A 101", x: false),
            FeedLesson(s: 530, e: 575, n: "Deutsch", r: "B 204", x: false),
            FeedLesson(s: 595, e: 640, n: "Englisch", r: "C 012", x: false),
        ]])

    func placeholder(in context: Context) -> ScheduleEntry {
        ScheduleEntry(date: Date(), feed: Self.sample, available: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (ScheduleEntry) -> Void) {
        let f = SharedStore.read()
        completion(ScheduleEntry(date: Date(), feed: f ?? (context.isPreview ? Self.sample : nil),
                                 available: SharedStore.available))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleEntry>) -> Void) {
        let feed = SharedStore.read()
        let avail = SharedStore.available
        let cal = Calendar.current
        let now = Date()
        let start = cal.startOfDay(for: now)
        var dates: Set<Date> = [now]
        if let today = feed?.days[SharedStore.dayKey(now)] {
            for l in today {
                for m in [l.s, l.e] {
                    if let d = cal.date(byAdding: .minute, value: m, to: start), d > now { dates.insert(d) }
                }
            }
        }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: start) ?? now.addingTimeInterval(86_400)
        dates.insert(tomorrow)
        let entries = dates.sorted().map { ScheduleEntry(date: $0, feed: feed, available: avail) }
        completion(Timeline(entries: entries, policy: .after(tomorrow.addingTimeInterval(120))))
    }
}

// MARK: - Auswertung

private struct View_State {
    var current: FeedLesson?
    var next: [FeedLesson]            // noch kommende Stunden heute (ohne die aktuelle)
    var tomorrow: FeedLesson?         // erste Stunde des nächsten Schultags
    var nowMin: Int
    var hasData: Bool
    var todayIsEmpty: Bool

    init(_ e: ScheduleEntry) {
        let cal = Calendar.current
        nowMin = cal.component(.hour, from: e.date) * 60 + cal.component(.minute, from: e.date)
        hasData = e.feed != nil
        let today = (e.feed?.days[SharedStore.dayKey(e.date)] ?? []).filter { !$0.x }
        todayIsEmpty = today.isEmpty
        let m = nowMin
        current = today.first { $0.s <= m && m < $0.e }
        next = today.filter { $0.s > m }
        tomorrow = nil
        if current == nil, next.isEmpty {
            for off in 1...7 {
                guard let d = cal.date(byAdding: .day, value: off, to: e.date),
                      let l = e.feed?.days[SharedStore.dayKey(d)]?.first(where: { !$0.x }) else { continue }
                tomorrow = l
                break
            }
        }
    }
}

private func hm(_ m: Int) -> String { String(format: "%d:%02d", m / 60, m % 60) }

extension View {
    @ViewBuilder func widgetBackground() -> some View {
        if #available(macOS 14.0, *) {
            self.containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        } else {
            self.background(Color(nsColor: .windowBackgroundColor))
        }
    }
}

// MARK: - Ansicht

struct ScheduleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScheduleEntry

    var body: some View {
        let st = View_State(entry)
        Group {
            switch family {
            case .systemMedium: medium(st)
            case .systemLarge: large(st)
            default: small(st)
            }
        }
        .widgetBackground()
    }

    private func headline(_ st: View_State) -> String {
        if st.current != nil { return "Jetzt" }
        if !st.next.isEmpty { return "Als Nächstes" }
        if st.tomorrow != nil { return "Schule aus" }
        return "Stundenplan"
    }

    private func lesson(_ st: View_State) -> FeedLesson? { st.current ?? st.next.first ?? st.tomorrow }

    private func detail(_ l: FeedLesson, _ st: View_State) -> String {
        var parts = [hm(l.s) + "–" + hm(l.e)]
        if !l.r.isEmpty { parts.append(l.r) }
        return parts.joined(separator: " · ")
    }

    private func remaining(_ l: FeedLesson, _ st: View_State) -> String? {
        if st.current != nil { return "noch \(l.e - st.nowMin) Min." }
        if !st.next.isEmpty { return "in \(l.s - st.nowMin) Min." }
        return st.tomorrow != nil ? "nächster Schultag" : nil
    }

    private func emptyText(_ st: View_State) -> String {
        if !SharedStore.available { return "Widget braucht die App-Gruppe – App neu starten" }
        if !st.hasData { return "Bitte die App einmal öffnen" }
        return "Kein Unterricht"
    }

    private func small(_ st: View_State) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(headline(st)).font(.caption.bold()).foregroundColor(st.current != nil ? .green : .secondary)
            if let l = lesson(st) {
                Text(l.n).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.7)
                Text(detail(l, st)).font(.caption).foregroundColor(.secondary)
                if let r = remaining(l, st) { Text(r).font(.caption2).foregroundColor(.secondary) }
            } else {
                Text(emptyText(st)).font(.footnote).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium(_ st: View_State) -> some View {
        HStack(alignment: .top, spacing: 14) {
            small(st)
            VStack(alignment: .leading, spacing: 5) {
                Text("Danach").font(.caption.bold()).foregroundColor(.secondary)
                let rest = st.current != nil ? st.next : Array(st.next.dropFirst())
                if rest.isEmpty {
                    Text("Nichts mehr heute").font(.footnote).foregroundColor(.secondary)
                }
                ForEach(Array(rest.prefix(3)), id: \.self) { l in
                    HStack {
                        Text(hm(l.s)).font(.caption.monospacedDigit()).foregroundColor(.secondary)
                        Text(l.n).font(.footnote.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(l.r).font(.caption2).foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func large(_ st: View_State) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            small(st).frame(maxHeight: 90)
            Divider()
            Text(st.current != nil ? "Danach" : "Heute noch").font(.caption.bold()).foregroundColor(.secondary)
            let rest = st.current != nil ? st.next : Array(st.next.dropFirst())
            if rest.isEmpty {
                Text("Nichts mehr heute").font(.footnote).foregroundColor(.secondary)
            }
            ForEach(Array(rest.prefix(7)), id: \.self) { l in
                HStack {
                    Text(hm(l.s)).font(.callout.monospacedDigit()).foregroundColor(.secondary)
                    Text(l.n).font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(l.r).font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

@main
struct ScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ScheduleWidget", provider: ScheduleProvider()) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .configurationDisplayName("Stundenplan")
        .description("Aktuelle und nächste Unterrichtsstunde.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
