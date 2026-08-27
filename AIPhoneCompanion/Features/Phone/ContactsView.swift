import SwiftUI

struct ContactsView: View {
    let companion: CompanionTA
    let onCall: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                TayaScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        TayaPageHeader(
                            eyebrow: "你的固定 TA",
                            title: "联系人",
                            subtitle: "一个号码，一段会继续生长的关系"
                        )
                        companionCard
                    }
                    .padding(.horizontal, TayaTheme.pagePadding)
                    .padding(.top, 18)
                    .padding(.bottom, 28)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ContactDestination.self) { _ in
                ContactDetailView(companion: companion, onCall: onCall)
            }
        }
    }

    private var companionCard: some View {
        VStack(spacing: 20) {
            HStack(alignment: .top, spacing: 17) {
                AvatarView(
                    initial: companion.initial,
                    backgroundHex: companion.avatarBackground,
                    size: 82
                )
                VStack(alignment: .leading, spacing: 6) {
                    Text(companion.name)
                        .font(.title2.bold())
                        .foregroundStyle(TayaTheme.ink)
                        .lineLimit(2)
                    Text(PhoneNumberFormatting.display(companion.virtualPhoneNumber))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(TayaTheme.secondaryInk)
                    Text(companion.relationshipState)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TayaTheme.accentStrong)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(TayaTheme.accentWash, in: Capsule())
                }
                Spacer(minLength: 0)
            }

            Text(companion.identityDescription)
                .font(.body)
                .foregroundStyle(TayaTheme.secondaryInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineSpacing(3)

            Divider().overlay(TayaTheme.divider)

            HStack(spacing: 12) {
                Button(action: onCall) {
                    Label("拨号", systemImage: "phone.fill")
                }
                .buttonStyle(TayaPrimaryButtonStyle())

                NavigationLink(value: ContactDestination.detail) {
                    Label("详情", systemImage: "chevron.right")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 54)
                        .background(TayaTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous)
                                .stroke(TayaTheme.divider, lineWidth: 1)
                        }
                        .foregroundStyle(TayaTheme.ink)
                }
            }
        }
        .tayaCard(padding: 20)
    }
}

private enum ContactDestination: Hashable {
    case detail
}

private struct ContactDetailView: View {
    let companion: CompanionTA
    let onCall: () -> Void

    var body: some View {
        ZStack {
            TayaScreenBackground()
            ScrollView {
                VStack(spacing: 22) {
                    AvatarView(
                        initial: companion.initial,
                        backgroundHex: companion.avatarBackground,
                        size: 126
                    )
                    VStack(spacing: 6) {
                        Text(companion.name)
                            .font(.largeTitle.bold())
                            .foregroundStyle(TayaTheme.ink)
                            .multilineTextAlignment(.center)
                        Text(PhoneNumberFormatting.display(companion.virtualPhoneNumber))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(TayaTheme.secondaryInk)
                    }

                    Button(action: onCall) {
                        Label("呼叫 \(companion.name)", systemImage: "phone.fill")
                    }
                    .buttonStyle(TayaPrimaryButtonStyle())

                    VStack(spacing: 0) {
                        detailRow(title: "身份", value: companion.identityDescription)
                        Divider().overlay(TayaTheme.divider)
                        detailRow(title: "当前关系", value: companion.relationshipState)
                        Divider().overlay(TayaTheme.divider)
                        detailRow(
                            title: "声音",
                            value: CuratedVoice(rawValue: companion.voiceId)?.displayName ?? "精选声音"
                        )
                    }
                    .tayaCard(padding: 0)
                }
                .padding(.horizontal, TayaTheme.pagePadding)
                .padding(.top, 24)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("联系人详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func detailRow(title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(TayaTheme.secondaryInk)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.body)
                .foregroundStyle(TayaTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
    }
}
