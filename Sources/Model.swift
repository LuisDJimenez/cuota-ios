import Foundation

/// A calendar day with no time or time zone, stored as days since 1 January 1970.
struct Day: Comparable, Hashable {
    let n: Int

    init(n: Int) { self.n = n }

    init(_ y: Int, _ m: Int, _ d: Int) {
        let yy = m <= 2 ? y - 1 : y
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        n = era * 146097 + doe - 719468
    }

    init?(iso: String) {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        self.init(p[0], p[1], p[2])
    }

    init(date: Date) {
        let c = Day.local.dateComponents([.year, .month, .day], from: date)
        self.init(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    static let local = Calendar(identifier: .gregorian)
    static var today: Day { Day(date: Date()) }

    var parts: (y: Int, m: Int, d: Int) {
        let z = n + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }

    var iso: String {
        let p = parts
        return String(format: "%04d-%02d-%02d", p.y, p.m, p.d)
    }

    /// Noon on this day in the phone's time zone, for date pickers and labels.
    var date: Date {
        let p = parts
        return Day.local.date(from: DateComponents(year: p.y, month: p.m, day: p.d, hour: 12)) ?? Date()
    }

    /// 0 is Monday, 6 is Sunday.
    var weekday: Int { ((n + 3) % 7 + 7) % 7 }

    static func daysIn(_ y: Int, _ m: Int) -> Int {
        let next = m == 12 ? Day(y + 1, 1, 1) : Day(y, m + 1, 1)
        return next.n - Day(y, m, 1).n
    }

    /// The same day of the month `months` later, or that month's last day.
    func adding(months: Int) -> Day {
        let p = parts
        let total = p.y * 12 + p.m - 1 + months
        let y = total / 12, m = total % 12 + 1
        return Day(y, m, min(p.d, Day.daysIn(y, m)))
    }

    static func < (a: Day, b: Day) -> Bool { a.n < b.n }
    static func + (a: Day, b: Int) -> Day { Day(n: a.n + b) }
    static func - (a: Day, b: Day) -> Int { a.n - b.n }
}

struct Sub: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String = ""
    var price: Double?
    var cur: String = "USD"
    var n: Int = 1
    var unit: String = "month"
    var date: String = Day.today.iso
    var trial: Bool = false
    var auto: Bool = true
    var color: Int = 0
    var icon: String = "creditcard.fill"
    var ended: String = ""
    var since: String = Day.today.iso
    var st: [String: String] = [:]
    var img: Data?

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, name, price, cur, n, unit, date, trial, auto, color, icon, ended, since, st, img
    }

    /// Missing or odd values fall back to defaults, so an older backup still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        date = try c.decode(String.self, forKey: .date)
        guard Day(iso: date) != nil else {
            throw DecodingError.dataCorruptedError(forKey: .date, in: c, debugDescription: "Not a date")
        }
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        price = try? c.decode(Double.self, forKey: .price)
        cur = (try? c.decode(String.self, forKey: .cur)) ?? "USD"
        n = min(60, max(1, (try? c.decode(Int.self, forKey: .n)) ?? 1))
        let u = (try? c.decode(String.self, forKey: .unit)) ?? "month"
        unit = ["week", "month", "year"].contains(u) ? u : "month"
        trial = (try? c.decode(Bool.self, forKey: .trial)) ?? false
        auto = (try? c.decode(Bool.self, forKey: .auto)) ?? true
        color = min(7, max(0, (try? c.decode(Int.self, forKey: .color)) ?? 0))
        icon = (try? c.decode(String.self, forKey: .icon)) ?? Sub.guessIcon(name)
        ended = (try? c.decode(String.self, forKey: .ended)) ?? ""
        since = (try? c.decode(String.self, forKey: .since)) ?? ""
        st = (try? c.decode([String: String].self, forKey: .st)) ?? [:]
        img = try? c.decode(Data.self, forKey: .img)
    }

    var start: Day { Day(iso: date) ?? Day.today }
    var isActive: Bool { ended.isEmpty }

    func charge(_ k: Int) -> Day {
        switch unit {
        case "week": return start + k * n * 7
        case "year": return start.adding(months: k * n * 12)
        default: return start.adding(months: k * n)
        }
    }

    /// Every charge from `from` to `to`, both included.
    func charges(from: Day, to: Day) -> [Day] {
        var last = to
        if let e = Day(iso: ended) { last = min(last, e + -1) }
        let longest = (unit == "week" ? 7 : unit == "year" ? 366 : 31) * n
        var k = max(0, (from - start) / longest - 1)
        var out: [Day] = []
        while true {
            let d = charge(k)
            if d > last { return out }
            if d >= from { out.append(d) }
            k += 1
        }
    }

    func next(after today: Day) -> Day? {
        charges(from: max(today, start), to: max(today, start) + 366 * n + 31).first
    }

    /// Paid if marked so, or once its day has passed when it pays itself or is older than the entry.
    func isPaid(_ d: Day, today: Day) -> Bool {
        if let mark = st[d.iso] { return mark == "paid" }
        return d < today && (auto || (!since.isEmpty && d.iso < since))
    }

    var yearly: Double {
        let perYear = unit == "week" ? 365.25 / 7 : unit == "year" ? 1.0 : 12.0
        return (price ?? 0) * perYear / Double(n)
    }

    var every: String {
        if n == 1 { return ["week": "weekly", "year": "yearly"][unit] ?? "monthly" }
        return "every \(n) \(unit)s"
    }

    static let icons = [
        "creditcard.fill", "icloud.fill", "headphones", "play.rectangle.fill", "gamecontroller.fill", "car.fill",
        "shippingbox.fill", "bubble.left.fill", "shield.fill", "externaldrive.fill",
        "square.and.arrow.down.fill", "bag.fill", "iphone", "wifi", "dumbbell.fill",
        "heart.fill", "leaf.fill", "book.fill", "mic.fill",
    ]

    static func guessIcon(_ name: String) -> String {
        let s = name.lowercased()
        let table: [([String], String)] = [
            (["spotify", "music", "audio", "tidal"], "headphones"),
            (["warcraft", "game", "xbox", "playstation", "nintendo", "steam"], "gamecontroller.fill"),
            (["netflix", "disney", "hulu", "youtube", "movie", "video"], "play.rectangle.fill"),
            (["uber", "lyft"], "car.fill"),
            (["amazon", "prime"], "shippingbox.fill"),
            (["claude", "chatgpt", "gemini", "perplexity"], "bubble.left.fill"),
            (["vpn"], "shield.fill"),
            (["icloud"], "icloud.fill"),
            (["cloud", "drive", "dropbox", "storage", "hosting", "domain", "google one"], "externaldrive.fill"),
            (["torbox", "download"], "square.and.arrow.down.fill"),
            (["store", "shop"], "bag.fill"),
            (["eleven", "voice", "podcast"], "mic.fill"),
            (["phone", "mobile"], "iphone"),
            (["internet", "wifi", "fiber"], "wifi"),
            (["gym", "fitness"], "dumbbell.fill"),
            (["health", "oscar", "insurance"], "heart.fill"),
            (["acorns", "invest"], "leaf.fill"),
            (["kobo", "kindle", "book", "audible", "news"], "book.fill"),
        ]
        return table.first { row in row.0.contains { s.contains($0) } }?.1 ?? "creditcard.fill"
    }
}

/// One charge of one subscription.
struct Charge: Identifiable {
    let sub: Sub
    let day: Day
    let paid: Bool
    var id: String { sub.id + day.iso }
}

/// How a day looks on the calendar. One unpaid charge is enough to make it due or past due.
enum DayMark {
    case free, paid, due, late

    init(_ day: Day, _ charges: [Charge], today: Day) {
        if charges.isEmpty { self = .free }
        else if charges.allSatisfy({ $0.paid }) { self = .paid }
        else { self = day < today ? .late : .due }
    }
}

enum Money {
    static func text(_ v: Double, _ cur: String) -> String {
        v.formatted(.currency(code: cur).presentation(.narrow))
    }

    /// Adds up each currency on its own: nothing is converted.
    static func total(_ items: [(Double, String)], empty: String = "USD") -> String {
        var cents: [String: Int] = [:]
        for (v, c) in items { cents[c, default: 0] += Int((v * 100).rounded()) }
        if cents.isEmpty { return text(0, empty) }
        return cents.sorted { $0.key > $1.key }.map { text(Double($0.value) / 100, $0.key) }.joined(separator: " + ")
    }
}
