import SwiftData
import SwiftUI

struct RootView: View {
    let environment: TayaAppEnvironment
    @Query(sort: \CompanionTA.createdAt) private var companions: [CompanionTA]

    var body: some View {
        if let companion = companions.first {
            #if os(macOS)
            TayaMacRootView(companion: companion, environment: environment)
            #else
            PhoneRootView(companion: companion, environment: environment)
            #endif
        } else {
            TAOnboardingView(environment: environment)
        }
    }
}
