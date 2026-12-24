import SwiftUI

/// Finds an app in the App Store and hands back its icon. Only the search words go to Apple.
struct IconSearch: View {
    @Environment(\.dismiss) private var dismiss
    @State private var term: String
    let pick: (Data) -> Void
    @State private var apps: [Found] = []
    @State private var note: String?
    @State private var busy = false

    init(term: String, pick: @escaping (Data) -> Void) {
        _term = State(initialValue: term)
        self.pick = pick
    }

    struct Found: Decodable, Identifiable {
        let trackId: Int
        let trackName: String
        let artistName: String
        let artworkUrl512: URL?
        let artworkUrl100: URL?
        var id: Int { trackId }
        var icon: URL? { artworkUrl512 ?? artworkUrl100 }
    }

    private struct Reply: Decodable { let results: [Found] }

    var body: some View {
        NavigationStack {
            List {
                if let note { Text(note).foregroundStyle(Theme.quiet).sheetRows() }
                ForEach(apps) { app in
                    Button { choose(app) } label: {
                        HStack(spacing: 14) {
                            AsyncImage(url: app.icon) { $0.resizable().scaledToFill() } placeholder: { Theme.faint }
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.trackName).font(Theme.font(17, .medium)).lineLimit(2)
                                Text(app.artistName).font(Theme.font(15)).foregroundStyle(Theme.quiet).lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                    .sheetRows()
                }
            }
            .onGround()
            .overlay { if busy { ProgressView() } }
            .searchable(text: $term, placement: .navigationBarDrawer(displayMode: .always), prompt: "App name")
            .onSubmit(of: .search) { Task { await search() } }
            .navigationTitle("Find icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.font(Theme.font(17)).tint(Theme.ink) } }
            .task { await search() }
        }
    }

    private func search() async {
        let words = term.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { note = "Type the app’s name."; return }
        var link = URLComponents(string: "https://itunes.apple.com/search")!
        link.queryItems = [
            URLQueryItem(name: "term", value: words),
            URLQueryItem(name: "entity", value: "software"),
            URLQueryItem(name: "limit", value: "15"),
            URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "US"),
        ]
        guard let url = link.url else { return }
        busy = true
        defer { busy = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            apps = try JSONDecoder().decode(Reply.self, from: data).results
            note = apps.isEmpty ? "No app with that name. Try a shorter one, or use a picture from Photos." : nil
        } catch {
            note = "The App Store didn’t answer. Check your connection and search again."
        }
    }

    private func choose(_ app: Found) {
        guard let url = app.icon else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                pick(data)
                dismiss()
            } catch {
                note = "That icon didn’t load. Try again."
            }
        }
    }
}
