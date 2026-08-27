#if os(macOS)
import SwiftUI

struct TayaMacRootView: View {
    let companion: CompanionTA
    let environment: TayaAppEnvironment

    @State private var selection: MacSidebarDestination? = .recent
    @State private var callPresented = false

    var body: some View {
        NavigationSplitView {
            List(MacSidebarDestination.allCases, selection: $selection) { destination in
                Label(destination.title, systemImage: destination.systemName)
                    .tag(destination)
            }
            .navigationTitle("Taya")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom) {
                companionSummary
                    .padding(12)
            }
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(TayaTheme.accentStrong)
        .sheet(isPresented: $callPresented) {
            LiveCallView(companion: companion, environment: environment) {
                callPresented = false
            }
            .frame(minWidth: 520, idealWidth: 620, minHeight: 680, idealHeight: 760)
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection ?? .recent {
        case .recent:
            RecentCallsView(
                companion: companion,
                environment: environment,
                onCall: startCall
            )
        case .contacts:
            ContactsView(companion: companion, onCall: startCall)
        case .keypad:
            DialPadView(companion: companion, onCall: startCall)
        case .settings:
            DataPrivacyView(companion: companion, environment: environment)
        }
    }

    private var companionSummary: some View {
        HStack(spacing: 10) {
            AvatarView(
                initial: companion.initial,
                backgroundHex: companion.avatarBackground,
                size: 36
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(companion.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(companion.relationshipState)
                    .font(.caption)
                    .foregroundStyle(TayaTheme.secondaryInk)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(action: startCall) {
                Image(systemName: "phone.fill")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("呼叫 \(companion.name)")
        }
        .padding(10)
        .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func startCall() {
        guard !callPresented else { return }
        callPresented = true
    }
}

private enum MacSidebarDestination: String, CaseIterable, Identifiable {
    case recent
    case contacts
    case keypad
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: "最近通话"
        case .contacts: "联系人"
        case .keypad: "拨号盘"
        case .settings: "设置与隐私"
        }
    }

    var systemName: String {
        switch self {
        case .recent: "clock.fill"
        case .contacts: "person.crop.circle.fill"
        case .keypad: "circle.grid.3x3.fill"
        case .settings: "gearshape.fill"
        }
    }
}
#endif
