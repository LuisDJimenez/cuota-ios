import SwiftUI

@main
struct CuotaApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    init() { Theme.styleBars() }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .tint(Theme.text)
        }
        .onChange(of: phase) { _, now in
            if now == .active { Reminders.schedule(store.subs) }
        }
    }
}

/// The Big calendar look: dark ink on an orange ground, and a white sheet for lists and forms.
enum Theme {
    static let ground = Color("Ground")
    /// Text and filled shapes on the ground. The same by day and night.
    static let ink = Color(hex: 0x26100A)
    static let sheet = Color(light: 0xFFFFFF, dark: 0x1F120D)
    static let text = Color(light: 0x26100A, dark: 0xFFF3EE)
    static let quiet = Color(light: 0x6E5A54, dark: 0xC9B3AB)
    static let late = Color(light: 0xB3140B, dark: 0xFF8F7D)
    static let faint = Color(light: 0xF4EAE6, dark: 0x35231C)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(face(weight), size: size, relativeTo: size >= 20 ? .title2 : .body)
    }

    private static func face(_ weight: Font.Weight) -> String {
        switch weight {
        case .bold: return "Rubik-Bold"
        case .semibold: return "Rubik-SemiBold"
        case .medium: return "Rubik-Medium"
        default: return "Rubik-Regular"
        }
    }

    static func styleBars() {
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(ground)
        bar.shadowColor = .clear
        var title: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(ink)]
        title[.font] = UIFont(name: face(.semibold), size: 18)
        bar.titleTextAttributes = title
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    init(light: Int, dark: Int) {
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
    }
}

/// The square of a subscription: its own picture, or a symbol.
struct Tile: View {
    let sub: Sub
    var size: CGFloat = 46

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: size * 0.32, style: .continuous) }

    var body: some View {
        Group {
            if let data = sub.img, let picture = UIImage(data: data) {
                Image(uiImage: picture).resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Theme.text.opacity(0.12)))
            } else {
                Image(systemName: sub.icon)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(Theme.sheet)
                    .frame(width: size, height: size)
                    .background(Theme.text, in: shape)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A filled capsule in the sheet, such as Add.
struct PillStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(16, .medium))
            .lineLimit(1)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .foregroundStyle(filled ? Theme.sheet : Theme.text)
            .background(filled ? Theme.text : Theme.faint, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The heading or note around a form's white blocks, in ink because it sits on the ground.
struct OnGround: View {
    let text: String
    var heading = false

    var body: some View {
        Text(text)
            .font(heading ? Theme.font(16, .semibold) : Theme.font(14))
            .foregroundStyle(Theme.ink)
            .textCase(nil)
    }
}

extension View {
    /// Rows of a form or list in this look. Use on each section.
    func sheetRows() -> some View {
        listRowBackground(Theme.sheet)
            .listRowSeparatorTint(Theme.text.opacity(0.12))
    }

    /// The orange ground and the type of a form or list.
    func onGround() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.ground)
            .font(Theme.font(17))
            .foregroundStyle(Theme.text)
            .tint(Theme.text)
    }
}
