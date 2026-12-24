import Foundation
import Testing
@testable import ForecastLogic

/// Replies of Open-Meteo as they came on 24 December 2026, unchanged.
struct RealReplyTests {
    private func data(_ name: String) throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Samples")))
    }
    private func forecast(_ name: String) throws -> Forecast {
        try OpenMeteoSource.decode(data(name), now: moment("2026-12-24 00:20"))
    }

    @Test(arguments: ["bergen", "newyork-clocks", "palmer", "rothera", "tromso"])
    func everythingArrives(name: String) throws {
        let f = try forecast(name)
        #expect(f.hours.count == 264 && f.days.count >= 10)
        #expect(f.hours.contains { $0.pressure != f.hours[0].pressure } && f.hours.contains { $0.temperature != f.hours[0].temperature })
    }

    /// Hours and quarters both carry the time of their end: an hour is the sum of the four quarters up to it.
    @Test func hoursAddUpFromTheQuartersBeforeThem() throws {
        let r = try JSONDecoder().decode(OpenMeteoSource.Reply.self, from: data("newyork-clocks"))
        let q = try #require(r.minutely_15), amounts = Dictionary(uniqueKeysWithValues: zip(q.time, q.precipitation.map { $0 ?? 0 }))
        var wet = 0
        for (time, amount) in zip(r.hourly.time, r.hourly.precipitation).dropFirst() {
            let sum = (0..<4).reduce(0) { $0 + (amounts[time - Double($1) * 900] ?? 0) }
            #expect(abs((amount ?? 0) - sum) < 0.01)
            if sum > 0 { wet += 1 }
        }
        #expect(wet > 5)
    }

    /// The line of the next hour and the hour itself tell the same.
    @Test func minutesAgreeWithTheHour() throws {
        let reply = try data("newyork-clocks")
        for hour in try OpenMeteoSource.decode(reply, now: moment("2026-10-29 12:00")).hours.dropLast(2) {
            let line = try OpenMeteoSource.decode(reply, now: hour.date).nextHour
            #expect(line.count == 60 && line.contains { $0 > 0 } == (hour.precipitation > 0))
        }
    }

    @Test func daysAfterAClockChangeKeepTheirSun() throws {
        let f = try forecast("newyork-clocks")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = f.timeZone
        for day in f.days {
            let rise = try #require(day.sunrise), set = try #require(day.sunset)
            #expect(calendar.isDate(rise, inSameDayAs: day.start) && calendar.isDate(set, inSameDayAs: day.start))
        }
    }

    /// Palmer Station in December: up at two, down after midnight.
    @Test func sunsetAfterMidnight() throws {
        for day in try forecast("palmer").days {
            #expect(day.sunrise != nil && day.sunset != nil)
            #expect(day.isDaylight(day.start + 13 * 3600, fallback: false) && !day.isDaylight(day.start + 3600, fallback: true))
        }
    }

    @Test(arguments: [("rothera", true), ("tromso", false)])
    func polarSummerAndWinter(name: String, isUp: Bool) throws {
        for day in try forecast(name).days {
            #expect(day.sunrise == nil && day.sunset == nil)
            #expect((0..<24).allSatisfy { day.isDaylight(day.start + Double($0) * 3600, fallback: !isUp) == isUp })
        }
    }
}
