import SwiftData
import SwiftUI

struct RecentCallsView: View {
    let companion: CompanionTA
    let environment: TayaAppEnvironment
    let onCall: () -> Void
    @Query(sort: \CallRecord.startedAt, order: .reverse) private var allRecords: [CallRecord]
    @State private var dataPrivacyPresented = false

    private var records: [CallRecord] {
        allRecords.filter { $0.taId == companion.id }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TayaScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        TayaPageHeader(
                            eyebrow: "Taya",
                            title: "最近通话",
                            subtitle: records.isEmpty ? "从第一通电话开始" : "你和 \(companion.name) 的通话记录"
                        ) {
                            TayaIconButton(
                                systemName: "slider.horizontal.3",
                                accessibilityLabel: "数据与隐私"
                            ) {
                                dataPrivacyPresented = true
                            }
                        }

                        if records.isEmpty {
                            emptyState
                        } else {
                            recentList
                        }
                    }
                    .padding(.horizontal, TayaTheme.pagePadding)
                    .padding(.top, 18)
                    .padding(.bottom, 28)
                }
            }
            .tayaNavigationBarHidden()
            .sheet(isPresented: $dataPrivacyPresented) {
                DataPrivacyView(companion: companion, environment: environment)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            TayaBrandMark(size: 78)
            VStack(spacing: 7) {
                Text("准备好听见 \(companion.name) 了吗？")
                    .font(.title3.bold())
                    .foregroundStyle(TayaTheme.ink)
                    .multilineTextAlignment(.center)
                Text("第一通电话会从自然的“喂？”开始。")
                    .font(.subheadline)
                    .foregroundStyle(TayaTheme.secondaryInk)
                    .multilineTextAlignment(.center)
            }
            Button {
                onCall()
            } label: {
                Label("呼叫 \(companion.name)", systemImage: "phone.fill")
            }
            .buttonStyle(TayaPrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .tayaCard(padding: 22)
    }

    private var recentList: some View {
        LazyVStack(spacing: 12) {
            ForEach(records) { record in
                Button(action: onCall) {
                    HStack(spacing: 14) {
                        AvatarView(
                            initial: companion.initial,
                            backgroundHex: companion.avatarBackground,
                            size: 50
                        )
                        VStack(alignment: .leading, spacing: 5) {
                            Text(companion.name)
                                .font(.headline)
                                .foregroundStyle(TayaTheme.ink)
                            HStack(spacing: 6) {
                                Text(Self.dateText(record.startedAt))
                                Text("·")
                                Text(Self.durationText(record.duration))
                            }
                            .font(.caption)
                            .foregroundStyle(TayaTheme.secondaryInk)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "phone.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 42, height: 42)
                            .background(TayaTheme.accentWash, in: Circle())
                            .foregroundStyle(TayaTheme.accentStrong)
                    }
                    .tayaCard(padding: 15)
                }
                .buttonStyle(.plain)
                .accessibilityHint("再次拨号")
            }
        }
    }

    static func durationText(_ duration: TimeInterval) -> String {
        let total = max(0, Int(duration.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours) 小时 \(minutes) 分" }
        if minutes > 0 { return "\(minutes) 分 \(seconds) 秒" }
        return "\(seconds) 秒"
    }

    static func dateText(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return date.formatted(.dateTime.month().day())
    }
}
