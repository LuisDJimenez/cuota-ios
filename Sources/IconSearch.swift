import SwiftUI

/// Finds an app in the App Store, or a website, and hands back its icon. Only the search words leave the phone.
struct IconSearch: View {
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var term: String
    let pick: (Data) -> Void
    @State private var apps: [FoundApp] = []
    @State private var note: String?
    @State private var busy = false

    init(term: String, pick: @escaping (Data) -> Void) {
        _term = State(initialValue: term)
        self.pick = pick
    }

    var body: some View {
        NavigationStack {
            List {
                if let note { Text(note).foregroundStyle(look.quiet).sheetRows() }
                ForEach(apps) { app in
                    Button { choose(app) } label: {
                        HStack(spacing: 14) {
                            AsyncImage(url: app.icon) { $0.resizable().scaledToFill() } placeholder: { look.faint }
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.trackName).font(.rubik(17, .medium)).lineLimit(2)
                                Text(app.artistName).font(.rubik(15)).foregroundStyle(look.quiet).lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                    .sheetRows()
                }
            }
            .overlay { if busy { ProgressView() } }
            .searchable(text: $term, placement: .navigationBarDrawer(displayMode: .always), prompt: "App name or website")
            .onSubmit(of: .search) { Task { await search() } }
            .onGround(title: "Find icon")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.font(.rubik(17)).tint(look.ink) } }
            .task { await search() }
        }
    }

    private func search() async {
        let words = term.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { note = "Type the app’s name."; return }
        busy = true
        defer { busy = false }
        do {
            if let site = IconMatch.typedSite(words) {
                apps = []
                guard let data = try await IconFinder.siteIcon(site) else { note = "\(site) has no icon to use. Try the app’s name, or a picture from Photos."; return }
                pick(data)
                dismiss()
                return
            }
            apps = try await IconFinder.search(words)
            note = apps.isEmpty ? "No app with that name. Try a shorter one, its website such as example.com, or a picture from Photos." : nil
        } catch {
            note = "No answer. Check your connection and search again."
        }
    }

    private func choose(_ app: FoundApp) {
        guard let url = app.icon else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                pick(try await IconFinder.get(url).data)
                dismiss()
            } catch {
                note = "That icon didn’t load. Try again."
            }
        }
    }
}
