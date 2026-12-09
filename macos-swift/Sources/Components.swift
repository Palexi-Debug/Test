import SwiftUI

// MARK: - Kartenstil

extension View {
    /// `flat`: schlichte Fläche (innerhalb von Kacheln und für den Bildexport),
    /// sonst Glaskarte.
    @ViewBuilder
    func card(flat: Bool, tint: Color? = nil, radius: CGFloat = 16) -> some View {
        if flat {
            self.background(
                RoundedRectangle(cornerRadius: min(radius, 10), style: .continuous)
                    .fill((tint ?? Color.gray).opacity(tint == nil ? 0.10 : 0.18)))
        } else {
            self.glassCard(tint: tint, cornerRadius: radius)
        }
    }
}

// MARK: - Stunde

struct LessonCard: View {
    let l: Lesson
    let st: LessonState
    var now = false
    var flat = false
    var dim = true

    private var tint: Color? {
        switch st {
        case .cancelled: return .red
        case .changed: return .orange
        case .normal: return now ? .green : nil
        }
    }

    var body: some View {
        let cancelled = PlanLogic.isCancelled(st)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.minutes(l.startMin)).font(.caption.monospacedDigit())
                Text(Fmt.minutes(l.endMin)).font(.caption2.monospacedDigit()).foregroundColor(.secondary)
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l.name).font(.headline).strikethrough(cancelled)
                    if !l.badge.isEmpty {
                        Text(l.badge).font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                    }
                }
                switch st {
                case .changed(let s):
                    Text([s.fach, s.vertreter.isEmpty ? "" : "Vertr. \(s.vertreter)", s.raum]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundColor(.orange)
                default:
                    Text([l.room, l.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundColor(.secondary)
                }
                if cancelled { Text("Entfällt").font(.caption.bold()).foregroundColor(.red) }
            }
            Spacer(minLength: 0)
            if now && !flat { NowBadge() }
        }
        .opacity(cancelled && dim ? 0.6 : 1)
        .padding(10)
        .card(flat: flat, tint: tint)
    }
}

// MARK: - Vertretung

func substitutionTint(_ s: Substitution) -> Color {
    if s.isCancel { return .red }
    if s.art.lowercased().contains("raum") { return .blue }
    return .orange
}

struct SubstitutionCard: View {
    let s: Substitution
    var flat = false
    var dateLabel: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                if let dateLabel { Text(dateLabel).font(.caption.bold()).foregroundColor(.secondary) }
                Text("Std. \(s.hoursText)").font(.headline)
                Text(s.fach.isEmpty ? s.fachAlt : s.fach)
                Spacer()
                Text(s.art).font(.caption.bold()).foregroundColor(substitutionTint(s))
            }
            Text([s.klasse, s.vertreter.isEmpty ? "" : "Vertr. \(s.vertreter)",
                  s.raum.isEmpty ? "" : "Raum \(s.raum)"]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline).foregroundColor(.secondary)
            if !s.hinweis.isEmpty { Text(s.hinweis).font(.footnote) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(s.isCancel ? 0.75 : 1)
        .padding(10)
        .card(flat: flat, tint: substitutionTint(s))
    }
}

// MARK: - Termin

struct EventCard: View {
    let event: CalEvent
    var flat = false

    private var whenText: String {
        if event.allDay { return Fmt.day.string(from: event.start) + " · ganztägig" }
        if Calendar.current.isDate(event.start, inSameDayAs: event.end) {
            return Fmt.day.string(from: event.start) + " · " + Fmt.time.string(from: event.start)
                + " – " + Fmt.time.string(from: event.end)
        }
        return Fmt.day.string(from: event.start) + " bis " + Fmt.day.string(from: event.end)
    }

    var body: some View {
        let c = Color(hex: event.colorHex)
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 5)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.headline)
                Text(whenText).font(.subheadline).foregroundColor(.secondary)
                if !event.place.isEmpty {
                    Label(event.place, systemImage: "mappin.and.ellipse")
                        .font(.footnote).foregroundColor(.secondary)
                }
                if !event.category.isEmpty {
                    Text(event.category).font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(c.opacity(0.25)))
                }
                if !event.description.isEmpty {
                    Text(event.description).font(.footnote).lineLimit(flat ? 2 : 4)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .card(flat: flat)
    }
}

// MARK: - Unterricht

struct HomeworkCard: View {
    let h: HomeworkItem
    var flat = false
    /// Mit Aktion: links erscheint ein Abhak-Kreis (nur auf der Unterrichts-Seite).
    var onToggle: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let onToggle {
                Button(action: onToggle) {
                    Image(systemName: h.done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundColor(h.done ? .green : .orange)
                }
                .buttonStyle(.plain)
                .help(h.done ? "Als offen markieren" : "Als erledigt markieren")
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(h.course).font(.headline)
                    Spacer(minLength: 8)
                    if onToggle == nil {
                        Image(systemName: h.done ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(h.done ? .green : .orange)
                    }
                    Text(Fmt.short.string(from: h.date))
                        .font(.caption.weight(.semibold)).foregroundColor(.secondary)
                }
                Text(h.text).font(.body).lineLimit(flat ? 3 : nil)
                    .strikethrough(h.done && onToggle != nil, color: .secondary)
                    .foregroundColor(h.done && onToggle != nil ? .secondary : .primary)
                if !h.topic.isEmpty {
                    Text(h.topic).font(.footnote).foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(onToggle == nil ? 10 : 14)
        .card(flat: flat, tint: h.done ? nil : .orange)
    }
}

struct ExamCard: View {
    let e: GroupExam
    var tint: Color?
    var flat = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(e.courseName).font(.headline)
            Text(Fmt.long.string(from: e.date)).font(.subheadline)
            Text([e.type, e.duration, e.hours.isEmpty ? "" : "Std. \(e.hours)"]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.footnote).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .card(flat: flat, tint: tint)
    }
}

// MARK: - Wochenraster

/// Mo–Fr (bei Bedarf bis So) nebeneinander. Wird für die Stundenplan-Seite, die
/// Wochen-Kachel und den Bildexport benutzt (deshalb ohne Umgebungsobjekte).
struct WeekGrid: View {
    let t: Timetable
    let subs: [Substitution]
    var own = true
    var flat = false
    var colWidth: CGFloat = 220
    var showNow = true
    var dim = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<PlanLogic.dayCount(t, own: own), id: \.self) { d in
                VStack(alignment: .leading, spacing: 8) {
                    Text(dayNames[d]).font(.headline).padding(.horizontal, 4)
                    let ls = PlanLogic.lessons(t, own: own, day: d)
                    if ls.isEmpty {
                        Text("Keine Stunden").font(.footnote).foregroundColor(.secondary).padding(.horizontal, 4)
                    }
                    ForEach(ls) { l in
                        LessonCard(l: l, st: PlanLogic.state(l, dayIndex: d, t, subs),
                                   now: showNow && PlanLogic.isNow(l, dayIndex: d),
                                   flat: flat, dim: dim)
                    }
                }
                .frame(width: colWidth, alignment: .topLeading)
            }
        }
    }
}
