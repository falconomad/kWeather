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

/// What is really in the sky while the weather changes. Drops and flakes come and go one after the other, stars fade,
/// and the wind picks up. So nothing appears or jumps from one picture to the next.
struct SkyFlow {
    /// The last one is only partly visible while their number changes.
    private(set) var rain = 0.0, snow = 0.0
    private(set) var stars = 0.0, wind = 0.0
    private var hasStarted = false

    var isFalling: Bool { rain > 0 || snow > 0 }
    var isEmpty: Bool { !isFalling && stars == 0 }

    mutating func step(_ dt: Double, toward goal: SkyParticles, calm: Bool = false) {
        let falling = calm ? 0 : Double(goal.falling)
        // The first weather is simply there. With Reduce Motion nothing falls at all.
        guard hasStarted, !calm else {
            hasStarted = true
            rain = goal.isSnow ? 0 : falling
            snow = goal.isSnow ? falling : 0
            stars = goal.stars
            wind = goal.wind
            return
        }
        rain = Self.near(rain, goal.isSnow ? 0 : falling, 1 - exp(-dt * 3.5), within: 0.2)
        snow = Self.near(snow, goal.isSnow ? falling : 0, 1 - exp(-dt * 3.5), within: 0.2)
        stars = Self.near(stars, goal.stars, 1 - exp(-dt * 5), within: 0.004)
        wind = Self.near(wind, goal.wind, 1 - exp(-dt * 2), within: 0.05)
    }

    private static func near(_ now: Double, _ goal: Double, _ share: Double, within: Double) -> Double {
        abs(goal - now) < within ? goal : now + (goal - now) * share
    }
}
