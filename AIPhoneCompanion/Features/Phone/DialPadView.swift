import SwiftUI

struct DialPadView: View {
    let companion: CompanionTA
    let onCall: () -> Void
    @State private var digits = ""

    private let keys: [(String, String)] = [
        ("1", ""), ("2", "ABC"), ("3", "DEF"),
        ("4", "GHI"), ("5", "JKL"), ("6", "MNO"),
        ("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ"),
        ("*", ""), ("0", "+"), ("#", ""),
    ]

    private var suggestsCompanion: Bool {
        PhoneNumberFormatting.matchesPrefix(
            entered: digits,
            phoneNumber: companion.virtualPhoneNumber
        )
    }

    private var isExactMatch: Bool {
        PhoneNumberFormatting.digitsOnly(digits)
            == PhoneNumberFormatting.digitsOnly(companion.virtualPhoneNumber)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TayaScreenBackground()
                GeometryReader { geometry in
                    let compact = geometry.size.height < 700
                    VStack(spacing: 0) {
                        header(compact: compact)
                        .padding(.horizontal, TayaTheme.pagePadding)
                        .padding(.top, compact ? 4 : 18)

                        Spacer(minLength: compact ? 1 : 12)
                        numberDisplay(compact: compact)
                        suggestion(compact: compact)
                        keypad(compact: compact)
                        callControls(compact: compact)
                            .padding(.top, compact ? 4 : 14)
                        Spacer(minLength: compact ? 0 : 8)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func header(compact: Bool) -> some View {
        if compact {
            VStack(alignment: .leading, spacing: 2) {
                Text("TAYA")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.3)
                    .foregroundStyle(TayaTheme.accentStrong)
                Text("拨号")
                    .font(.title2.bold())
                    .foregroundStyle(TayaTheme.ink)
                Text("输入 \(companion.name) 的固定号码")
                    .font(.caption)
                    .foregroundStyle(TayaTheme.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TayaPageHeader(
                eyebrow: "Taya",
                title: "拨号",
                subtitle: "输入 \(companion.name) 的固定号码"
            )
        }
    }

    private func numberDisplay(compact: Bool) -> some View {
        Text(digits.isEmpty ? "输入号码" : PhoneNumberFormatting.display(digits))
            .font(.system(size: compact ? 27 : 32, weight: .medium, design: .rounded))
            .foregroundStyle(digits.isEmpty ? TayaTheme.secondaryInk : TayaTheme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(height: compact ? 32 : 46)
            .padding(.horizontal, TayaTheme.pagePadding)
            .accessibilityLabel(digits.isEmpty ? "尚未输入号码" : "已输入 \(digits)")
    }

    @ViewBuilder
    private func suggestion(compact: Bool) -> some View {
        if suggestsCompanion {
            Button {
                digits = companion.virtualPhoneNumber
            } label: {
                HStack(spacing: 10) {
                    AvatarView(
                        initial: companion.initial,
                        backgroundHex: companion.avatarBackground,
                        size: compact ? 24 : 36
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(companion.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TayaTheme.ink)
                        Text(PhoneNumberFormatting.display(companion.virtualPhoneNumber))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(TayaTheme.secondaryInk)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.left")
                        .foregroundStyle(TayaTheme.accentStrong)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: 320)
                .frame(height: compact ? 38 : 54)
                .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(TayaTheme.divider, lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        } else {
            Color.clear.frame(height: compact ? 38 : 60)
        }
    }

    private func keypad(compact: Bool) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(compact ? 56 : 76)), count: 3),
            spacing: compact ? 4 : 11
        ) {
            ForEach(keys, id: \.0) { key, letters in
                Button {
                    guard digits.count < 11 else { return }
                    digits.append(key)
                } label: {
                    VStack(spacing: 1) {
                        Text(key)
                            .font(.system(size: compact ? 24 : 31, weight: .regular, design: .rounded))
                        Text(letters)
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.3)
                    }
                    .frame(width: compact ? 52 : 72, height: compact ? 52 : 72)
                    .background(TayaTheme.surface, in: Circle())
                    .overlay { Circle().stroke(TayaTheme.divider, lineWidth: 1) }
                    .foregroundStyle(TayaTheme.ink)
                    .shadow(color: Color.black.opacity(0.035), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(key)
            }
        }
    }

    private func callControls(compact: Bool) -> some View {
        HStack(spacing: compact ? 28 : 36) {
            Color.clear.frame(width: compact ? 44 : 56, height: compact ? 44 : 56)
            Button {
                onCall()
            } label: {
                Image(systemName: "phone.fill")
                    .font(.system(size: compact ? 18 : 23, weight: .semibold))
                    .frame(width: compact ? 48 : 66, height: compact ? 48 : 66)
                    .background(TayaTheme.accentStrong, in: Circle())
                    .foregroundStyle(TayaTheme.canvas)
                    .shadow(color: TayaTheme.accent.opacity(0.25), radius: 14, y: 7)
            }
            .buttonStyle(.plain)
            .disabled(!isExactMatch)
            .opacity(isExactMatch ? 1 : 0.3)
            .accessibilityLabel("拨号")
            .accessibilityHint(isExactMatch ? "呼叫 \(companion.name)" : "请输入完整号码")

            Button {
                if !digits.isEmpty { digits.removeLast() }
            } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: compact ? 18 : 22, weight: .medium))
                    .frame(width: compact ? 44 : 56, height: compact ? 44 : 56)
                    .foregroundStyle(TayaTheme.ink)
            }
            .buttonStyle(.plain)
            .opacity(digits.isEmpty ? 0 : 1)
            .disabled(digits.isEmpty)
            .accessibilityLabel("删除一位")
        }
    }
}
