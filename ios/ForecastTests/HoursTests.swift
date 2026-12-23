import Foundation
import Testing
@testable import ForecastLogic

/// Gaps in the reply, and the shift to what is measured now.
struct HoursTests {
    private let midnight = moment("2026-12-23 00:00")
    private var calm: SampleReply { SampleReply("UTC", from: midnight, days: 2) }

    // MARK: Missing values

    @Test func gapRepeatsTheLastKnownValue() throws {
        var r = calm
        r.hourly["temperature_2m"]![3] = 14
        r.hourly["temperature_2m"]![4] = nil
        #expect(try r.forecast(at: midnight).hours[4].temperature == 14)
    }

    @Test func gapAtTheStartTakesTheFirstKnownValue() throws {
        var r = calm
        r.hourly["pressure_msl"] = [nil, nil] + Array(repeating: 1003, count: 46)
        #expect(try r.forecast(at: midnight).hours[0].pressure == 1003)
    }

    @Test func wholeMeasureMissingUsesACalmValue() throws {
        var r = calm
        for key in ["visibility", "uv_index", "precipitation_probability"] { r.hourly[key] = r.hours.map { _ in nil } }
        let hour = try r.forecast(at: midnight).hours[12]
        #expect(hour.visibility == 20 && hour.uvIndex == 0 && hour.chance == 0)
    }

    @Test func shortListIsFilledUp() throws {
        var r = calm
        r.hourly["temperature_2m"] = [8, 9]
        #expect(try r.forecast(at: midnight).hours.last?.temperature == 9)
    }

    @Test func noHoursIsAnError() throws {
        var r = calm
        r.hours = []
        #expect(throws: OpenMeteoSource.Failure.self) { try r.forecast(at: midnight) }
    }

    @Test func unitsAreConverted() throws {
        let hour = try calm.forecast(at: midnight).hours[0]
        #expect(hour.humidity == 0.7 && hour.visibility == 24 && hour.chance == 0.05 && hour.cloudCover == 0.2)
    }

    // MARK: What it is like now

    @Test(arguments: [0.0, 15, 30, 45])
    func curveRunsThroughTheMeasuredValue(minute: Double) throws {
        let now = moment("2026-12-23 14:00") + minute * 60
        var r = calm
        r.hourly["temperature_2m"] = r.hours.indices.map { Double($0) }
        r.current = ["time": now.timeIntervalSince1970, "temperature_2m": 21, "relative_humidity_2m": 55]
        let f = try r.forecast(at: now)
        let hour = try #require(f.hour(at: now))
        #expect(abs(hour.temperature - 21) < 0.001)
        #expect(abs(hour.humidity - 0.55) < 0.001)
        // Only the two hours around the present move.
        #expect(f.hours[13].temperature == 13 && f.hours[16].temperature == 16)
    }

    @Test func missingMeasurementsChangeNothing() throws {
        var r = calm
        r.current = ["time": moment("2026-12-23 14:15").timeIntervalSince1970, "temperature_2m": nil, "weather_code": nil]
        let changed = try r.forecast(at: midnight).hours
        #expect(try changed == calm.forecast(at: midnight).hours)
    }

    @Test func measurementOutsideTheHoursChangesNothing() throws {
        for time in ["2026-12-22 23:45", "2026-12-26 12:00"] {
            var r = calm
            r.current = ["time": moment(time).timeIntervalSince1970, "temperature_2m": 30]
            let changed = try r.forecast(at: midnight).hours
            #expect(try changed == calm.forecast(at: midnight).hours)
        }
    }

    @Test func shiftedValuesStayPossible() throws {
        var r = calm
        r.hourly["relative_humidity_2m"] = r.hours.indices.map { $0 == 15 ? 100 : 60 }
        r.current = ["time": moment("2026-12-23 14:00").timeIntervalSince1970, "relative_humidity_2m": 95]
        #expect(try r.forecast(at: midnight).hours.allSatisfy { (0...1).contains($0.humidity) })
    }

    @Test func gustsAreNeverWeakerThanTheWind() throws {
        var r = calm
        r.current = ["time": moment("2026-12-23 14:00").timeIntervalSince1970, "wind_speed_10m": 35]
        #expect(try r.forecast(at: midnight).hours.allSatisfy { $0.windGust >= $0.windSpeed })
    }

    @Test func measuredWeatherCodeSetsTheCondition() throws {
        var r = calm
        r.current = ["time": moment("2026-12-23 14:15").timeIntervalSince1970, "weather_code": 61]
        let hours = try r.forecast(at: midnight).hours
        #expect(hours[14].condition == .rain && hours[13].condition == .clear && hours[15].condition == .clear)
    }

    @Test func codes() {
        let expected: [Int: Condition] = [0: .clear, 2: .partly, 3: .cloudy, 45: .fog, 61: .rain, 75: .snow, 80: .rain, 86: .snow, 95: .storm, 99: .storm]
        for (code, condition) in expected { #expect(OpenMeteoSource.condition(code: code, wind: 5) == condition) }
        #expect(OpenMeteoSource.condition(code: 0, wind: 50) == .wind)
        #expect(OpenMeteoSource.condition(code: 95, wind: 50) == .storm)
    }

    // MARK: Rain by the hour

    /// The service reports the rain between 17:00 and 19:00 at 18:00 and 19:00.
    @Test func rainStartsAndStopsOnTheRightHour() throws {
        var r = calm
        for i in [18, 19] {
            r.hourly["precipitation"]![i] = 2
            r.hourly["precipitation_probability"]![i] = 80
            r.hourly["weather_code"]![i] = 61
        }
        let f = try r.forecast(at: midnight)
        #expect(f.hours.indices.filter { f.hours[$0].precipitation > 0 } == [17, 18])
        #expect(f.hours.indices.filter { f.hours[$0].chance == 0.8 } == [17, 18])
        #expect(f.hours.indices.filter { f.hours[$0].condition == .rain } == [17, 18])
        #expect(f.conditionEnds(after: moment("2026-12-23 12:00")) == moment("2026-12-23 17:00"))
        #expect(f.conditionEnds(after: moment("2026-12-23 17:20")) == moment("2026-12-23 19:00"))
    }

    // MARK: Between the hours

    @Test func numbersGlideBetweenHours() throws {
        var r = calm
        r.hourly["temperature_2m"] = r.hours.indices.map { Double($0) }
        let f = try r.forecast(at: midnight)
        #expect(f.hour(at: moment("2026-12-23 14:30"))?.temperature == 14.5)
        #expect(f.hour(at: moment("2026-12-20 00:00"))?.temperature == 0)
        #expect(f.hour(at: moment("2026-12-30 00:00"))?.temperature == 47)
    }

    @Test func conditionEndsWithinTwelveHours() throws {
        var r = calm
        for i in 20..<48 { r.hourly["weather_code"]![i] = 3 }
        let f = try r.forecast(at: midnight)
        #expect(f.conditionEnds(after: moment("2026-12-23 09:30")) == moment("2026-12-23 20:00"))
        #expect(f.conditionEnds(after: moment("2026-12-23 07:30")) == nil)
    }
}
