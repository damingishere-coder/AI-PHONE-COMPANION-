import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum TayaTheme {
    static let canvas = adaptive(light: 0xF7F6F2, dark: 0x111412)
    static let surface = adaptive(light: 0xFFFFFF, dark: 0x1A1F1C)
    static let elevatedSurface = adaptive(light: 0xFCFCF9, dark: 0x222824)
    static let ink = adaptive(light: 0x202421, dark: 0xF3F4F0)
    static let secondaryInk = adaptive(light: 0x6C736F, dark: 0xA9B0AC)
    static let accent = adaptive(light: 0x708F82, dark: 0x9AB8AA)
    static let accentStrong = adaptive(light: 0x526F63, dark: 0xB2CCBF)
    static let accentWash = adaptive(light: 0xDDE9E3, dark: 0x26352F)
    static let divider = adaptive(light: 0xE4E6E1, dark: 0x303632)
    static let destructiveWash = adaptive(light: 0xFBEAE8, dark: 0x3D2726)

    static let cardRadius: CGFloat = 24
    static let controlRadius: CGFloat = 18
    static let pagePadding: CGFloat = 20

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        #if os(iOS)
        Color(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #elseif os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return NSColor(rgb: match == .darkAqua ? dark : light)
        })
        #else
        Color(rgb: light)
        #endif
    }
}

#if os(iOS)
private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
#elseif os(macOS)
private extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(
            calibratedRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
#endif

struct TayaScreenBackground: View {
    var body: some View {
        LinearGradient(
            colors: [TayaTheme.canvas, TayaTheme.accentWash.opacity(0.28), TayaTheme.canvas],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

struct TayaBrandMark: View {
    var size: CGFloat = 72

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(TayaTheme.ink)
            Text("T")
                .font(.system(size: size * 0.55, weight: .semibold, design: .rounded))
                .foregroundStyle(TayaTheme.canvas)
                .offset(x: -size * 0.1)
            HStack(spacing: size * 0.035) {
                Capsule().frame(height: size * 0.16)
                Capsule().frame(height: size * 0.28)
                Capsule().frame(height: size * 0.4)
            }
            .frame(width: size * 0.32)
            .foregroundStyle(TayaTheme.accent)
            .offset(x: size * 0.19)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct TayaPageHeader<Trailing: View>: View {
    let eyebrow: String?
    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: Trailing

    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                if let eyebrow {
                    Text(eyebrow.uppercased())
                        .font(.caption.weight(.semibold))
                        .tracking(1.4)
                        .foregroundStyle(TayaTheme.accentStrong)
                }
                Text(title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(TayaTheme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(TayaTheme.secondaryInk)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension TayaPageHeader where Trailing == EmptyView {
    init(eyebrow: String? = nil, title: String, subtitle: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) { EmptyView() }
    }
}

struct TayaChoiceCard: View {
    let systemName: String
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: systemName)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(isSelected ? TayaTheme.accent : TayaTheme.accentWash, in: Circle())
                    .foregroundStyle(isSelected ? Color.white : TayaTheme.accentStrong)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(TayaTheme.ink)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(TayaTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? TayaTheme.accentStrong : TayaTheme.divider)
            }
            .padding(16)
            .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? TayaTheme.accent : TayaTheme.divider, lineWidth: isSelected ? 2 : 1)
            }
            .shadow(color: Color.black.opacity(isSelected ? 0.08 : 0.035), radius: 14, y: 7)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isSelected ? "已选择" : "未选择")
    }
}

struct TayaCardModifier: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: TayaTheme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TayaTheme.cardRadius, style: .continuous)
                    .stroke(TayaTheme.divider, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.045), radius: 18, y: 8)
    }
}

extension View {
    func tayaCard(padding: CGFloat = 18) -> some View {
        modifier(TayaCardModifier(padding: padding))
    }

    @ViewBuilder
    func tayaNavigationBarHidden() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    @ViewBuilder
    func tayaNavigationBarVisible() -> some View {
        #if os(iOS)
        toolbar(.visible, for: .navigationBar)
        #else
        self
        #endif
    }

    @ViewBuilder
    func tayaInlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func tayaCallPresentation<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }

    @ViewBuilder
    func tayaNameInputBehavior() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.words)
            .submitLabel(.continue)
        #else
        self
        #endif
    }
}

struct TayaPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .padding(.horizontal, 18)
            .background(TayaTheme.accentStrong, in: RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous))
            .foregroundStyle(TayaTheme.canvas)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct TayaSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(minWidth: 54, minHeight: 54)
            .padding(.horizontal, 16)
            .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous)
                    .stroke(TayaTheme.divider, lineWidth: 1)
            }
            .foregroundStyle(TayaTheme.ink)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

struct TayaIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(TayaTheme.surface, in: Circle())
                .overlay { Circle().stroke(TayaTheme.divider, lineWidth: 1) }
                .foregroundStyle(TayaTheme.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
