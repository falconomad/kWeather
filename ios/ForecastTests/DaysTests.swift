import Foundation
import Testing
@testable import ForecastLogic

/// Hours grouped into days on the clock of the place, and its sunrise and sunset.
struct DaysTests {
    @Test(arguments: ["Asia/Kathmandu", "Pacific/Auckland", "America/Los_Angeles", "Pacific/Kiritimati"])
    func daysFollowTheClockOfThePlace(zone: String) throws {
        let midnight = moment("2026-12-23 00:00", zone)
        var r = SampleReply(zone, from: midnight)
        r.hourly["temperature_2m"]![23] = 25 // 23:00 on the first day
        r.hourly["temperature_2m"]![24] = -5 // midnight, the second day
        let f = try r.forecast(at: midnight)
        #expect(f.days.count == 10)
        #expect(f.days[0].start == midnight && f.days[1].start == moment("2026-12-24 00:00", zone))
        #expect(f.days[0].high == 25 && f.days[0].low == 10)
        #expect(f.days[1].low == -5)
        #expect(f.dayIndex(for: moment("2026-12-23 23:59", zone)) == 0)
        #expect(f.dayIndex(for: moment("2026-12-24 00:00", zone)) == 1)
    }

    /// One day of 23 and one of 25 hours. In Santiago the clock skips midnight itself.
    @Test(arguments: [("Europe/Berlin", "2026-03-27", 23), ("Europe/Berlin", "2026-10-23", 25),
                      ("America/New_York", "2026-03-06", 23), ("America/New_York", "2026-10-30", 25), ("America/Santiago", "2026-09-04", 23)])
    func clockChanges(zone: String, first: String, hoursOnTheDay: Int) throws {
        let midnight = moment(first + " 00:00", zone)
        var r = SampleReply(zone, from: midnight)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        // The service keeps the offset of the first day for the days, but sunrise and sunset are true moments.
        for i in r.days.indices {
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: i, to: midnight + 12 * 3600)!)!
            r.sunrise[i] = noon.timeIntervalSince1970 - 5 * 3600
            r.sunset[i] = noon.timeIntervalSince1970 + 5 * 3600
        }
        let f = try r.forecast(at: midnight)
        #expect(f.days.count == 10)
        let lengths = zip(f.days, f.days.dropFirst()).map { $1.start.timeIntervalSince($0.start) / 3600 }
        #expect(lengths.filter { $0 != 24 } == [Double(hoursOnTheDay)])
        for day in f.days {
            let rise = try #require(day.sunrise), set = try #require(day.sunset)
            #expect(calendar.isDate(rise, inSameDayAs: day.start) && calendar.component(.hour, from: rise) == 7)
            #expect(calendar.isDate(set, inSameDayAs: day.start) && calendar.component(.hour, from: set) == 17)
        }
    }

    /// The service counts rain up to the full hour, so what it reports at midnight fell the evening before.
    @Test func rainBeforeMidnightBelongsToTheEveningBefore() throws {
        let midnight = moment("2026-12-23 00:00")
        var r = SampleReply("UTC", from: midnight, days: 3)
        r.hourly["precipitation"]![24] = 6
        r.hourly["precipitation_probability"]![24] = 90
        let days = try r.forecast(at: midnight).days
        #expect(days[0].precipitation == 6 && days[0].chance == 0.9)
        #expect(days[1].precipitation == 0 && days[1].chance == 0.05)
    }

    @Test func wetHoursDecideTheConditionOfTheDay() throws {
        let midnight = moment("2026-12-23 00:00")
        var r = SampleReply("UTC", from: midnight, days: 2)
        for i in 8..<13 { r.hourly["weather_code"]![i] = 61; r.hourly["precipitation"]![i] = 1 }
        for i in 25..<30 { r.hourly["weather_code"]![i] = 61; r.hourly["precipitation"]![i] = 1 } // at night
        let days = try r.forecast(at: midnight).days
        #expect(days[0].condition == .rain && days[1].condition == .clear)
    }

    // MARK: Sunrise and sunset

    @Test func onceTheSunIsDownTheNextDayCounts() throws {
        let midnight = moment("2026-12-23 00:00"), f = try SampleReply("UTC", from: midnight).forecast(at: midnight)
        for (time, day) in [("03:00", 0), ("12:00", 0), ("17:59", 0), ("18:00", 1), ("23:30", 1)] {
            let sun = try #require(f.reading(at: moment("2026-12-23 " + time), unit: .celsius)).sunTimes
            #expect(sun.rise == f.days[day].sunrise && sun.set == f.days[day].sunset)
        }
    }

    @Test(arguments: [nil, 0.0])
    func withoutSunriseTheUVIndexDecides(missing: Double?) throws {
        let midnight = moment("2026-12-23 00:00", "Europe/Oslo")
        var r = SampleReply("Europe/Oslo", from: midnight)
        r.sunrise = r.days.map { _ in missing }
        r.sunset = r.sunrise
        r.hourly["uv_index"]![12] = 1
        let f = try r.forecast(at: midnight), day = f.days[0]
        #expect(day.sunrise == nil && day.sunset == nil)
        #expect(day.isDaylight(f.hours[12].date, fallback: f.hours[12].uvIndex > 0))
        #expect(!day.isDaylight(f.hours[13].date, fallback: f.hours[13].uvIndex > 0))
    }

    /// In June the sun sets in Reykjavik after midnight.
    @Test func sunsetAfterMidnightStillEndsTheDayBefore() throws {
        let zone = "Atlantic/Reykjavik", midnight = moment("2026-06-18 00:00", zone)
        var r = SampleReply(zone, from: midnight)
        r.sunrise = r.days.map { $0 + 2 * 3600 + 55 * 60 }
        r.sunset = r.days.map { $0 + 24 * 3600 + 4 * 60 }
        for day in try r.forecast(at: midnight).days {
            #expect(day.isDaylight(day.start + 13 * 3600, fallback: false))
            #expect(!day.isDaylight(day.start + 2 * 3600, fallback: false))
        }
    }
}
