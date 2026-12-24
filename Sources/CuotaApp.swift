import SwiftUI

@main
struct CuotaApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase
    @AppStorage(Theme.key) private var theme = Theme.coral

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environment(\.look, Look(theme))
                .tint(Look(theme).text)
        }
        .onChange(of: phase) { _, now in
            if now == .active { Reminders.schedule(store.subs) }
        }
    }
}

/// The colors of the Big calendar look. By day dark ink sits on a bright ground, by night the bright color
/// moves to the filled shapes on a dark ground.
struct Look {
    /// Behind the calendar and the forms, with the text that sits right on it.
    let ground, ink: Color
    /// Filled shapes: due days, icons and main buttons.
    let solid, onSolid: Color
    /// The sheet with lists and rows, and its text.
    let sheet, text, quiet, faint, late: Color
    /// Calendar days that are paid or have nothing on them.
    let paid, free: Color

    init(_ theme: Theme) {
        let (bright, night, nightSheet) = theme.hexes
        let brown = 0x26100A, pale = 0xFFF5F0
        ground = Color(light: bright, dark: night)
        ink = Color(light: brown, dark: pale)
        solid = Color(light: brown, dark: bright)
        onSolid = Color(light: 0xFFFFFF, dark: brown)
        sheet = Color(light: 0xFFFFFF, dark: nightSheet)
        text = ink
        quiet = Color(light: 0x6E5A54, dark: 0xCBBDB7)
        faint = text.opacity(0.08)
        late = Color(light: 0xB3140B, dark: 0xFF9A8A)
        paid = Color(light: 0xFFFFFF, 0.62, dark: bright, 0.3)
        free = Color(light: 0xFFFFFF, 0.2, dark: 0xFFFFFF, 0.07)
    }
}

enum Theme: String, CaseIterable, Identifiable {
    case coral, yellow, blue, green

    static let key = "theme"
    var id: String { rawValue }

    /// The bright color, then the ground and the sheet by night.
    var hexes: (Int, Int, Int) {
        switch self {
        case .coral: return (0xFF7A52, 0x1F110C, 0x301C15)
        case .yellow: return (0xFFC83D, 0x1B1508, 0x2C2411)
        case .blue: return (0x8FC7FF, 0x0D151F, 0x1A2634)
        case .green: return (0xB9E36B, 0x11190B, 0x1F2A17)
        }
    }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look(.coral) }

extension EnvironmentValues {
    var look: Look {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

extension Font {
    static func rubik(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let face: String
        switch weight {
        case .bold: face = "Rubik-Bold"
        case .semibold: face = "Rubik-SemiBold"
        case .medium: face = "Rubik-Medium"
        default: face = "Rubik-Regular"
        }
        return .custom(face, size: size, relativeTo: size >= 20 ? .title2 : .body)
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    init(light: Int, _ lightOpacity: Double = 1, dark: Int, _ darkOpacity: Double = 1) {
        self.init(uiColor: UIColor {
            $0.userInterfaceStyle == .dark
                ? UIColor(Color(hex: dark).opacity(darkOpacity))
                : UIColor(Color(hex: light).opacity(lightOpacity))
        })
    }
}

/// The square of a subscription: its own picture, or a symbol.
struct Tile: View {
    @Environment(\.look) private var look
    let sub: Sub
    var size: CGFloat = 46

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: size * 0.32, style: .continuous) }

    var body: some View {
        Group {
            if let data = sub.img, let picture = UIImage(data: data) {
                Image(uiImage: picture).resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(look.text.opacity(0.12)))
            } else {
                Image(systemName: sub.icon)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(look.onSolid)
                    .frame(width: size, height: size)
                    .background(look.solid, in: shape)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A capsule button in the sheet, such as Add.
struct PillStyle: ButtonStyle {
    @Environment(\.look) private var look
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rubik(16, .medium))
            .lineLimit(1)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .foregroundStyle(filled ? look.onSolid : look.text)
            .background(filled ? look.solid : look.faint, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The heading or note around a form's rows. It sits right on the ground.
struct OnGround: View {
    @Environment(\.look) private var look
    let text: String
    var heading = false

    var body: some View {
        Text(text)
            .font(heading ? .rubik(16, .semibold) : .rubik(14))
            .foregroundStyle(look.ink)
            .textCase(nil)
    }
}

private struct SheetRows: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.listRowBackground(look.sheet).listRowSeparatorTint(look.text.opacity(0.12))
    }
}

private struct GroundForm: ViewModifier {
    @Environment(\.look) private var look
    let title: String

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(look.ground)
            .font(.rubik(17))
            .foregroundStyle(look.text)
            .tint(look.text)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(look.ground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(.rubik(18, .semibold)).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                }
            }
    }
}

extension View {
    /// Rows of a form or list in this look. Use on each section.
    func sheetRows() -> some View { modifier(SheetRows()) }

    /// The ground, type and title bar of a form or list.
    func onGround(title: String) -> some View { modifier(GroundForm(title: title)) }
}
