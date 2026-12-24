import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var today = Day.today
    @State private var first = Day(Day.today.parts.y, Day.today.parts.m, 1)
    @State private var selected: Day?
    @State private var showAll = false
    @AppStorage("sort") private var sort = "date"
    @State private var editing: Sub?
    @State private var showSettings = false

    private var last: Day { first.adding(months: 1) + -1 }
    private var month: [Charge] { store.charges(from: first, to: last) }
    private var isNow: Bool { today >= first && today <= last }
    private var isPast: Bool { last < today }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    total
                    MonthCard(first: $first, selected: $selected, today: today, charges: month)
                    list
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .sensoryFeedback(.selection, trigger: selected)
            .sensoryFeedback(.selection, trigger: first)
            .navigationTitle("Subscriptions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { add() } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add subscription")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Totals and settings")
                }
            }
            .sheet(item: $editing) { EditView(sub: $0) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .alert("Something went wrong", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(store.problem ?? "") }
            .onChange(of: phase) { _, now in
                guard now == .active, today != Day.today else { return }
                let wasNow = isNow
                today = Day.today
                if wasNow { first = Day(today.parts.y, today.parts.m, 1) }
            }
        }
    }

    private func add(on day: Day? = nil) {
        var s = Sub()
        s.color = store.subs.count % Theme.colors.count
        if let day { s.date = day.iso }
        editing = s
    }

    private var total: some View {
        let shown = month.filter { isPast ? $0.paid : !$0.paid }
        let unknown = shown.filter { $0.sub.price == nil }
        let name = first.date.formatted(.dateTime.month(.wide))
        return VStack(spacing: 6) {
            Text(Money.total(shown.compactMap { c in c.sub.price.map { ($0, c.sub.cur) } }))
                .font(.system(size: 54, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.4)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(isNow ? "Remaining this month" : isPast ? "Paid in \(name)" : "Due in \(name)")
                .foregroundStyle(.secondary)
            if isNow { paidBar }
            if let one = unknown.first {
                Button("Not counted: " + unknown.map { $0.sub.name }.joined(separator: ", ")) { editing = one.sub }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 12)
    }

    /// How much of this month is paid. Hidden with mixed currencies, which don't add up.
    @ViewBuilder private var paidBar: some View {
        let priced = month.filter { $0.sub.price != nil }
        let all = priced.reduce(0) { $0 + ($1.sub.price ?? 0) }
        let done = priced.filter { $0.paid }.reduce(0) { $0 + ($1.sub.price ?? 0) }
        if all > 0, Set(priced.map { $0.sub.cur }).count == 1 {
            VStack(spacing: 8) {
                ProgressView(value: min(done / all, 1)).tint(.green)
                Text("\(Money.text(done, priced[0].sub.cur)) of \(Money.text(all, priced[0].sub.cur)) paid")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 240)
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: List

    private struct Row: Identifiable {
        let sub: Sub
        let day: Day?
        let paid: Bool
        var id: String { sub.id + (day?.iso ?? "") }
    }

    private var rows: [Row] {
        var out: [Row]
        if let selected {
            out = store.charges(from: selected, to: selected).map { Row(sub: $0.sub, day: $0.day, paid: $0.paid) }
        } else if showAll {
            out = store.subs.map { Row(sub: $0, day: $0.next(after: today), paid: false) }
        } else {
            out = store.charges(from: today + -366, to: today + 60).filter { !$0.paid }.map { Row(sub: $0.sub, day: $0.day, paid: false) }
        }
        let far = Day(n: Int.max / 2)
        switch sort {
        case "price": out.sort { ($0.sub.price ?? -1) > ($1.sub.price ?? -1) }
        case "name": out.sort { $0.sub.name.localizedCompare($1.sub.name) == .orderedAscending }
        default: out.sort { ($0.day ?? far) < ($1.day ?? far) }
        }
        return out
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.subs.isEmpty {
                empty
            } else {
                header
                let items = rows
                if items.isEmpty {
                    Text(selected == nil ? "Nothing due in the next 60 days." : "No charges this day.")
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 12)
                    if let selected {
                        Button("Add one on this day") { add(on: selected) }.buttonStyle(.bordered)
                    }
                }
                if !items.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(items) { item in
                            row(item)
                            if item.id != items.last?.id { Divider().padding(.leading, 60) }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nothing on the calendar yet").font(.title2.bold())
            Text("Add your first subscription, or import a backup in Settings.").foregroundStyle(.secondary)
            Button("Add subscription") { add() }.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private var header: some View {
        HStack(spacing: 16) {
            if let selected {
                Text(selected.date.formatted(.dateTime.weekday(.wide).month().day())).font(.title2.bold())
                Spacer()
                Button("Show all") { self.selected = nil }
            } else {
                Button("Upcoming") { showAll = false }.foregroundStyle(showAll ? .secondary : .primary)
                Button("All") { showAll = true }.foregroundStyle(showAll ? .primary : .secondary)
                Spacer()
                Picker("Sort by", selection: $sort) {
                    Text("By date").tag("date")
                    Text("By price").tag("price")
                    Text("By name").tag("name")
                }
                .font(.body)
            }
        }
        .font(.title2.bold())
        .buttonStyle(.plain)
    }

    private func row(_ r: Row) -> some View {
        let late = !r.paid && (r.day.map { $0 < today } ?? false)
        return HStack(spacing: 12) {
            Button { editing = r.sub } label: {
                HStack(spacing: 14) {
                    Tile(sub: r.sub)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.sub.name).font(.headline)
                        Text(status(r, late: late)).font(.subheadline).foregroundStyle(late ? Color.red : Color.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(r.sub.price.map { Money.text($0, r.sub.cur) } ?? "Unknown")
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(r.sub.price == nil ? .secondary : .primary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let day = r.day, late || selected != nil {
                Button(r.paid ? "Undo" : "Paid") {
                    withAnimation { store.togglePaid(Charge(sub: r.sub, day: day, paid: r.paid)) }
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(r.paid ? "Mark \(r.sub.name) unpaid" : "Mark \(r.sub.name) paid")
            }
        }
        .padding(.vertical, 10)
        .opacity(r.sub.isActive || selected != nil ? 1 : 0.6)
    }

    private func status(_ r: Row, late: Bool) -> String {
        guard let day = r.day else { return r.sub.isActive ? r.sub.every.capitalized : "Cancelled" }
        let away = day - today
        let sameYear = day.parts.y == today.parts.y || abs(away) < 300
        let short = Date.FormatStyle.dateTime.month(.abbreviated).day()
        let style = sameYear ? short : short.year()
        let when = day.date.formatted(style)
        if r.paid { return "Paid \(when)" }
        if late { return "Past due since \(when)" }
        let word = away == 0 ? "today" : away == 1 ? "tomorrow" : "in \(away) days"
        if r.sub.trial && day == r.sub.start { return "Trial ends \(when), \(word)" }
        return showAll && selected == nil ? "\(when), \(r.sub.every)" : "\(when), \(word)"
    }
}

// MARK: Calendar

struct MonthCard: View {
    @Binding var first: Day
    @Binding var selected: Day?
    let today: Day
    let charges: [Charge]
    @AppStorage("weekStartsSunday") private var sunday = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    init(first: Binding<Day>, selected: Binding<Day?>, today: Day, charges: [Charge]) {
        _first = first
        _selected = selected
        self.today = today
        self.charges = charges
    }

    private var days: [Day] {
        let lead = (first.weekday + (sunday ? 1 : 0)) % 7
        let length = first.adding(months: 1) - first
        let cells = (lead + length + 6) / 7 * 7
        return (0..<cells).map { first + ($0 - lead) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(first.date.formatted(.dateTime.month(.wide).year())).font(.title3.weight(.semibold))
                Spacer()
                if !(today >= first && today < first.adding(months: 1)) {
                    Button("Today") { go(to: Day(today.parts.y, today.parts.m, 1)) }.padding(.horizontal, 8)
                }
                Button { go(to: first.adding(months: -1)) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .accessibilityLabel("Previous month")
                Button { go(to: first.adding(months: 1)) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .accessibilityLabel("Next month")
            }
            .foregroundStyle(.white)
            .padding(.leading, 20)
            .padding(.trailing, 8)
            .padding(.vertical, 6)
            .background(Color(hex: 0x1C1C1F))

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    // 5 January 1970 was a Monday, the 4th a Sunday.
                    Text((Day(1970, 1, sunday ? 4 : 5) + i).date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                }
                ForEach(days, id: \.self) { cell($0) }
            }
            .padding(8)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5 else { return }
                go(to: first.adding(months: drag.translation.width < 0 ? 1 : -1))
            })
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color(.separator).opacity(0.5)))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 8)
    }

    private func go(to day: Day) {
        selected = nil
        withAnimation { first = day }
    }

    @ViewBuilder private func cell(_ day: Day) -> some View {
        let inside = day >= first && day < first.adding(months: 1)
        let due = inside ? charges.filter { $0.day == day } : []
        let number = "\(day.parts.d)"
        if !inside {
            Text(number).foregroundStyle(.tertiary).frame(height: 56).accessibilityHidden(true)
        } else {
            Button { selected = selected == day ? nil : day } label: {
                Group {
                    if let top = due.first(where: { !$0.paid }) ?? due.first {
                        busy(day, due: due, top: top, number: number)
                    } else if day == today {
                        Text(number).bold().foregroundStyle(Color(hex: 0x1A0702)).frame(width: 38, height: 38).background(Theme.orange, in: Circle())
                    } else {
                        Text(number)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(selected == day ? Color(.tertiarySystemFill) : .clear, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken(day, due))
        }
    }

    private func busy(_ day: Day, due: [Charge], top: Charge, number: String) -> some View {
        let late = day < today && due.contains { !$0.paid }
        let paid = due.allSatisfy { $0.paid }
        return ZStack(alignment: .bottom) {
            ZStack {
                if let other = due.first(where: { $0.sub.id != top.sub.id }) {
                    RoundedRectangle(cornerRadius: 10).fill(Theme.color(other.sub.color)).frame(width: 36, height: 36).offset(x: 4, y: -4)
                }
                Tile(sub: top.sub, size: 36)
            }
            .padding(.bottom, 12)
            HStack(spacing: 2) {
                if late { Text("!") } else if paid { Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(.green) }
                Text(number)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(late ? Color.red : day == today ? Color(hex: 0x1A0702) : Color.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(day == today ? Theme.orange : Color(.systemBackground), in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
        }
    }

    private func spoken(_ day: Day, _ due: [Charge]) -> String {
        let name = day.date.formatted(.dateTime.month(.wide).day())
        if due.isEmpty { return name }
        let state = due.allSatisfy { $0.paid } ? "paid" : day < today ? "past due" : "due"
        return name + ": " + due.map { $0.sub.name }.joined(separator: ", ") + ", " + state
    }
}
