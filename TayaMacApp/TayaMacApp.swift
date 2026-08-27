#if os(macOS)
import SwiftData
import SwiftUI

@main
struct TayaMacApp: App {
    private let startup: Result<TayaStartupContext, Error>

    init() {
        do {
            let arguments = ProcessInfo.processInfo.arguments
            let usesEphemeralStore = arguments.contains("-TayaUITesting")
            let modelContainer = try PersistenceController.makeContainer(inMemory: usesEphemeralStore)
            let environment = TayaAppEnvironment(
                modelContainer: modelContainer,
                configuration: .fromEnvironment()
            )
            #if DEBUG
            if arguments.contains("-TayaUITestingSeedCompanion") {
                try environment.taRepository.save(CompanionTA(
                    name: "测试 TA",
                    initial: "T",
                    avatarBackground: "#708F82",
                    virtualPhoneNumber: "13872815200",
                    voiceId: CuratedVoice.softA.rawValue,
                    identityDescription: "用于验证 Mac 原生布局的本地测试伙伴",
                    relationshipState: "朋友"
                ))
            }
            #endif
            startup = .success(TayaStartupContext(
                modelContainer: modelContainer,
                environment: environment
            ))
        } catch {
            AppLogger(category: "Startup").error("Mac 本地数据初始化失败")
            startup = .failure(error)
        }
    }

    var body: some Scene {
        WindowGroup {
            switch startup {
            case let .success(context):
                RootView(environment: context.environment)
                    .modelContainer(context.modelContainer)
                    .frame(minWidth: 900, minHeight: 620)
            case .failure:
                StartupFailureView()
                    .frame(minWidth: 560, minHeight: 420)
            }
        }
        .defaultSize(width: 1120, height: 760)
    }
}
#endif
