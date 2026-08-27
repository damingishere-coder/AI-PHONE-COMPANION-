import SwiftData
import SwiftUI

#if os(iOS)
@main
struct AIPhoneCompanionApp: App {
    private let startup: Result<TayaStartupContext, Error>

    init() {
        do {
            let modelContainer = try PersistenceController.makeContainer()
            startup = .success(TayaStartupContext(
                modelContainer: modelContainer,
                environment: TayaAppEnvironment(
                    modelContainer: modelContainer,
                    configuration: .fromEnvironment()
                )
            ))
        } catch {
            AppLogger(category: "Startup").error("本地数据初始化失败")
            startup = .failure(error)
        }
    }

    var body: some Scene {
        WindowGroup {
            switch startup {
            case let .success(context):
                RootView(environment: context.environment)
                    .modelContainer(context.modelContainer)
            case .failure:
                StartupFailureView()
            }
        }
    }
}
#endif

struct TayaStartupContext {
    let modelContainer: ModelContainer
    let environment: TayaAppEnvironment
}

struct StartupFailureView: View {
    private let report = DiagnosticsReportBuilder().build(DiagnosticsSnapshot(
        appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
        buildNumber: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
        systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
        callCount: 0,
        totalReconnectCount: 0,
        failedCallCount: 0
    ))

    var body: some View {
        ZStack {
            TayaScreenBackground()
            VStack(spacing: 20) {
                TayaBrandMark(size: 72)
                VStack(spacing: 8) {
                    Text("Taya 暂时无法打开本地数据")
                        .font(.title2.bold())
                        .foregroundStyle(TayaTheme.ink)
                        .multilineTextAlignment(.center)
                    Text("请完全退出并重新打开 App。若仍然出现，请分享诊断信息给测试负责人；Taya 不会自动删除你的数据。")
                        .font(.body)
                        .foregroundStyle(TayaTheme.secondaryInk)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }
                ShareLink(item: report) {
                    Label("分享诊断", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(TayaPrimaryButtonStyle())
            }
            .padding(TayaTheme.pagePadding)
            .tayaCard(padding: 22)
            .padding(TayaTheme.pagePadding)
        }
    }
}
