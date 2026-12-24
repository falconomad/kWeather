// swift-tools-version: 6.0
import PackageDescription

// Only for the tests: `swift test` checks the forecast logic without a simulator. The app itself is built from kWeather.xcodeproj.
let package = Package(
    name: "ForecastLogic",
    platforms: [.macOS(.v15), .iOS(.v18)],
    targets: [
        .target(name: "ForecastLogic", path: "Shared"),
        .testTarget(name: "ForecastTests", dependencies: ["ForecastLogic"], path: "ForecastTests", resources: [.copy("Samples")]),
    ],
    swiftLanguageModes: [.v5]
)
