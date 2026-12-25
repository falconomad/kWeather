import Foundation
import Testing
@testable import ForecastLogic

/// What the app says has to agree with what it shows.
struct WordsTests {
    private let midnight = moment("2026-12-23 00:00")
    private let now = moment("2026-12-23 14:00")

    private func reply(_ change: (inout SampleReply) -> Void = { _ in }) -> SampleReply {
        var r = SampleReply("UTC", from: midnight, days: 3)
        change(&r)
        return r
    }

    // MARK: Heat and UV

    private func quip(temperature: Double, uv: Double) throws -> String {
        let f = try reply {
            $0.hourly["temperature_2m"] = $0.hours.map { _ in temperature }
            $0.hourly["uv_index"] = $0.hours.map { _ in uv }
        }.forecast(at: now)
        return Metric.weather.quip(try #require(f.reading(at: now, unit: .celsius)))
    }
    private func all(_ topic: String) -> [String] { (0..<11).compactMap { Talk.line(topic, seed: $0) } }

    @Test func strongSunOnACoolDayIsNotCalledHot() throws {
        #expect(all("clear cold").contains(try quip(temperature: 8, uv: 9)))
        #expect(all("clear mild").contains(try quip(temperature: 15, uv: 9)))
        #expect(all("clear hot").contains(try quip(temperature: 30, uv: 9)))
        #expect(all("clear scorching").contains(try quip(temperature: 33, uv: 3)))
    }

    // MARK: Snow or rain

    /// `code` is the weather from 14:00 on. The service reports it at the end of the hour.
    private func summary(code: Double, temperature: Double, from start: String = "14:15") throws -> String? {
        try reply {
            $0.hourly["temperature_2m"] = $0.hours.map { _ in temperature }
            for i in 15...20 { $0.hourly["weather_code"]![i] = code }
            $0.rains(from: moment("2026-12-23 " + start), to: moment("2026-12-23 18:00"), mmPerHour: 2)
        }.forecast(at: now).nextHourSummary(at: now)
    }

    @Test func theConditionDecidesBetweenSnowAndRain() throws {
        #expect(try summary(code: 73, temperature: 2) == "Snow starts in about 15 minutes")
        #expect(try summary(code: 66, temperature: -1) == "Rain starts in about 15 minutes")
        #expect(try summary(code: 3, temperature: 0) == "Snow starts in about 15 minutes")
        #expect(try summary(code: 3, temperature: 5) == "Rain starts in about 15 minutes")
    }

    @Test func whatFallsIsDecidedWhenItFalls() throws {
        // At 13:45 it is cloudy and dry. The hour that begins at 14:00 is one of snow.
        let f = try reply {
            $0.hourly["temperature_2m"] = $0.hours.map { _ in 2 }
            $0.hourly["weather_code"] = $0.hours.map { _ in 3 }
            for i in 15...20 { $0.hourly["weather_code"]![i] = 73 }
            $0.rains(from: moment("2026-12-23 14:15"), to: moment("2026-12-23 18:00"), mmPerHour: 2)
        }.forecast(at: moment("2026-12-23 13:45"))
        #expect(f.nextHourSummary(at: moment("2026-12-23 13:45")) == "Snow starts in about 30 minutes")
    }

    // MARK: The umbrella widget

    /// It may stay on the Home Screen for a long time, so it names the time of day and never counts down.
    @Test(arguments: [0.0, 1, 7.4, 14.9])
    func theUmbrellaNamesTheTime(minute: Double) throws {
        let at = now + minute * 60
        let starts = try reply { $0.rains(from: moment("2026-12-23 14:30"), to: moment("2026-12-23 18:00"), mmPerHour: 2) }.forecast(at: at)
        let dry = try #require(starts.reading(at: at, unit: .celsius))
        #expect(dry.umbrella.big == dry.time(moment("2026-12-23 14:30")) && dry.umbrella.small == "Rain starts" && dry.umbrella.isWet)
        let stops = try reply { $0.rains(from: moment("2026-12-23 13:00"), to: moment("2026-12-23 14:30"), mmPerHour: 2) }.forecast(at: at)
        let wet = try #require(stops.reading(at: at, unit: .celsius))
        #expect(wet.umbrella.big == wet.time(moment("2026-12-23 14:30")) && wet.umbrella.small == "Rain stops")
        // Ten minutes later the same forecast still says the same.
        #expect(try #require(starts.reading(at: at + 600, unit: .celsius)).umbrella.big == dry.umbrella.big)
    }

    @Test func thePeakOfAnotherDayIsNotCalledToday() throws {
        let f = try reply { $0.hourly["uv_index"] = $0.hours.map { _ in 6 } }.forecast(at: now)
        #expect(Metric.uv.detail(try #require(f.reading(ofDay: 1, unit: .celsius))) == "Peaks at 6")
    }

    // MARK: Places

    @Test func aPlaceKeepsItsNameWithoutAConnection() {
        let old = Place(name: "Berlin", detail: "Germany", latitude: 52.52, longitude: 13.40, isCurrent: true)
        let near = Place(name: Place.unnamed, detail: "", latitude: 52.53, longitude: 13.41, isCurrent: true)
        let far = Place(name: Place.unnamed, detail: "", latitude: 48.14, longitude: 11.58, isCurrent: true)
        #expect(near.named(like: old).name == "Berlin" && near.named(like: old).detail == "Germany" && near.named(like: old).latitude == 52.53)
        #expect(far.named(like: old) == far && near.named(like: nil) == near)
        #expect(near.isNear(old) && !far.isNear(old))
    }

    // MARK: Days

    /// On 28 March 2027 the clocks in Berlin go from 2:00 to 3:00, and on 31 October from 3:00 to 2:00.
    @Test(arguments: [("2027-03-27", 23.75), ("2027-03-28", 22.75), ("2027-10-31", 23.75)])
    func theLastQuarterStaysWithinTheDay(day: String, hours: Double) throws {
        let start = moment(day + " 00:00", "Europe/Berlin")
        let f = try SampleReply("Europe/Berlin", from: start, days: 3).forecast(at: start)
        let last = f.lastQuarter(of: f.days[0])
        #expect(last == f.days[0].start + hours * 3600)
        #expect(f.dayIndex(for: last) == 0)
    }

    @Test func aWholeDayShowsTheConditionOfTheList() throws {
        let f = try reply {
            // Tomorrow it rains all morning and evening. Only the early afternoon is clear.
            for i in 24..<48 where !(37...39).contains(i) { $0.hourly["weather_code"]![i] = 61; $0.hourly["precipitation"]![i] = 1 }
        }.forecast(at: now)
        #expect(f.reading(at: f.days[1].start + 13 * 3600, unit: .celsius)?.hour.condition == .clear)
        let tomorrow = try #require(f.reading(ofDay: 1, unit: .celsius))
        #expect(tomorrow.hour.condition == .rain && f.days[1].condition == .rain)
        #expect(tomorrow.isDay && tomorrow.day.start == f.days[1].start)
        #expect(f.reading(ofDay: 99, unit: .celsius) == nil)
    }

    /// Seven hours of each between 7:00 and 21:00. The Android app has the same case.
    @Test func equalVotesGoToTheLastInTheAlphabet() throws {
        let f = try reply { for i in 14..<24 { $0.hourly["weather_code"]![i] = 3 } }.forecast(at: now)
        #expect(f.days[0].condition == .cloudy)
    }
}
