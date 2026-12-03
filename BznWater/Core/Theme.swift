import SwiftUI

// MARK: - Brand palette

enum Brand {
    static let blue = Color(hex: 0x008CFF)
    static let cyan = Color(hex: 0x00D4FF)
    static let mint = Color(hex: 0x2FE3A8)
    static let violet = Color(hex: 0x7B6BFF)
    static let deepNavy = Color(hex: 0x070B11)
    static let cardDark = Color(hex: 0x111A25)
    static let textDim = Color(hex: 0x8B98A8)
    static let lightBlue = Color(hex: 0x007AFF)
    static let lightBg = Color(hex: 0xF1F5FA)
    static let lightText = Color(hex: 0x0E1726)
    static let lightDim = Color(hex: 0x667085)

    static let gradient = LinearGradient(
        colors: [blue, cyan],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let waterGradient = LinearGradient(
        colors: [cyan.opacity(0.95), blue],
        startPoint: .top,
        endPoint: .bottom
    )

    static let accentGradient = LinearGradient(
        colors: [blue, violet],
        startPoint: .leading,
        endPoint: .trailing
    )
}

// MARK: - Adaptive theme

struct Theme {
    let scheme: ColorScheme

    var background: Color { scheme == .dark ? Brand.deepNavy : Brand.lightBg }
    var card: Color { scheme == .dark ? Brand.cardDark : .white }
    var cardElevated: Color { scheme == .dark ? Color(hex: 0x17222F) : Color(hex: 0xF7FAFF) }
    var primaryText: Color { scheme == .dark ? .white : Brand.lightText }
    var secondaryText: Color { scheme == .dark ? Brand.textDim : Brand.lightDim }
    var accent: Color { scheme == .dark ? Brand.blue : Brand.lightBlue }
    var separator: Color { (scheme == .dark ? Color.white : Color.black).opacity(0.08) }
    var ringTrack: Color { (scheme == .dark ? Color.white : Color.black).opacity(0.07) }
    var glow: Color { Brand.blue.opacity(scheme == .dark ? 0.22 : 0.12) }

    /// Soft ambient light behind the content. Keeps the premium feel without
    /// loading images or hurting battery.
    var backgroundGradient: some View {
        ZStack {
            background
            RadialGradient(
                colors: [Brand.blue.opacity(scheme == .dark ? 0.20 : 0.10), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 520
            )
            RadialGradient(
                colors: [Brand.cyan.opacity(scheme == .dark ? 0.12 : 0.07), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 440
            )
        }
    }

    var cardGradient: LinearGradient {
        LinearGradient(
            colors: scheme == .dark
                ? [Color.white.opacity(0.05), Color.clear]
                : [Color.white.opacity(0.9), Color.white.opacity(0.2)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var cardStroke: LinearGradient {
        LinearGradient(
            colors: [
                Brand.blue.opacity(scheme == .dark ? 0.30 : 0.24),
                separator,
                Brand.cyan.opacity(scheme == .dark ? 0.18 : 0.16)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

// MARK: - Reusable surfaces

struct CardBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 20

    func body(content: Content) -> some View {
        let t = Theme(scheme: scheme)
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(t.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(t.cardGradient)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(t.cardStroke, lineWidth: 1)
                    )
                    .shadow(
                        color: Color.black.opacity(scheme == .dark ? 0.38 : 0.09),
                        radius: 22,
                        y: 10
                    )
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = 20) -> some View {
        modifier(CardBackground(padding: padding))
    }

    func screenBackground(_ t: Theme) -> some View {
        background(t.backgroundGradient.ignoresSafeArea())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Brand.gradient)
                    .shadow(color: Brand.blue.opacity(0.35), radius: 14, y: 7)
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}
