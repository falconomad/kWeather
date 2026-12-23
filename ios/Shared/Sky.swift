import Foundation

/// The background is the colour of the sky at that place and hour.
struct Sky: Equatable, Sendable {
    var top: SIMD3<Float>
    var bottom: SIMD3<Float>
    /// 0 at night, 1 by day.
    var daylight: Float

    /// Text is dark on a bright sky and white on a dark one.
    var isBright: Bool {
        func light(_ c: SIMD3<Float>) -> Float { c.x * 0.30 + c.y * 0.59 + c.z * 0.11 }
        return light(top) * 0.4 + light(bottom) * 0.6 > 0.52
    }

    static func at(_ hour: HourWeather, day: DayWeather, isDay: Bool) -> Sky {
        var daylight: Float = isDay ? 1 : 0
        var glow: Float = 0
        if let rise = day.sunrise, let set = day.sunset {
            let h = hour.date.timeIntervalSince1970 / 3600
            let up = rise.timeIntervalSince1970 / 3600, down = set.timeIntervalSince1970 / 3600
            daylight = Float(smooth(up - 0.6, up + 0.7, h) * (1 - smooth(down - 0.7, down + 0.6, h)))
            let near = exp(-pow(h - up, 2) * 1.1) + exp(-pow(h - down, 2) * 1.1)
            glow = Float(min(1, near * (1 - hour.cloudCover * 0.75)))
        }
        let d = colours(hour.condition, night: false), n = colours(hour.condition, night: true)
        var top = blend(n.0, d.0, daylight), bottom = blend(n.1, d.1, daylight)
        top = blend(top, rgb(0x7A8DF0), glow * 0.6)
        bottom = blend(bottom, rgb(0xFFC7A1), glow * 0.95)
        return Sky(top: top, bottom: bottom, daylight: daylight)
    }

    static func colours(_ c: Condition, night: Bool) -> (SIMD3<Float>, SIMD3<Float>) {
        let pair: (UInt32, UInt32)
        switch (c, night) {
        case (.clear, false): pair = (0x48A9FF, 0xD9F1FF)
        case (.partly, false): pair = (0x74BDF8, 0xE6F4FF)
        case (.cloudy, false): pair = (0x9FB9D2, 0xEAF0F6)
        case (.rain, false): pair = (0x6FA0CA, 0xD3E4F1)
        case (.storm, false): pair = (0x3A3F74, 0x7A80B4)
        case (.snow, false): pair = (0xA9CDF0, 0xFFFFFF)
        case (.wind, false): pair = (0x5FC6D2, 0xE2F8F5)
        case (.fog, false): pair = (0xB4BFCA, 0xF1F3F5)
        case (.clear, true): pair = (0x050A26, 0x2B3A7A)
        case (.partly, true): pair = (0x0A1030, 0x35427A)
        case (.cloudy, true): pair = (0x131A35, 0x434D75)
        case (.rain, true): pair = (0x0D1836, 0x34496F)
        case (.storm, true): pair = (0x0B0B26, 0x3B386B)
        case (.snow, true): pair = (0x1A2850, 0x5B71A6)
        case (.wind, true): pair = (0x08202F, 0x24596B)
        case (.fog, true): pair = (0x1C2336, 0x56607A)
        }
        return (rgb(pair.0), rgb(pair.1))
    }

    static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        SIMD3(Float((hex >> 16) & 255), Float((hex >> 8) & 255), Float(hex & 255)) / 255
    }
    static func blend(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
}
