import SwiftUI

struct HomeView: View {
    @Environment(\.look) private var look
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var textSize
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
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 20) {
                    header
                    MonthGrid(first: $first, selected: $selected, today: today, charges: month)
                }
                .frame(maxWidth: 640)
                sheet
            }
            .padding(.top, 8)
        }
        .background(look.ground)
        .overlay(alignment: .top) {
            // Keeps the clock readable while the page scrolls under it.
            Color.clear.frame(height: 0).background(look.ground, ignoresSafeAreaEdges: .top)
        }
        .foregroundStyle(look.text)
        .sensoryFeedback(.selection, trigger: selected)
        .sensoryFeedback(.selection, trigger: first)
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

    private func add(on day: Day? = nil) {
        var s = Sub()
        s.color = store.subs.count % 8
        if let day { s.date = day.iso }
        editing = s
    }

    private func go(to day: Day) {
        selected = nil
        withAnimation { first = day }
    }

    // MARK: Month and total

    private var header: some View {
        let shown = month.filter { isPast ? $0.paid : !$0.paid }
        let unknown = shown.filter { $0.sub.price == nil }
        let amount = Money.total(shown.compactMap { c in c.sub.price.map { ($0, c.sub.cur) } })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                title
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                arrow("chevron.left", "Previous month", by: -1)
                arrow("chevron.right", "Next month", by: 1)
            }
            HStack(spacing: 12) {
                Text(amount + (isNow ? " left to pay" : isPast ? " paid" : " due"))
                    .font(.rubik(17, .medium))
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                if !isNow {
                    Button { go(to: Day(today.parts.y, today.parts.m, 1)) } label: {
                        Text("Today")
                            .font(.rubik(16, .medium))
                            .underline()
                            .padding(.leading, 20)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                    }
                    .padding(.vertical, -12)
                }
            }
            if let one = unknown.first {
                Button { editing = one.sub } label: {
                    Text("Not counted: " + unknown.map { $0.sub.name }.joined(separator: ", "))
                        .font(.rubik(15))
                        .underline()
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(look.ink)
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var title: Text {
        let name = Text(first.date.formatted(.dateTime.month(.wide))).font(.rubik(40, .bold)).tracking(-0.8)
        if first.parts.y == today.parts.y { return name }
        return name + Text(" " + first.date.formatted(.dateTime.year())).font(.rubik(22, .medium))
    }

    private func arrow(_ symbol: String, _ label: String, by months: Int) -> some View {
        Button { go(to: first.adding(months: months)) } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(look.onSolid)
                .frame(width: 46, height: 46)
                .background(look.solid, in: Circle())
        }
        .accessibilityLabel(label)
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
        switch showAll && selected == nil ? sort : "date" {
        case "price": out.sort { ($0.sub.price ?? -1) > ($1.sub.price ?? -1) }
        case "name": out.sort { $0.sub.name.localizedCompare($1.sub.name) == .orderedAscending }
        default: out.sort { ($0.day ?? far) < ($1.day ?? far) }
        }
        return out
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            sheetHeader
            if store.subs.isEmpty {
                Text("Nothing on the calendar yet. Add your first subscription, or import a backup in Settings.")
                    .font(.rubik(17))
                    .foregroundStyle(look.quiet)
                    .padding(.vertical, 12)
            } else {
                if showAll && selected == nil { sorting }
                let items = rows
                if items.isEmpty {
                    Text(selected == nil ? "Nothing due in the next 60 days." : "No charges this day.")
                        .font(.rubik(17))
                        .foregroundStyle(look.quiet)
                        .padding(.vertical, 12)
                }
                ForEach(items) { row($0) }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 24)
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background {
            // Runs on past the end, so the ground never shows below the sheet.
            UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                .fill(look.sheet)
                .padding(.bottom, -1200)
        }
    }

    private var sheetHeader: some View {
        HStack(spacing: 8) {
            if let selected {
                Text(selected.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                round("xmark", "Show all days") { self.selected = nil }
            } else if store.subs.isEmpty {
                Text("Next up")
                Spacer(minLength: 0)
                round("gearshape.fill", "Totals and settings") { showSettings = true }
            } else {
                tab("Next up", on: !showAll) { showAll = false }
                tab("All", on: showAll) { showAll = true }.padding(.leading, 10)
                Spacer(minLength: 0)
                round("gearshape.fill", "Totals and settings") { showSettings = true }
            }
            Button("Add") { add(on: selected) }
                .buttonStyle(PillStyle())
                .accessibilityLabel(selected == nil ? "Add subscription" : "Add subscription on this day")
        }
        .font(.rubik(21, .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.bottom, 6)
    }

    private func tab(_ name: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(name)
                .foregroundStyle(on ? look.text : look.quiet.opacity(0.85))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(look.text)
                .frame(width: 44, height: 44)
                .background(look.faint, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var sorting: some View {
        Picker("Sort by", selection: $sort) {
            Text("By date").tag("date")
            Text("By price").tag("price")
            Text("By name").tag("name")
        }
        .pickerStyle(.segmented)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func row(_ r: Row) -> some View {
        let late = !r.paid && (r.day.map { $0 < today } ?? false)
        // With very large text the price and the button go under the name.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Button { editing = r.sub } label: {
                HStack(spacing: 14) {
                    Tile(sub: r.sub)
                    layout {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.sub.name).font(.rubik(17, .medium))
                            Text(status(r, late: late))
                                .font(.rubik(15, late ? .medium : .regular))
                                .foregroundStyle(late ? look.late : look.quiet)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(r.sub.price.map { Money.text($0, r.sub.cur) } ?? "Unknown")
                            .font(.rubik(18, .semibold))
                            .foregroundStyle(r.sub.price == nil ? look.quiet : look.text)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let day = r.day, late || selected != nil {
                Button(r.paid ? "Undo" : "Paid") {
                    withAnimation { store.togglePaid(Charge(sub: r.sub, day: day, paid: r.paid)) }
                }
                .buttonStyle(PillStyle(filled: late))
                .fixedSize()
                .accessibilityLabel(r.paid ? "Mark \(r.sub.name) unpaid" : "Mark \(r.sub.name) paid")
                .padding(.leading, textSize.isAccessibilitySize ? 60 : 0)
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 66)
        .opacity(r.sub.isActive || selected != nil ? 1 : 0.6)
    }

    private func status(_ r: Row, late: Bool) -> String {
        guard let day = r.day else { return r.sub.isActive ? r.sub.every.capitalized : "Cancelled" }
        let away = day - today
        let sameYear = day.parts.y == today.parts.y || abs(away) < 300
        let short = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        let style = sameYear ? short : short.year()
        let when = day.date.formatted(style)
        let plain = day.date.formatted(.dateTime.month(.abbreviated).day())
        if r.paid { return "Paid \(plain)" }
        if late { return "Past due, \(plain)" }
        let word = away == 0 ? "today" : away == 1 ? "tomorrow" : "in \(away) days"
        if r.sub.trial && day == r.sub.start { return "Trial ends \(when), \(word)" }
        return showAll && selected == nil ? "\(when), \(r.sub.every)" : "\(when), \(word)"
    }
}

// MARK: Calendar

struct MonthGrid: View {
    @Environment(\.look) private var look
    @Binding var first: Day
    @Binding var selected: Day?
    let today: Day
    let charges: [Charge]
    @AppStorage("weekStartsSunday") private var sunday = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
    private let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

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
        LazyVGrid(columns: columns, spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                // 5 January 1970 was a Monday, the 4th a Sunday.
                Text((Day(1970, 1, sunday ? 4 : 5) + i).date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.rubik(14, .medium))
                    .foregroundStyle(look.ink)
                    .frame(height: 22, alignment: .top)
                    .accessibilityHidden(true)
            }
            ForEach(days, id: \.self) { day in
                if day >= first && day < first.adding(months: 1) {
                    cell(day)
                } else {
                    Color.clear.frame(height: 60).accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5 else { return }
            selected = nil
            withAnimation { first = first.adding(months: drag.translation.width < 0 ? 1 : -1) }
        })
    }

    private func cell(_ day: Day) -> some View {
        let due = charges.filter { $0.day == day }
        let mark = DayMark(day, due, today: today)
        return Button { selected = selected == day ? nil : day } label: {
            VStack(spacing: 3) {
                Text("\(day.parts.d)").font(.rubik(17, mark == .free && day != today ? .regular : .bold))
                switch mark {
                case .free: EmptyView()
                case .paid: symbol("checkmark")
                case .late: symbol("exclamationmark.circle.fill")
                case .due: icons(due.filter { !$0.paid })
                }
            }
            .foregroundStyle(mark == .due ? look.onSolid : mark == .late ? look.onLateDay : look.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(fill(mark), in: shape)
            .overlay {
                if day == today {
                    shape.inset(by: mark == .due ? 3 : 0).strokeBorder(mark == .due ? look.onSolid : look.ink, lineWidth: mark == .due ? 2 : 3)
                }
            }
            .overlay {
                if day == selected {
                    RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(look.ink, lineWidth: 2.5).padding(-4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken(day, due, mark))
        .accessibilityAddTraits(day == selected ? .isSelected : [])
    }

    private func fill(_ mark: DayMark) -> Color {
        switch mark {
        case .free: return look.free
        case .paid: return look.paid
        case .due: return look.solid
        case .late: return look.lateDay
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 16, weight: .bold)).frame(height: 21)
    }

    /// Up to two charges by icon. More than that show the first and a count.
    private func icons(_ due: [Charge]) -> some View {
        HStack(spacing: 2) {
            ForEach(due.prefix(due.count > 2 ? 1 : 2)) { charge in
                if let data = charge.sub.img, let picture = UIImage(data: data) {
                    let side: CGFloat = due.count > 1 ? 20 : 27
                    let shape = RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                    Image(uiImage: picture).resizable().scaledToFill()
                        .frame(width: side, height: side)
                        .clipShape(shape)
                        .overlay(shape.strokeBorder(.white.opacity(0.3), lineWidth: 0.75))
                } else {
                    Image(systemName: charge.sub.icon)
                        .font(.system(size: due.count > 1 ? 12 : 16, weight: .semibold))
                        .frame(minWidth: 18)
                }
            }
            if due.count > 2 { Text("+\(due.count - 1)").font(.rubik(12, .semibold)) }
        }
        .frame(minHeight: 21)
    }

    private func spoken(_ day: Day, _ due: [Charge], _ mark: DayMark) -> String {
        let name = (day == today ? "Today, " : "") + day.date.formatted(.dateTime.month(.wide).day())
        if due.isEmpty { return name }
        let state = mark == .paid ? "paid" : mark == .late ? "past due" : "due"
        return name + ": " + due.map { $0.sub.name }.joined(separator: ", ") + ", " + state
    }
}
