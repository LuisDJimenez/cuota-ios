import Foundation
import ImageIO

/// Picks the app that belongs to a subscription from App Store results. No match is better than a wrong one.
enum IconMatch {
    /// Plan words that say nothing about which app it is, as in "Spotify Premium".
    private static let plan: Set<String> = [
        "premium", "pro", "plus", "one", "max", "prime", "super", "gold", "family", "individual", "duo", "student", "basic",
        "essential", "essentials", "standard", "ultimate", "unlimited", "annual", "yearly", "monthly", "subscription", "plan",
        "membership", "gb", "tb", "with", "ads",
    ]

    static func words(_ name: String) -> [String] {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// The name without plan words and sizes. Its first word always stays.
    static func core(_ name: String) -> [String] {
        let all = words(name)
        return all.enumerated().filter { i, w in i == 0 || !(plan.contains(w) || w.first!.isNumber) }.map(\.element)
    }

    /// An app's own name, without the slogan after it: "Uber - Request a ride" is "Uber".
    static func title(_ appName: String) -> [String] {
        var name = appName
        for mark in [":", " - ", " – ", " — ", "|", " by ", "("] {
            if let r = name.range(of: mark) { name = String(name[..<r.lowerBound]) }
        }
        return words(name)
    }

    /// The index of the best app name, or nil when none fits.
    static func best(_ name: String, in apps: [String]) -> Int? {
        let full = words(name), core = core(name)
        guard !core.isEmpty else { return nil }
        var found: (index: Int, score: Int)?
        for (i, app) in apps.enumerated() {
            let t = title(app)
            guard !t.isEmpty else { continue }
            let score: Int
            if t == full { score = 1000 }
            else if t.starts(with: core) { score = 500 - 10 * (t.count - core.count) }
            else if core.starts(with: t) { score = 100 + 10 * t.count }
            else { continue }
            if score > found?.score ?? 0 { found = (i, score) }
        }
        return found?.index
    }

    /// Services whose own website has the right icon, because the App Store has none or only look-alikes.
    private static let sites = [
        "icloud": "www.icloud.com", "torbox": "torbox.app", "flarestore": "flarestore.app", "setapp": "setapp.com",
        "signulous": "www.signulous.com", "premiumize": "www.premiumize.me", "alldebrid": "alldebrid.com",
        "warcraft": "worldofwarcraft.blizzard.com",
    ]

    static func site(_ name: String) -> String? { words(name).lazy.compactMap { sites[$0] }.first }

    /// The site when someone types an address, such as "example.com".
    static func typedSite(_ term: String) -> String? {
        let t = term.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.contains(where: \.isWhitespace), let url = URL(string: t.contains("://") ? t : "https://" + t),
              let host = url.host, host.split(separator: ".").count > 1, host.split(separator: ".").last!.count > 1 else { return nil }
        return host
    }
}

struct FoundApp: Decodable, Identifiable {
    let trackId: Int
    let trackName: String
    let artistName: String
    let artworkUrl512: URL?
    let artworkUrl100: URL?
    var id: Int { trackId }
    var icon: URL? { artworkUrl512 ?? artworkUrl100 }
}

/// Fetches icons from the App Store's public search, or from a service's own website.
enum IconFinder {
    private struct Reply: Decodable { let results: [FoundApp] }

    static func search(_ words: String) async throws -> [FoundApp] {
        var link = URLComponents(string: "https://itunes.apple.com/search")!
        link.queryItems = [
            URLQueryItem(name: "term", value: words),
            URLQueryItem(name: "entity", value: "software"),
            URLQueryItem(name: "limit", value: "15"),
            URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "US"),
        ]
        return try JSONDecoder().decode(Reply.self, from: await get(link.url!).data).results
    }

    /// The icon for a subscription's name, or nil when nothing fits. Throws when there is no connection.
    static func icon(for name: String) async throws -> Data? {
        if let site = IconMatch.site(name), let icon = try await siteIcon(site) { return icon }
        let core = IconMatch.core(name).joined(separator: " ")
        guard !core.isEmpty else { return nil }
        for term in core == IconMatch.words(name).joined(separator: " ") ? [core] : [name, core] {
            let apps = try await search(term)
            if let i = IconMatch.best(name, in: apps.map(\.trackName)), let url = apps[i].icon {
                return try await get(url).data
            }
        }
        return nil
    }

    /// The icon a website offers for the Home Screen, or its largest ordinary one.
    static func siteIcon(_ host: String) async throws -> Data? {
        guard let home = URL(string: "https://\(host)/") else { return nil }
        var links: [URL] = []
        do {
            let page = try await get(home)
            links = iconLinks(String(decoding: page.data, as: UTF8.self), base: page.url)
        } catch let error as URLError where error.code != .badServerResponse && error.code != .cannotFindHost {
            throw error
        } catch {}
        links += ["apple-touch-icon.png", "favicon.ico"].map { home.appendingPathComponent($0) }
        for link in links.prefix(6) {
            if let data = try? await get(link).data, side(data) >= 32 { return data }
        }
        return nil
    }

    static func iconLinks(_ html: String, base: URL) -> [URL] {
        func value(_ key: String, _ tag: String) -> String? {
            guard let r = tag.range(of: "\\b\(key)\\s*=\\s*(\"[^\"]*\"|'[^']*'|[^\\s>]+)", options: [.regularExpression, .caseInsensitive]) else { return nil }
            return tag[r].drop { $0 != "=" }.dropFirst().trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        }
        var found: [(url: URL, rank: Int)] = []
        var rest = html[...]
        while let r = rest.range(of: "<link\\b[^>]*>", options: [.regularExpression, .caseInsensitive]) {
            let tag = String(rest[r])
            rest = rest[r.upperBound...]
            guard let rel = value("rel", tag)?.lowercased(), rel.contains("icon"), !rel.contains("mask"),
                  let href = value("href", tag)?.replacingOccurrences(of: "&amp;", with: "&"), !href.lowercased().contains(".svg"),
                  let url = URL(string: href, relativeTo: base)?.absoluteURL, url.scheme == "https" else { continue }
            let size = value("sizes", tag).flatMap { Int($0.prefix { $0.isNumber }) } ?? 0
            found.append((url, size + (rel.contains("apple") ? 10_000 : 0)))
        }
        return found.sorted { $0.rank > $1.rank }.map(\.url)
    }

    /// The shorter side of a picture in pixels, or 0 when the data is no picture.
    private static func side(_ data: Data) -> Int {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = info[kCGImagePropertyPixelWidth] as? Int, let h = info[kCGImagePropertyPixelHeight] as? Int else { return 0 }
        return min(w, h)
    }

    static func get(_ url: URL) async throws -> (data: Data, url: URL) {
        let (data, reply) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 20))
        guard (reply as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return (data, reply.url ?? url)
    }
}
