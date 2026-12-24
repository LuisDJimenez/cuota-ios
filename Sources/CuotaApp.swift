import SwiftUI

@main
struct CuotaApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .tint(Theme.orange)
        }
        .onChange(of: phase) { _, now in
            if now == .active { Reminders.schedule(store.subs) }
        }
    }
}

enum Theme {
    static let orange = Color(hex: 0xF4502A)
    static let colors: [Color] = [0xC2271D, 0xA8480A, 0x76620A, 0x1C7A45, 0x0B7383, 0x2456C7, 0x7B3FC4, 0xB3246F].map { Color(hex: $0) }
    static func color(_ i: Int) -> Color { colors[min(max(i, 0), colors.count - 1)] }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// The colored square of a subscription: its own picture, or a symbol.
struct Tile: View {
    let sub: Sub
    var size: CGFloat = 46

    var body: some View {
        Group {
            if let data = sub.img, let picture = UIImage(data: data) {
                Image(uiImage: picture).resizable().scaledToFill()
            } else {
                Image(systemName: sub.icon)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(Theme.color(sub.color))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .accessibilityHidden(true)
    }
}
