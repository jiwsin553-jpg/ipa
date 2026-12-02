import SwiftUI

enum Brand {
    static let blue = Color(hex: 0x008CFF)
    static let cyan = Color(hex: 0x00D4FF)
    static let textDim = Color(hex: 0x8B98A8)
    static let gradient = LinearGradient(colors: [blue, cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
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
