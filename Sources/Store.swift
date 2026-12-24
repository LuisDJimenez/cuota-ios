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
        return new.count
    }

    func exportBackup() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cuota-backup.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(subs), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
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
