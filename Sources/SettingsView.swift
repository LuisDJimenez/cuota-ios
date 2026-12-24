import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Reminders.onKey) private var remindersOn = false
    @AppStorage(Reminders.daysKey) private var before = 1
    @AppStorage(Reminders.hourKey) private var hour = 9
    @AppStorage("weekStartsSunday") private var sunday = false
    @State private var importing = false
    @State private var message: String?
    @State private var backup: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section("Totals") {
                    let live = store.subs.filter { $0.isActive }
                    LabeledContent("Average a month", value: Money.total(live.map { ($0.yearly / 12, $0.cur) }))
                    LabeledContent("Average a year", value: Money.total(live.map { ($0.yearly, $0.cur) }))
                    LabeledContent("Active subscriptions", value: "\(live.count)")
                }
                Section {
                    Toggle("Remind me before a charge", isOn: $remindersOn)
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
                } header: { Text("Reminders") } footer: {
                    Text("Open the app now and then: it plans the next 60 reminders each time.")
                }
                Section("Calendar") {
                    Picker("Week starts on", selection: $sunday) {
                        Text("Monday").tag(false)
                        Text("Sunday").tag(true)
                    }
                }
                Section {
                    Button("Import backup") { importing = true }
                    if let backup { ShareLink("Export backup", item: backup) }
                } header: { Text("Backup") } footer: {
                    Text("Everything stays on this iPhone. Deleting the app deletes it, so keep a backup.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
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
