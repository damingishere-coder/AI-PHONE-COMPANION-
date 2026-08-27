// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "AIPhoneCompanion",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "AIPhoneCompanionCore",
            targets: ["AIPhoneCompanionCore"]
        ),
        .executable(
            name: "gemini-live-smoke-test",
            targets: ["GeminiLiveSmokeTest"]
        )
    ],
    targets: [
        .target(
            name: "AIPhoneCompanionCore",
            path: "AIPhoneCompanion",
            exclude: [
                "App",
                "Assets.xcassets",
                "Domain/Models/CallRecord.swift",
                "Domain/Models/CompanionTA.swift",
                "Domain/Models/FutureEvent.swift",
                "Domain/Models/Memory.swift",
                "Domain/Models/RelationshipEvent.swift",
                "Features/Onboarding/TAOnboardingView.swift",
                "Features/Settings",
                "Features/Phone",
                "Features/Call/LiveCallController.swift",
                "Features/Call/LiveCallView.swift",
                "Infrastructure/Audio",
                "Presentation",
                "PrivacyInfo.xcprivacy"
            ],
            swiftSettings: [
                // The standalone Command Line Tools installation does not ship
                // SwiftDataMacros. Xcode builds intentionally do not define this.
                .define("COMMAND_LINE_VALIDATION")
            ]
        ),
        .testTarget(
            name: "AIPhoneCompanionCoreTests",
            dependencies: ["AIPhoneCompanionCore"],
            path: "AIPhoneCompanionTests"
        ),
        .executableTarget(
            name: "GeminiLiveSmokeTest",
            dependencies: ["AIPhoneCompanionCore"],
            path: "Verification/GeminiLiveSmokeTest"
        )
    ]
)
