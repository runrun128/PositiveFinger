// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PositiveFingerCore",
    platforms: [.macOS(.v12)],
    products: [.library(name: "PositiveFingerCore", targets: ["PositiveFingerCore"])],
    targets: [
        .binaryTarget(name: "PFRust", path: "Vendor/PFRust.xcframework"),
        .target(name: "PositiveFingerCore", dependencies: ["PFRust"], path: "PositiveFinger",
                exclude: ["PositiveTicketDemoView.swift", "PositiveFingerCompanion.swift", "Resources", "PositiveCloud.swift", "AppInfo.plist", "AppIcon60x60@2x.png", "AppIcon60x60@3x.png", "ContentView.swift", "PositiveFingerApp.swift", "PositiveFingerHomeView.swift", "PositiveShopView.swift", "KeyboardThemeCatalog.swift", "PrivacyConsentView.swift", "Assets.xcassets", "Preview Content", "PositiveFinger.entitlements", "PrivacyInfo.xcprivacy"],
                sources: ["PositiveWidgetState.swift", "PositiveEngine.swift", "PositiveActivityStore.swift", "PositiveKeyboardTracker.swift", "PrivacyConsent.swift", "PositiveJudgeEngine.swift", "PositiveJudgeLexicon.swift", "PositiveJudgeAdapter.swift"]),
        .testTarget(name: "PositiveFingerCoreTests", dependencies: ["PositiveFingerCore"])
    ]
)
