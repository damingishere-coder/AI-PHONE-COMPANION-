import SwiftUI

struct CallActionButton: View {
    let systemName: String
    let title: String
    var selected = false
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemName)
                    .font(.system(size: 25, weight: .medium))
                    .frame(width: 64, height: 64)
                    .background(background, in: Circle())
                    .foregroundStyle(foreground)
                    .overlay {
                        if !destructive {
                            Circle().stroke(TayaTheme.divider, lineWidth: selected ? 0 : 1)
                        }
                    }
                Text(title)
                    .font(.caption)
                    .foregroundStyle(TayaTheme.ink)
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(selected ? "已开启" : "已关闭")
    }

    private var background: Color {
        if destructive { return .red }
        return selected ? TayaTheme.accentStrong : TayaTheme.surface
    }

    private var foreground: Color {
        if destructive || selected { return TayaTheme.canvas }
        return TayaTheme.ink
    }
}
