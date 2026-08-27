import SwiftUI

struct PhoneRootView: View {
    let companion: CompanionTA
    let environment: TayaAppEnvironment
    @State private var selectedTab: PhoneTab = .recent
    @State private var callPresented = false

    var body: some View {
        ZStack {
            RecentCallsView(companion: companion, environment: environment, onCall: startCall)
                .opacity(selectedTab == .recent ? 1 : 0)
                .allowsHitTesting(selectedTab == .recent)
                .accessibilityHidden(selectedTab != .recent)
            ContactsView(companion: companion, onCall: startCall)
                .opacity(selectedTab == .contacts ? 1 : 0)
                .allowsHitTesting(selectedTab == .contacts)
                .accessibilityHidden(selectedTab != .contacts)
            DialPadView(companion: companion, onCall: startCall)
                .opacity(selectedTab == .keypad ? 1 : 0)
                .allowsHitTesting(selectedTab == .keypad)
                .accessibilityHidden(selectedTab != .keypad)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TayaTabBar(selection: $selectedTab)
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 6)
        }
        .tint(TayaTheme.accentStrong)
        .tayaCallPresentation(isPresented: $callPresented) {
            LiveCallView(companion: companion, environment: environment) {
                callPresented = false
            }
        }
    }

    private func startCall() {
        guard !callPresented else { return }
        callPresented = true
    }
}

private enum PhoneTab: String, CaseIterable, Identifiable {
    case recent
    case contacts
    case keypad

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: "通话"
        case .contacts: "联系人"
        case .keypad: "拨号"
        }
    }

    var systemName: String {
        switch self {
        case .recent: "clock"
        case .contacts: "person.crop.circle"
        case .keypad: "circle.grid.3x3"
        }
    }

    var selectedSystemName: String {
        switch self {
        case .recent: "clock.fill"
        case .contacts: "person.crop.circle.fill"
        case .keypad: "circle.grid.3x3.fill"
        }
    }
}

private struct TayaTabBar: View {
    @Binding var selection: PhoneTab
    @Namespace private var selectionAnimation

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PhoneTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: selection == tab ? tab.selectedSystemName : tab.systemName)
                            .font(.system(size: 18, weight: .semibold))
                        Text(tab.title)
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(selection == tab ? TayaTheme.ink : TayaTheme.secondaryInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background {
                        if selection == tab {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(TayaTheme.accentWash)
                                .matchedGeometryEffect(id: "selected-tab", in: selectionAnimation)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .padding(5)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(TayaTheme.divider.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 20, y: 8)
    }
}
