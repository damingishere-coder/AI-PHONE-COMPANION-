import SwiftData
import SwiftUI

struct DataPrivacyView: View {
    let companion: CompanionTA
    let environment: TayaAppEnvironment

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Memory.updatedAt, order: .reverse) private var allMemories: [Memory]
    @Query(sort: \CallRecord.startedAt, order: .reverse) private var allCalls: [CallRecord]
    @State private var showDeleteAllConfirmation = false
    @State private var errorMessage: String?
    @State private var isDeletingAll = false

    private var memories: [Memory] {
        allMemories.filter { $0.taId == companion.id }
    }

    private var calls: [CallRecord] {
        allCalls.filter { $0.taId == companion.id }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TayaScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        brandSummary
                        privacyCard
                        #if os(macOS)
                        macRuntimeCard(environment)
                        #endif
                        memoryCard
                        feedbackCard
                        destructiveCard
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .tayaCard()
                        }
                    }
                    .padding(.horizontal, TayaTheme.pagePadding)
                    .padding(.vertical, 18)
                }
            }
            .navigationTitle("设置与隐私")
            .tayaInlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(TayaTheme.accentStrong)
                }
            }
            .alert("清除全部本地数据？", isPresented: $showDeleteAllConfirmation) {
                Button("取消", role: .cancel) {}
                Button("清除", role: .destructive) {
                    Task { await deleteAll() }
                }
            } message: {
                Text("此操作无法撤销。清除后将回到 Taya 首次设置。")
            }
        }
        .presentationBackground(TayaTheme.canvas)
    }

    private var brandSummary: some View {
        HStack(spacing: 14) {
            TayaBrandMark(size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text("Taya")
                    .font(.title3.bold())
                    .foregroundStyle(TayaTheme.ink)
                Text("你的通话、记忆与关系数据")
                    .font(.subheadline)
                    .foregroundStyle(TayaTheme.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tayaCard()
    }

    private var privacyCard: some View {
        settingsSection(title: "隐私", systemName: "lock.shield.fill") {
            Text("实时通话音频会发送给实时语音服务生成回答。通话文字、记忆、关系和通话记录保存在本机，不作为聊天界面展示。")
            Divider().overlay(TayaTheme.divider)
            Text("实时天气或新闻问题可能发送给搜索服务。诊断反馈不会包含通话原文、记忆内容或密钥。")
        }
    }

    private var memoryCard: some View {
        settingsSection(title: "基础记忆", systemName: "brain.head.profile") {
            if memories.isEmpty {
                Text("还没有已整理的记忆。通话后，重要信息会在这里出现。")
                    .foregroundStyle(TayaTheme.secondaryInk)
            } else {
                ForEach(Array(memories.enumerated()), id: \.element.id) { index, memory in
                    if index > 0 { Divider().overlay(TayaTheme.divider) }
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(memory.content)
                                .foregroundStyle(TayaTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(memory.type.displayName)
                                .font(.caption)
                                .foregroundStyle(TayaTheme.secondaryInk)
                        }
                        Spacer(minLength: 8)
                        Button(role: .destructive) {
                            delete(memory)
                        } label: {
                            Image(systemName: "trash")
                                .frame(width: 44, height: 44)
                                .background(TayaTheme.destructiveWash, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("删除这条记忆")
                    }
                }
            }
            Text("你也可以在通话中用自然语言纠正称呼和边界。删除记忆不会改变 TA 的身份。")
                .font(.caption)
                .foregroundStyle(TayaTheme.secondaryInk)
        }
    }

    private func macRuntimeCard(_ environment: TayaAppEnvironment) -> some View {
        settingsSection(title: "本机验证", systemName: "waveform.badge.mic") {
            diagnosticRow(title: "构建", value: Self.buildChannel)
            Divider().overlay(TayaTheme.divider)
            diagnosticRow(title: "模型", value: environment.configuration.realtimeVoiceModel)
            Divider().overlay(TayaTheme.divider)
            diagnosticRow(
                title: "Search",
                value: environment.configuration.realtimeVoiceSearchEnabled ? "已开启" : "已关闭"
            )
            Divider().overlay(TayaTheme.divider)
            diagnosticRow(
                title: "开发凭据",
                value: Self.hasRealtimeCredential(environment.configuration) ? "已配置" : "未配置"
            )
            Divider().overlay(TayaTheme.divider)
            diagnosticRow(title: "音频路由", value: "系统默认输入与输出")
            Text("这里仅显示安全配置状态，不显示密钥。自动化通过不代表真实麦克风、扬声器、网络或自然听感已经通过。")
                .font(.caption)
                .foregroundStyle(TayaTheme.secondaryInk)
        }
    }

    private func diagnosticRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(title)
                .foregroundStyle(TayaTheme.secondaryInk)
            Spacer(minLength: 12)
            Text(value)
                .font(.body.monospaced())
                .foregroundStyle(TayaTheme.ink)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    private static var buildChannel: String {
        #if DEBUG
        "本机 Debug"
        #else
        "Release（语音关闭）"
        #endif
    }

    private static func hasRealtimeCredential(_ configuration: AppConfiguration) -> Bool {
        configuration.realtimeVoiceTokenBrokerURL != nil
            || configuration.realtimeVoiceEphemeralToken != nil
            || configuration.realtimeVoiceAPIKey != nil
    }

    private var feedbackCard: some View {
        settingsSection(title: "反馈", systemName: "bubble.left.and.text.bubble.right.fill") {
            ShareLink(item: diagnosticsReport) {
                HStack {
                    Label("分享反馈与诊断", systemImage: "square.and.arrow.up")
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .font(.headline)
                .foregroundStyle(TayaTheme.accentStrong)
                .frame(minHeight: 44)
            }
            Text("请在分享内容顶部补充问题现象。系统只附带版本和通话状态计数。")
                .font(.caption)
                .foregroundStyle(TayaTheme.secondaryInk)
        }
    }

    private var destructiveCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(role: .destructive) {
                showDeleteAllConfirmation = true
            } label: {
                HStack {
                    Label("清除全部本地数据", systemImage: "trash.fill")
                    Spacer()
                    if isDeletingAll { ProgressView() }
                }
                .font(.headline)
                .frame(minHeight: 44)
            }
            .disabled(isDeletingAll)
            Text("会删除固定 TA、所有通话记录、通话文字、记忆、未来事件和关系历史，且无法撤销。")
                .font(.caption)
                .foregroundStyle(TayaTheme.secondaryInk)
        }
        .padding(18)
        .background(TayaTheme.destructiveWash, in: RoundedRectangle(cornerRadius: TayaTheme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TayaTheme.cardRadius, style: .continuous)
                .stroke(Color.red.opacity(0.18), lineWidth: 1)
        }
    }

    private func settingsSection<Content: View>(
        title: String,
        systemName: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: systemName)
                .font(.headline)
                .foregroundStyle(TayaTheme.ink)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 13) {
                content()
            }
            .font(.subheadline)
            .foregroundStyle(TayaTheme.ink)
            .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tayaCard()
    }

    private var diagnosticsReport: String {
        let failedReasons: Set<CallEndReason> = [.networkFailure, .providerFailure, .audioFailure]
        let bundle = Bundle.main
        return DiagnosticsReportBuilder().build(DiagnosticsSnapshot(
            appVersion: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
            buildNumber: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            callCount: calls.count,
            totalReconnectCount: calls.reduce(0) { $0 + $1.reconnectCount },
            failedCallCount: calls.filter { record in
                record.endReason.map(failedReasons.contains) ?? false
            }.count
        ))
    }

    private func delete(_ memory: Memory) {
        do {
            try environment.localDataManager.delete(memory: memory)
            errorMessage = nil
        } catch {
            errorMessage = "记忆删除失败，请重试。"
        }
    }

    @MainActor
    private func deleteAll() async {
        guard !isDeletingAll else { return }
        isDeletingAll = true
        do {
            try await environment.localDataManager.deleteAll()
            dismiss()
        } catch {
            errorMessage = "本地数据未能完全清除，请重试。"
            isDeletingAll = false
        }
    }
}

private extension MemoryType {
    var displayName: String {
        switch self {
        case .userFact: return "用户信息"
        case .sharedExperience: return "共同经历"
        case .recent: return "近期记忆"
        case .longTerm: return "长期记忆"
        case .futureEvent: return "未来事件"
        case .relationship: return "关系节点"
        case .preferenceBoundary: return "偏好与边界"
        }
    }
}
