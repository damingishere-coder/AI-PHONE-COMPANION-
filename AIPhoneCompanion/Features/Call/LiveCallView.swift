import SwiftUI

struct LiveCallView: View {
    let companion: CompanionTA
    let environment: TayaAppEnvironment
    let onEnded: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var controller: LiveCallController
    @State private var saveError: String?
    @State private var isEnding = false

    init(
        companion: CompanionTA,
        environment: TayaAppEnvironment,
        onEnded: @escaping () -> Void
    ) {
        self.companion = companion
        self.environment = environment
        self.onEnded = onEnded
        _controller = StateObject(wrappedValue: LiveCallController(
            companion: companion,
            environment: environment
        ))
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TayaTheme.canvas, TayaTheme.accentWash.opacity(0.72), TayaTheme.canvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(TayaTheme.accent.opacity(0.11))
                .frame(width: 330, height: 330)
                .blur(radius: 6)
                .offset(y: -105)

            VStack(spacing: 0) {
                HStack {
                    TayaBrandMark(size: 42)
                    Text("Taya 通话")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TayaTheme.secondaryInk)
                    Spacer()
                    Text("端到端会话")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(TayaTheme.secondaryInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(TayaTheme.surface.opacity(0.7), in: Capsule())
                }
                .padding(.top, 14)

                Spacer(minLength: 22)
                ZStack {
                    Circle()
                        .stroke(TayaTheme.accent.opacity(0.18), lineWidth: 18)
                        .frame(width: 174, height: 174)
                    AvatarView(
                        initial: companion.initial,
                        backgroundHex: companion.avatarBackground,
                        size: 136
                    )
                }
                Text(companion.name)
                    .font(.largeTitle.bold())
                    .foregroundStyle(TayaTheme.ink)
                    .padding(.top, 24)
                Text(controller.statusText)
                    .font(.body.monospacedDigit().weight(.medium))
                    .foregroundStyle(statusColor)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)

                Spacer(minLength: 24)

                VStack(spacing: 24) {
                    HStack(spacing: 38) {
                        CallActionButton(
                            systemName: controller.session.isMuted ? "mic.slash.fill" : "mic.fill",
                            title: "静音",
                            selected: controller.session.isMuted
                        ) {
                            Task { await controller.toggleMute() }
                        }
                        if controller.audioCapabilities.contains(.speakerOverride) {
                            CallActionButton(
                                systemName: "speaker.wave.2.fill",
                                title: "扬声器",
                                selected: controller.session.isSpeakerEnabled
                            ) {
                                Task { await controller.toggleSpeaker() }
                            }
                        }
                    }
                    .disabled(controller.session.phase != .connected)

                    CallActionButton(
                        systemName: "phone.down.fill",
                        title: "挂断",
                        destructive: true
                    ) {
                        Task { await endCall() }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(TayaTheme.divider, lineWidth: 1)
                }

                if let saveError {
                    Text(saveError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.top, 12)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
        .interactiveDismissDisabled()
        .task { await startCall() }
        .onChange(of: controller.requestedEndReason) { _, reason in
            guard let reason else { return }
            Task { await endCall(reason: reason) }
        }
        .onChange(of: scenePhase) { _, phase in
            controller.applicationPhaseChanged(isActive: phase == .active)
        }
        .onDisappear {
            Task { await controller.cancelWithoutSaving() }
        }
    }

    private var statusColor: Color {
        controller.errorMessage == nil ? TayaTheme.secondaryInk : .red
    }

    @MainActor
    private func startCall() async {
        do {
            let history = try environment.relationshipEventRepository.fetchHistory(for: companion.id)
            let memoryContext = try MemoryRetrievalService(
                memoryRepository: environment.memoryRepository,
                futureEventRepository: environment.futureEventRepository
            ).context(for: companion.id)
            await controller.start(
                relationshipHistory: history,
                memoryContext: memoryContext
            )
        } catch {
            saveError = "暂时无法准备通话，请稍后重试。"
        }
    }

    @MainActor
    private func endCall(reason explicitReason: CallEndReason? = nil) async {
        guard !isEnding else { return }
        isEnding = true
        let reason = explicitReason
            ?? (controller.errorMessage == nil ? .userEnded : .providerFailure)
        guard let record = await controller.end(reason: reason) else {
            onEnded()
            return
        }
        do {
            let transcript = controller.transcript(for: record)
            record.transcriptRef = try await FileTranscriptStore.shared.save(transcript)
            try environment.callRecordRepository.save(record)
            _ = try RelationshipEvolutionService(
                repository: environment.relationshipEventRepository
            ).process(
                companion: companion,
                callId: record.id,
                userUtterances: controller.inputTranscript,
                companionUtterances: controller.outputTranscript,
                at: record.endedAt ?? .now
            )
            let callRelationshipEvents = try environment.relationshipEventRepository
                .fetchHistory(for: companion.id)
                .filter { $0.sourceCallId == record.id }
            _ = try MemoryProcessor(
                memoryRepository: environment.memoryRepository,
                futureEventRepository: environment.futureEventRepository
            ).process(
                transcript: transcript,
                relationshipEvents: callRelationshipEvents,
                at: record.endedAt ?? .now
            )
            onEnded()
        } catch {
            saveError = "通话数据保存失败，请重试。"
            isEnding = false
        }
    }
}
