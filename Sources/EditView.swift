import PhotosUI
import SwiftUI

struct EditView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var s: Sub
    @State private var price: String
    @State private var date: Date
    @State private var photo: PhotosPickerItem?
    @State private var error: String?
    @State private var confirmDelete = false
    @State private var pickedIcon = false
    @State private var finding = false

    init(sub: Sub) {
        _s = State(initialValue: sub)
        _price = State(initialValue: sub.price.map { String(format: "%.2f", $0) } ?? "")
        _date = State(initialValue: sub.start.date)
    }

    private var isNew: Bool { !store.subs.contains { $0.id == s.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $s.name)
                        .onChange(of: s.name) { _, name in
                            if isNew && !pickedIcon { s.icon = Sub.guessIcon(name) }
                        }
                    TextField("Price, if you know it", text: $price).keyboardType(.decimalPad)
                    Picker("Currency", selection: $s.cur) {
                        Text("US dollar").tag("USD")
                        Text("Euro").tag("EUR")
                        Text("British pound").tag("GBP")
                    }
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
                Section {
                    Stepper("Every \(s.n)", value: $s.n, in: 1...60)
                    Picker("Period", selection: $s.unit) {
                        Text(s.n == 1 ? "Week" : "Weeks").tag("week")
                        Text(s.n == 1 ? "Month" : "Months").tag("month")
                        Text(s.n == 1 ? "Year" : "Years").tag("year")
                    }
                    DatePicker(s.trial ? "First charge" : "A charge date", selection: $date, displayedComponents: .date)
                    Toggle("Free trial for now", isOn: $s.trial)
                    Toggle("Pays itself automatically", isOn: $s.auto)
                } footer: {
                    Text(s.trial ? "Cancel before this day to avoid paying." : "Your last charge or the next one. The rest follow from it.")
                }
                Section("Look") {
                    HStack {
                        Spacer()
                        Tile(sub: s, size: 84).shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    Button { finding = true } label: { Label("Find the app’s icon", systemImage: "magnifyingglass") }
                    PhotosPicker(selection: $photo, matching: .images) { Label("Choose from Photos", systemImage: "photo") }
                    if s.img != nil {
                        Button("Remove picture") { s.img = nil; photo = nil }
                    } else {
                        colors
                        symbols
                    }
                }
                if !isNew {
                    Section {
                        Button(s.isActive ? "Mark as cancelled" : "Resume") {
                            guard var saved = store.subs.first(where: { $0.id == s.id }) else { return }
                            saved.ended = saved.isActive ? Day.today.iso : ""
                            store.put(saved)
                            dismiss()
                        }
                        Button("Delete", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Marking it cancelled only changes this app. Cancel with the company too.")
                    }
                }
            }
            .navigationTitle(isNew ? "Add subscription" : "Edit subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .confirmationDialog("Delete \(s.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.delete(s.id); dismiss() }
            } message: { Text("Its payment history goes too.") }
            .sheet(isPresented: $finding) {
                IconSearch(term: s.name) { data in
                    if let small = Self.square(data) { s.img = small } else { error = "That icon can’t be read. Try another one." }
                }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let small = Self.square(data) {
                        s.img = small
                    } else {
                        error = "That picture can’t be read. Try another one."
                    }
                }
            }
        }
    }

    private var colors: some View {
        HStack(spacing: 8) {
            ForEach(Theme.colors.indices, id: \.self) { i in
                Button { s.color = i } label: {
                    Circle().fill(Theme.color(i)).frame(height: 30)
                        .overlay { if s.color == i { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Color \(i + 1)")
                .accessibilityAddTraits(s.color == i ? .isSelected : [])
            }
        }
    }

    private var symbols: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
            ForEach(Sub.icons, id: \.self) { name in
                Button { s.icon = name; pickedIcon = true } label: {
                    Image(systemName: name)
                        .frame(width: 44, height: 44)
                        .foregroundStyle(s.icon == name ? .white : .primary)
                        .background(s.icon == name ? Theme.color(s.color) : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(s.icon == name ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    private func save() {
        s.name = s.name.trimmingCharacters(in: .whitespaces)
        guard !s.name.isEmpty else { error = "Give it a name."; return }
        let text = price.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if text.isEmpty {
            s.price = nil
        } else if let v = Double(text), v.isFinite, v >= 0, v < 1_000_000 {
            s.price = v
        } else {
            error = "Enter the price as a number, such as 11.99, or leave it empty."
            return
        }
        s.date = Day(date: date).iso
        store.put(s)
        dismiss()
    }

    /// The middle square of a picture, made small so that it saves quickly.
    private static func square(_ data: Data) -> Data? {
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
