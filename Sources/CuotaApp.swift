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
            if now == .active {
                Reminders.schedule(store.subs)
                store.findIcons()
            }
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
    /// Calendar days that are paid, have nothing on them, or are past due.
    let paid, free, lateDay, onLateDay: Color

    init(_ theme: Theme) {
        let c = theme.colors
        ground = Color(light: c.ground, dark: c.nightGround)
        ink = Color(light: c.ink, dark: c.nightInk)
        solid = Color(light: c.ink, dark: c.ground)
        onSolid = Color(light: 0xFFFFFF, dark: c.ink)
        sheet = Color(light: 0xFFFFFF, dark: c.nightSheet)
        text = ink
        quiet = Color(light: c.quiet, dark: c.nightQuiet)
        faint = text.opacity(0.08)
        late = Color(light: 0xB3160E, dark: 0xFF9A8A)
        paid = Color(light: 0xFFFFFF, 0.62, dark: 0xFFFFFF, 0.22)
        free = Color(light: 0xFFFFFF, 0.2, dark: 0xFFFFFF, 0.07)
        lateDay = Color(light: 0xFFFFFF, dark: 0xFFE3DA)
        onLateDay = Color(hex: 0xB3160E)
    }
}

/// The web version uses the same names and colors.
enum Theme: String, CaseIterable, Identifiable {
    case coral, yellow, blue, green, pink, purple

    static let key = "theme"
    var id: String { rawValue }

    struct Colors { let ground, nightGround, ink, nightInk, nightSheet, quiet, nightQuiet: Int }

    var colors: Colors {
        switch self {
        case .coral: return Colors(ground: 0xFF7A52, nightGround: 0x1D0B06, ink: 0x26100A, nightInk: 0xFFEDE6, nightSheet: 0x2E1610, quiet: 0x6E5A54, nightQuiet: 0xCFB1A7)
        case .yellow: return Colors(ground: 0xFFC83D, nightGround: 0x171002, ink: 0x2A1B00, nightInk: 0xFFF3D6, nightSheet: 0x2A1F08, quiet: 0x6B5B3A, nightQuiet: 0xCDBB92)
        case .blue: return Colors(ground: 0x8FC7FF, nightGround: 0x06121F, ink: 0x06192B, nightInk: 0xE4F1FF, nightSheet: 0x10243A, quiet: 0x4F6273, nightQuiet: 0xA5BCD1)
        case .green: return Colors(ground: 0xB9E36B, nightGround: 0x0C1404, ink: 0x142006, nightInk: 0xEFFADB, nightSheet: 0x1B290C, quiet: 0x56634A, nightQuiet: 0xB3C49B)
        case .pink: return Colors(ground: 0xFF9EC4, nightGround: 0x1C0610, ink: 0x2B0818, nightInk: 0xFFE8F1, nightSheet: 0x301021, quiet: 0x70535F, nightQuiet: 0xD3AFBE)
        case .purple: return Colors(ground: 0xC3A8FF, nightGround: 0x110820, ink: 0x190A33, nightInk: 0xF0E9FF, nightSheet: 0x211337, quiet: 0x5F5573, nightQuiet: 0xBEB0D6)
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
