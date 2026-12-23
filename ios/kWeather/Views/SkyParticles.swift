import Foundation

/// How many stars, raindrops or snowflakes are in the sky. Sky.metal draws them.
struct SkyParticles: Equatable {
    var falling = 0
    var isSnow = false
    var stars = 0.0         // 0 is none, 1 is a clear night
    var wind = 0.0          // km/h
    static let starCount = 70

    init() {}

    init(hour: HourWeather, daylight: Float) {
        isSnow = hour.condition == .snow
        falling = max(0, min(80, Int(hour.precipitation * (isSnow ? 55 : 16))))
        let night = Double(1 - daylight) * (1 - hour.cloudCover)
        stars = night > 0.05 ? night : 0
        wind = hour.windSpeed
    }
}
