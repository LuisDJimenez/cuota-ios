import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class Store: ObservableObject {
    @Published private(set) var subs: [Sub] = []
    @Published var problem: String?

    private let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("subscriptions.json")
    }()

    init() {
        guard let data = try? Data(contentsOf: file) else { return }
        do {
            subs = try JSONDecoder().decode([Sub].self, from: data)
        } catch {
            // Keep the unreadable file, so that the next save does not replace it.
            let spare = file.deletingLastPathComponent().appendingPathComponent("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: spare)
            problem = "Your saved subscriptions couldn’t be read. A copy was kept, and you can import a backup in Settings."
        }
    }

    private func save() {
        do {
            try JSONEncoder().encode(subs).write(to: file, options: .atomic)
        } catch {
            problem = "That didn’t save: \(error.localizedDescription)"
        }
        Reminders.schedule(subs)
    }

    func put(_ s: Sub) {
        if let i = subs.firstIndex(where: { $0.id == s.id }) { subs[i] = s } else { subs.append(s) }
        save()
        findIcons()
    }

    func delete(_ id: String) {
        subs.removeAll { $0.id == id }
        save()
    }

    func togglePaid(_ c: Charge) {
        guard var s = subs.first(where: { $0.id == c.sub.id }) else { return }
        s.st[c.day.iso] = c.paid ? "unpaid" : "paid"
        put(s)
    }

    func charges(from: Day, to: Day) -> [Charge] {
        let today = Day.today
        return subs.flatMap { s in
            s.charges(from: from, to: to).map { Charge(sub: s, day: $0, paid: s.isPaid($0, today: today)) }
        }
    }

    /// Adds the backup's subscriptions. One with the same id is replaced.
    func importBackup(_ url: URL) throws -> Int {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        let new = try JSONDecoder().decode([Sub].self, from: Data(contentsOf: url))
        for s in new {
            if let i = subs.firstIndex(where: { $0.id == s.id }) { subs[i] = s } else { subs.append(s) }
        }
        save()
        findIcons()
        return new.count
    }

    // MARK: Icons

    private static let lookedKey = "iconsLookedUp"
    private var finding = false

    /// Looks up the real icon of each subscription that has no picture, once for each name.
    func findIcons() {
        guard !finding, nextWithoutIcon != nil else { return }
        finding = true
        Task {
            defer { finding = false }
            while let s = nextWithoutIcon {
                // Without a connection it stops here, and tries again when the app next opens.
                guard let data = try? await IconFinder.icon(for: s.name) else { return }
                leaveIcon(s)
                guard let small = data.flatMap(Picture.square),
                      let i = subs.firstIndex(where: { $0.id == s.id && $0.name == s.name && $0.img == nil }) else { continue }
                subs[i].img = small
                save()
            }
        }
    }

    private var nextWithoutIcon: Sub? {
        let looked = UserDefaults.standard.dictionary(forKey: Self.lookedKey) as? [String: String] ?? [:]
        return subs.first { $0.img == nil && looked[$0.id] != $0.name }
    }

    /// Notes that this subscription needs no lookup, because it is done or its symbol was chosen by hand.
    func leaveIcon(_ s: Sub) {
        var looked = UserDefaults.standard.dictionary(forKey: Self.lookedKey) as? [String: String] ?? [:]
        looked[s.id] = s.name
        UserDefaults.standard.set(looked, forKey: Self.lookedKey)
    }

    func exportBackup() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cuota-backup.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(subs), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}

enum Picture {
    /// The middle square of a picture, made small so that it saves quickly.
    static func square(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let side: CGFloat = 180
        let scale = side / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.88) { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
    }
}

/// Local notifications before each charge. Nothing leaves the phone.
enum Reminders {
    static let onKey = "remindersOn", daysKey = "reminderDays", hourKey = "reminderHour"

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func schedule(_ subs: [Sub]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let d = UserDefaults.standard
        guard d.bool(forKey: onKey) else { return }
        let before = d.object(forKey: daysKey) as? Int ?? 1
        let hour = d.object(forKey: hourKey) as? Int ?? 9
        let today = Day.today
        let due = subs.flatMap { s in
            s.charges(from: today, to: today + 400).filter { !s.isPaid($0, today: today) }.map { (s, $0) }
        }.sorted { $0.1 < $1.1 }
        var planned = 0
        for (s, day) in due where planned < 60 { // iOS keeps at most 64 waiting
            let p = (day + -before).parts
            let when = DateComponents(year: p.y, month: p.m, day: p.d, hour: hour)
            guard let fire = Day.local.date(from: when), fire > Date() else { continue }
            let content = UNMutableNotificationContent()
            let trialEnds = s.trial && day == s.start
            let word = before == 0 ? "today" : before == 1 ? "tomorrow" : "in \(before) days"
            content.title = trialEnds ? "\(s.name) trial ends \(word)" : "\(s.name) renews \(word)"
            content.body = s.price.map { "\(Money.text($0, s.cur)) on \(day.date.formatted(.dateTime.month(.abbreviated).day()))" }
                ?? day.date.formatted(.dateTime.month(.wide).day())
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            center.add(UNNotificationRequest(identifier: s.id + day.iso, content: content, trigger: trigger))
            planned += 1
        }
    }
}
