import SwiftUI

struct SubstitutionsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("subs.onlyMine") private var onlyMine = false
    @State private var selected: String?
    @State private var query = ""

    private static let all = "*"

    private var dates: [String] {
        var seen = Set<String>()
        let list = (model.snapshot.substitutions.map(\.date) + (model.snapshot.substitutionDates ?? [])).filter { seen.insert($0).inserted }
        return list.sorted { (Fmt.key.date(from: $0) ?? .distantPast) < (Fmt.key.date(from: $1) ?? .distantPast) }
    }

    /// Standard: heute, sonst der nächste Tag mit Einträgen, sonst der letzte.
    private var current: String {
        if let s = selected, s == Self.all || dates.contains(s) { return s }
        let today = Calendar.current.startOfDay(for: Date())
        if let d = dates.first(where: { (Fmt.key.date(from: $0) ?? .distantPast) >= today }) { return d }
        return dates.last ?? Self.all
    }

    private func label(_ d: String) -> String {
        guard let date = Fmt.key.date(from: d) else { return d }
        let cal = Calendar.current
        let diff = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        if diff == 0 { return "Heute" }
        if diff == 1 { return "Morgen" }
        if diff == -1 { return "Gestern" }
        return Fmt.make("EE d.M.").string(from: date)
    }

    private func matches(_ s: Substitution) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            let hay = [s.klasse, s.fach, s.fachAlt, s.lehrer, s.vertreter, s.raum, s.art, s.hinweis]
                .joined(separator: " ").lowercased()
            if !hay.contains(q) { return false }
        }
        if onlyMine, !PlanLogic.isMine(s, model.snapshot.timetable) { return false }
        return true
    }

    private var shown: [Substitution] {
        let cur = current
        return model.snapshot.substitutions.filter { (cur == Self.all || $0.date == cur) && matches($0) }
    }

    private var infos: [(date: String, info: DayInfo)] {
        let cur = current
        let ds = cur == Self.all ? dates : [cur]
        return ds.flatMap { d in (model.snapshot.dayInfos?[d] ?? []).map { (date: d, info: $0) } }
    }

    private var problem: String? {
        model.message?.components(separatedBy: "\n").first { $0.hasPrefix("Vertretungen:") }
    }

    private func chip(_ id: String, _ title: String, count: Int) -> some View {
        let on = current == id
        return Button { selected = id } label: {
            HStack(spacing: 6) {
                Text(title).fontWeight(on ? .semibold : .regular)
                Text("\(count)").font(.caption.bold())
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill((on ? Color.white : Color.accentColor).opacity(0.25)))
            }
            .foregroundColor(on ? .white : .primary)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .glassPillIf(on, tint: .accentColor)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack { content }
    }

    private var content: some View {
        VStack(spacing: 0) {
            StatusBanner(date: model.snapshot.substitutionsAt)
            ScrollView(.horizontal, showsIndicators: false) {
                GlassContainer(spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(dates, id: \.self) { d in
                            chip(d, label(d), count: model.snapshot.substitutions.filter { $0.date == d && matches($0) }.count)
                        }
                        if dates.count > 1 {
                            chip(Self.all, "Alle", count: model.snapshot.substitutions.filter(matches).count)
                        }
                        Divider().frame(height: 22)
                        Toggle("Nur meine Stunden", isOn: $onlyMine).fixedSize()
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let p = problem {
                        Label(p, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundColor(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                            .glassCard(tint: .orange, cornerRadius: 12)
                    }
                    if query.isEmpty {
                        ForEach(infos.filter { !$0.info.values.isEmpty }, id: \.info.id) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                let general = item.info.header.lowercased() == "allgemein"
                                let title = general ? label(item.date) : (current == Self.all ? "\(label(item.date)): \(item.info.header)" : item.info.header)
                                if !general || current == Self.all {
                                    Label(title, systemImage: "info.circle.fill")
                                        .font(.subheadline.bold()).foregroundColor(.accentColor)
                                }
                                ForEach(item.info.values, id: \.self) { Text($0).font(.callout) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .glassCard(tint: .accentColor, cornerRadius: 14)
                        }
                    }
                    if shown.isEmpty {
                        Text(model.loading ? "Lade …"
                             : (dates.isEmpty ? "Keine Vertretungen vom Schulportal erhalten"
                                : (onlyMine || !query.isEmpty ? "Keine passenden Vertretungen" : "Keine Vertretungen")))
                            .foregroundColor(.secondary).padding(.top, 30)
                            .frame(maxWidth: .infinity)
                    }
                    if model.snapshot.substitutions.isEmpty, !model.subsDebug.isEmpty {
                        Text("Diagnose:\n" + model.subsDebug)
                            .font(.caption.monospaced()).foregroundColor(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(shown) { s in
                        if current == Self.all {
                            SubstitutionCard(s: s, dateLabel: label(s.date))
                        } else {
                            SubstitutionCard(s: s)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .zoomed()
        .background(GlassBackdrop())
        .navigationTitle("Vertretungen")
        .searchable(text: $query, prompt: "Klasse, Fach, Lehrer …")
        .refreshable { await model.refresh() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
            }
        }
    }
}

