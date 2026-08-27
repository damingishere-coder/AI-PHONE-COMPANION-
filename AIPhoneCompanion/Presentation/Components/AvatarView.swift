import SwiftUI

struct AvatarView: View {
    let initial: String
    let backgroundHex: String
    var size: CGFloat = 88

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(hex: backgroundHex))
            Text(initial)
                .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay {
            Circle().stroke(Color.white.opacity(0.32), lineWidth: max(1, size * 0.018))
        }
        .shadow(color: Color.black.opacity(0.1), radius: size * 0.11, y: size * 0.055)
        .accessibilityLabel("头像 \(initial)")
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red, green, blue: UInt64
        if cleaned.count == 6 {
            red = (value >> 16) & 0xFF
            green = (value >> 8) & 0xFF
            blue = value & 0xFF
        } else {
            red = 91
            green = 124
            blue = 250
        }
        self.init(
            .sRGB,
            red: Double(red) / 255,
            green: Double(green) / 255,
            blue: Double(blue) / 255,
            opacity: 1
        )
    }
}
