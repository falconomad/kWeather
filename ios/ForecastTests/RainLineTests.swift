import Foundation
import Testing
@testable import ForecastLogic

/// "Rain starts in about N minutes".
struct RainLineTests {
    private let midnight = moment("2026-12-23 00:00")

    private func reply(rainFrom start: String, to end: String, mmPerHour: Double = 4) -> SampleReply {
        var r = SampleReply("UTC", from: midnight, days: 2)
        r.rains(from: moment("2026-12-23 " + start), to: moment("2026-12-23 " + end), mmPerHour: mmPerHour)
        return r
    }

    @Test(arguments: [0, 1, 4, 7, 8, 11, 14])
    func startIsRightAtEveryMinuteOfTheQuarter(minute: Int) throws {
        let now = moment("2026-12-23 14:00") + Double(minute) * 60
        let line = try reply(rainFrom: "14:30", to: "16:00").forecast(at: now).nextHour
        let start = try #require(line.firstIndex { $0 > 0.1 })
        #expect(start == 30 - minute)
    }

    @Test(arguments: [0, 1, 4, 7, 8, 11, 14])
    func endIsRightAtEveryMinuteOfTheQuarter(minute: Int) throws {
        let now = moment("2026-12-23 14:00") + Double(minute) * 60
        let line = try reply(rainFrom: "13:00", to: "14:30").forecast(at: now).nextHour
        #expect(line[0] > 0.1)
        let end = try #require(line.firstIndex { $0 <= 0.1 })
        #expect(end == 30 - minute)
    }

    @Test func amountIsPerHourAndStaysInItsQuarter() throws {
        let line = try reply(rainFrom: "14:30", to: "14:45", mmPerHour: 6).forecast(at: moment("2026-12-23 14:00")).nextHour
        #expect(line == Array(repeating: 0, count: 30) + Array(repeating: 6, count: 15) + Array(repeating: 0, count: 15))
    }

    @Test func lineIsSmoothWhileItRains() throws {
        var r = reply(rainFrom: "13:30", to: "14:30", mmPerHour: 2)
        r.rains(from: moment("2026-12-23 14:30"), to: moment("2026-12-23 15:30"), mmPerHour: 8)
        let line = try r.forecast(at: moment("2026-12-23 14:00")).nextHour
        #expect(zip(line, line.dropFirst()).allSatisfy { abs($1 - $0) < 0.5 })
        #expect(line.first == 2 && line.last == 8)
    }

    @Test func lineStartsAtTheMomentOfDecoding() throws {
        let now = moment("2026-12-23 14:07")
        #expect(try reply(rainFrom: "14:30", to: "15:00").forecast(at: now).nextHourStart == now)
    }

    @Test func noQuartersMeansUnknown() throws {
        var r = reply(rainFrom: "14:30", to: "15:00")
        r.hasQuarters = false
        #expect(try r.forecast(at: moment("2026-12-23 14:00")).nextHour.isEmpty)
    }

    /// Unknown must not look like dry.
    @Test func missingQuartersMeanUnknown() throws {
        var r = reply(rainFrom: "14:30", to: "15:00")
        r.rain = r.rain.map { _ in nil }
        #expect(try r.forecast(at: moment("2026-12-23 14:00")).nextHour.isEmpty)
    }

    @Test func oldReplyWithoutQuartersForNowMeansUnknown() throws {
        #expect(try reply(rainFrom: "14:30", to: "15:00").forecast(at: moment("2026-12-26 14:00")).nextHour.isEmpty)
    }

    @Test func missingQuarterLaterInTheDayDoesNotMatter() throws {
        var r = reply(rainFrom: "14:30", to: "15:00")
        r.rain[90] = nil
        #expect(try r.forecast(at: moment("2026-12-23 14:00")).nextHour.count == 60)
    }

    // MARK: In words

    private func says(_ nextHour: [Double], temperature: Double = 10, minutesLater: Double = 0) throws -> String? {
        var r = SampleReply("UTC", from: midnight, days: 2)
        r.hourly["temperature_2m"] = r.hours.map { _ in temperature }
        let now = moment("2026-12-23 14:00")
        var f = try r.forecast(at: now)
        f.nextHour = nextHour
        return f.nextHourSummary(at: now + minutesLater * 60)
    }
    private func dry(_ n: Int) -> [Double] { Array(repeating: 0, count: n) }
    private func wet(_ n: Int) -> [Double] { Array(repeating: 2, count: n) }

    @Test func words() throws {
        #expect(try says(dry(20) + wet(40)) == "Rain starts in about 20 minutes")
        #expect(try says(wet(20) + dry(40)) == "Rain stops in about 20 minutes")
        #expect(try says(wet(60)) == "Rain for the next hour")
        #expect(try says(wet(60), minutesLater: 40) == "Rain for at least 20 minutes")
        #expect(try says(dry(20) + wet(40), temperature: -2) == "Snow starts in about 20 minutes")
    }

    @Test func passedMinutesAreLeftOut() throws {
        #expect(try says(dry(20) + wet(40), minutesLater: 12) == "Rain starts in about 8 minutes")
        #expect(try says(dry(20) + wet(40), minutesLater: 19) == "Rain starts in about 1 minute")
    }

    @Test func nothingToSay() throws {
        #expect(try says(dry(60)) == nil)
        #expect(try says([]) == nil)
        #expect(try says(wet(60), minutesLater: 90) == nil)
    }
}
