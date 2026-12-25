// swift-tools-version: 6.0
import PackageDescription

// Only for the tests: `swift test` checks the forecast logic and the movement without a simulator. The app itself is built from kWeather.xcodeproj.
let package = Package(
    name: "ForecastLogic",
    platforms: [.macOS(.v15), .iOS(.v18)],
    targets: [
        .target(name: "ForecastLogic", path: ".",
                exclude: ["ForecastTests", "MotionTests", "Support", "tools", "README.md", "kWeather.xcodeproj",
                          "kWeather/AppModel.swift", "kWeather/Measure.swift", "kWeather/kWeatherApp.swift",
                          "kWeather/Object/Glass.metal", "kWeather/Object/Object.metal", "kWeather/Object/Sky.metal",
                          "kWeather/Object/Figure.swift", "kWeather/Object/GlassView.swift", "kWeather/Object/LightModel.swift", "kWeather/Object/ObjectView.swift", "kWeather/Object/Tilt.swift",
                          "kWeather/Views/DayCurve.swift", "kWeather/Views/DetailSections.swift", "kWeather/Views/Fold.swift", "kWeather/Views/HomeView.swift", "kWeather/Views/PlacesView.swift",
                          "kWeatherWidgets/Characters.xcassets", "kWeatherWidgets/Fonts", "kWeatherWidgets/PrivacyInfo.xcprivacy",
                          "kWeatherWidgets/LiveCharacter.swift", "kWeatherWidgets/Stagebox.swift", "kWeatherWidgets/Timeline.swift", "kWeatherWidgets/Widgets.swift",
                          "kWeather/Assets.xcassets", "kWeather/Services", "kWeather/Sounds", "kWeather/PrivacyInfo.xcprivacy"],
                sources: ["Shared", "kWeatherWidgets/Answers.swift", "kWeather/Object/ObjectMotion.swift", "kWeather/Object/Pacing.swift", "kWeather/Views/SkyParticles.swift"]),
        .testTarget(name: "ForecastTests", dependencies: ["ForecastLogic"], path: "ForecastTests", resources: [.copy("Samples")]),
        .testTarget(name: "MotionTests", dependencies: ["ForecastLogic"], path: "MotionTests"),
    ],
    swiftLanguageModes: [.v5]
)
