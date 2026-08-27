import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct CallErrorMessageMapperTests {
    @Test("Call UI does not expose raw provider or system diagnostics")
    func hidesRawDiagnostics() {
        let provider = CallErrorMessageMapper.message(for: AppError.voice(
            .connectionFailed("wss://example.invalid?key=secret")
        ))
        let audio = CallErrorMessageMapper.message(for: AppError.audio(
            .engineStartFailed("AVAudioSession error -50 on device Alice-iPhone")
        ))

        #expect(!provider.contains("secret"))
        #expect(!provider.contains("wss://"))
        #expect(!audio.contains("Alice-iPhone"))
        #expect(!audio.contains("-50"))
    }

    @Test("Microphone denial remains actionable and missing credentials remain understandable")
    func keepsActionableMessages() {
        #expect(CallErrorMessageMapper.message(for: AppError.audio(
            .microphonePermissionDenied
        )) == "需要麦克风权限才能拨打电话。")
        #expect(CallErrorMessageMapper.message(for: AppError.configuration(
            .missingRealtimeVoiceAPIKey
        )) == "实时语音服务尚未配置，请联系测试负责人。")
    }
}
