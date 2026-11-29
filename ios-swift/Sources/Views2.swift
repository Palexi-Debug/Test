import SwiftUI

struct EventsView: View {
    @EnvironmentObject var model: AppModel

    private var grouped: [(Date, [CalEvent])] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let upcoming = (model.snapshot.events ?? []).filter { $0.end >= start }
        let dict = Dictionary(grouping: upcoming) { cal.startOfDay(for: max($0.start, start)) }
        return dict.keys.sorted().map { ($0, dict[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StatusBanner(date: model.snapshot.eventsAt)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if grouped.isEmpty {
                            Text(model.loading ? "Lade …" : "Keine anstehenden Termine")
                                .foregroundColor(.secondary).padding(.top, 30)
                                .frame(maxWidth: .infinity)
                        }
                        ForEach(grouped, id: \.0) { day, items in
                            Text(Fmt.day.string(from: day)).font(.headline)
                                .padding(.horizontal, 4).padding(.top, 6)
                            ForEach(items) { e in EventCard(event: e) }
                        }
                    }
                    .padding(.horizontal).padding(.bottom, 16)
                }
                .refreshable { await model.refresh() }
            }
            .background(GlassBackdrop())
            .navigationTitle("Termine")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
    }
}

// MARK: - Nachrichten

struct MessagesView: View {
    @EnvironmentObject var model: AppModel

    private var items: [MessageHeader] { (model.snapshot.messages ?? []).filter { !$0.hidden } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StatusBanner(date: model.snapshot.messagesAt)
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if items.isEmpty {
                            Text(model.loading ? "Lade …" : "Keine Nachrichten")
                                .foregroundColor(.secondary).padding(.top, 30)
                        }
                        ForEach(items) { m in
                            NavigationLink {
                                ConversationView(header: m)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Circle().fill(m.unread ? Color.accentColor : Color.clear)
                                        .frame(width: 10, height: 10).padding(.top, 6)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.title).font(m.unread ? .headline : .body)
                                            .foregroundColor(.primary).multilineTextAlignment(.leading)
                                        Text(m.sender).font(.subheadline).foregroundColor(.secondary)
                                        Text(m.date).font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .glassCard(tint: m.unread ? .accentColor : nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal).padding(.bottom, 16)
                }
                .refreshable { await model.refresh() }
            }
            .background(GlassBackdrop())
            .navigationTitle("Nachrichten")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
    }
}

struct ConversationView: View {
    @EnvironmentObject var model: AppModel
    let header: MessageHeader
    @State private var conv: Conversation?
    @State private var error: String?

    private func bubble(_ m: ChatMessage) -> some View {
        VStack(alignment: m.own ? .trailing : .leading, spacing: 4) {
            HStack {
                Text(m.own ? "Du" : m.author).font(.caption.bold())
                Text(m.date).font(.caption).foregroundColor(.secondary)
            }
            Text(m.text).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: m.own ? .trailing : .leading)
        .padding(12)
        .glassCard(tint: m.own ? .accentColor : nil)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if let c = conv {
                    bubble(c.parent)
                    ForEach(c.replies) { r in bubble(r) }
                    if c.noReply {
                        Text("Auf diese Nachricht kann nicht geantwortet werden.")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    Text("Antworten ist in der iOS-App noch nicht möglich.")
                        .font(.footnote).foregroundColor(.secondary)
                } else if let e = error {
                    Text(e).foregroundColor(.red).padding(.top, 30)
                    Button("Erneut versuchen") { Task { await load() } }
                } else {
                    ProgressView("Lade Nachricht …").padding(.top, 30)
                }
            }
            .padding(.horizontal).padding(.bottom, 16)
        }
        .background(GlassBackdrop())
        .navigationTitle(header.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        error = nil
        do { conv = try await model.loadConversation(header.id) }
        catch { self.error = error.localizedDescription }
    }
}
