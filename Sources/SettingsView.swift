import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.look) private var look
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Reminders.onKey) private var remindersOn = false
    @AppStorage(Reminders.daysKey) private var before = 1
    @AppStorage(Reminders.hourKey) private var hour = 9
    @AppStorage(Theme.key) private var theme = Theme.coral
    @AppStorage("weekStartsSunday") private var sunday = false
    @State private var importing = false
    @State private var message: String?
    @State private var backup: URL?

    private var paidThisMonth: String {
        let today = Day.today, first = Day(today.parts.y, today.parts.m, 1)
        let priced = store.charges(from: first, to: first.adding(months: 1) + -1).filter { $0.sub.price != nil }
        let sum = { (list: [Charge]) in Money.total(list.map { ($0.sub.price ?? 0, $0.sub.cur) }, empty: priced.first?.sub.cur ?? "USD") }
        return "\(sum(priced.filter { $0.paid })) of \(sum(priced))"
    }

    private var themes: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
            ForEach(Theme.allCases) { one in
                Button { theme = one } label: {
                    VStack(spacing: 6) {
                        Circle().fill(Color(hex: one.colors.ground))
                            .frame(width: 46, height: 46)
                            .overlay {
                                if one == theme { Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundStyle(Color(hex: one.colors.ink)) }
                            }
                            .padding(4)
                            .overlay { if one == theme { Circle().strokeBorder(look.text, lineWidth: 2.5) } }
                        Text(one.rawValue.capitalized).font(.rubik(14, one == theme ? .medium : .regular)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(one == theme ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    let live = store.subs.filter { $0.isActive }
                    LabeledContent("Paid this month", value: paidThisMonth)
                    LabeledContent("Average a month", value: Money.total(live.map { ($0.yearly / 12, $0.cur) }))
                    LabeledContent("Average a year", value: Money.total(live.map { ($0.yearly, $0.cur) }))
                    LabeledContent("Active subscriptions", value: "\(live.count)")
                } header: { OnGround(text: "Totals", heading: true) }
                .sheetRows()
                Section { themes } header: { OnGround(text: "Theme", heading: true) }
                    .sheetRows()
                Section {
                    Toggle("Remind me before a charge", isOn: $remindersOn).tint(look.solid)
                    if remindersOn {
                        Picker("When", selection: $before) {
                            Text("Same day").tag(0)
                            Text("1 day before").tag(1)
                            Text("2 days before").tag(2)
                            Text("3 days before").tag(3)
                            Text("1 week before").tag(7)
                        }
                        Picker("Time", selection: $hour) {
                            ForEach(6..<23, id: \.self) { h in
                                Text(Day.local.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: h))?.formatted(date: .omitted, time: .shortened) ?? "\(h)").tag(h)
                            }
                        }
                    }
                } header: { OnGround(text: "Reminders", heading: true) } footer: {
                    OnGround(text: "Open the app now and then: it plans the next 60 reminders each time.")
                }
                .sheetRows()
                Section {
                    Picker("Week starts on", selection: $sunday) {
                        Text("Monday").tag(false)
                        Text("Sunday").tag(true)
                    }
                } header: { OnGround(text: "Calendar", heading: true) }
                .sheetRows()
                Section {
                    Button("Import backup") { importing = true }
                    if let backup { ShareLink("Export backup", item: backup) }
                } header: { OnGround(text: "Backup", heading: true) } footer: {
                    OnGround(text: "Your list stays on this iPhone. To find icons, only the names are sent, to Apple’s App Store search. Deleting the app deletes the list, so keep a backup.")
                }
                .sheetRows()
            }
            .onGround(title: "Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.font(.rubik(17, .semibold)).tint(look.ink) } }
            .onAppear { backup = store.exportBackup() }
            .onChange(of: remindersOn) { _, on in
                guard on else { Reminders.schedule(store.subs); return }
                Task {
                    if await Reminders.ask() {
                        Reminders.schedule(store.subs)
                    } else {
                        remindersOn = false
                        message = "Notifications are off for Cuota. Turn them on in the iPhone’s Settings app first."
                    }
                }
            }
            .onChange(of: before) { _, _ in Reminders.schedule(store.subs) }
            .onChange(of: hour) { _, _ in Reminders.schedule(store.subs) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let count = try store.importBackup(result.get())
                    backup = store.exportBackup()
                    message = "Imported \(count) subscriptions."
                } catch {
                    message = "That file isn’t a Cuota backup."
                }
            }
            .alert("Cuota", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
        }
    }
}
