import SwiftUI

// MARK: - Brand palette

enum Brand {
    static let blue = Color(hex: 0x008CFF)
    static let cyan = Color(hex: 0x00D4FF)
    static let deepNavy = Color(hex: 0x080C12)
    static let cardDark = Color(hex: 0x111923)
    static let textDim = Color(hex: 0x8B98A8)
    static let lightBlue = Color(hex: 0x007AFF)
    static let lightBg = Color(hex: 0xF4F7FB)
    static let lightText = Color(hex: 0x101828)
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
}

// MARK: - Adaptive theme

struct Theme {
    let scheme: ColorScheme

    var background: Color { scheme == .dark ? Brand.deepNavy : Brand.lightBg }
    var card: Color { scheme == .dark ? Brand.cardDark : .white }
    var cardElevated: Color { scheme == .dark ? Color(hex: 0x16212D) : Color(hex: 0xF7FAFF) }
    var primaryText: Color { scheme == .dark ? .white : Brand.lightText }
    var secondaryText: Color { scheme == .dark ? Brand.textDim : Brand.lightDim }
    var accent: Color { scheme == .dark ? Brand.blue : Brand.lightBlue }
    var separator: Color { (scheme == .dark ? Color.white : Color.black).opacity(0.08) }
    var ringTrack: Color { (scheme == .dark ? Color.white : Color.black).opacity(0.07) }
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
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(t.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(t.separator, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(scheme == .dark ? 0.35 : 0.06), radius: 18, y: 8)
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = 20) -> some View {
        modifier(CardBackground(padding: padding))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Brand.gradient)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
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
