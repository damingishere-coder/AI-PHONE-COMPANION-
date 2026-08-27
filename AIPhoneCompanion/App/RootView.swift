import SwiftData
import SwiftUI

struct RootView: View {
    @Query(sort: \CompanionTA.createdAt) private var companions: [CompanionTA]

    var body: some View {
        if let companion = companions.first {
            PhoneRootView(companion: companion)
        } else {
            TAOnboardingView()
        }
    }
}
