// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "islet",
    platforms: [.macOS(.v15)],
    targets: [.executableTarget(name: "islet", swiftSettings: [.swiftLanguageMode(.v5), .enableUpcomingFeature("BareSlashRegexLiterals")])]
)
