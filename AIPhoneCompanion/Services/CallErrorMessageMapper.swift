import Foundation

/// Keeps provider, framework and device diagnostics out of the phone UI while
/// preserving the few recovery actions a TestFlight user can actually take.
public enum CallErrorMessageMapper {
    public static func message(for error: Error) -> String {
        guard let appError = error as? AppError else {
            return "通话暂时不可用，请稍后重试。"
        }

        switch appError {
        case let .configuration(configurationError):
            return configurationError.localizedDescription
        case let .audio(audioError):
            if audioError == .microphonePermissionDenied {
                return audioError.localizedDescription
            }
            return "电话音频暂时不可用，请挂断后重试。"
        case .voice:
            return "实时语音暂时不可用，请检查网络后重试。"
        case .persistence:
            return "本地数据暂时不可用，请稍后重试。"
        }
    }
}
