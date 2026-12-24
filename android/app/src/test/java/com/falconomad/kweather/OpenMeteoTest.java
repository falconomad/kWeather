package com.falconomad.kweather;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Test;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.Arrays;

/** The same cases as in the tests of the iPhone app, so that both apps say the same. */
public class OpenMeteoTest {
    private static final int DAYS = 11;
    private static final String[] CALM = {"temperature_2m", "apparent_temperature", "dew_point_2m", "relative_humidity_2m", "precipitation", "precipitation_probability",
            "cloud_cover", "visibility", "pressure_msl", "wind_speed_10m", "wind_gusts_10m", "wind_direction_10m", "uv_index", "weather_code"};
    private static final double[] VALUES = {10, 9, 5, 70, 0, 5, 20, 24_000, 1015, 10, 20, 240, 0, 0};

    private static double moment(String text, String zone) { return LocalDateTime.parse(text).atZone(ZoneId.of(zone)).toEpochSecond(); }
    private static double moment(String time) { return moment("2026-12-23T" + time, "UTC"); }

    private static JSONArray list(int count, double first, double step) throws Exception {
        JSONArray a = new JSONArray();
        for (int i = 0; i < count; i++) a.put(first + i * step);
        return a;
    }

    /** An answer in the shape Open-Meteo sends, with calm, dry weather. */
    private static JSONObject reply(String zone, double midnight) throws Exception {
        JSONObject hourly = new JSONObject().put("time", list(DAYS * 24, midnight, 3600));
        for (int i = 0; i < CALM.length; i++) hourly.put(CALM[i], list(DAYS * 24, VALUES[i], 0));
        return new JSONObject().put("timezone", zone).put("hourly", hourly)
                .put("daily", new JSONObject().put("time", list(DAYS, midnight, 86_400))
                        .put("sunrise", list(DAYS, midnight + 7 * 3600, 86_400)).put("sunset", list(DAYS, midnight + 18 * 3600, 86_400)))
                .put("minutely_15", new JSONObject().put("time", list(DAYS * 96, midnight, 900)).put("precipitation", list(DAYS * 96, 0, 0)));
    }
    private static JSONObject reply() throws Exception { return reply("UTC", moment("00:00")); }

    private static void set(JSONObject r, String name, int hour, Object value) throws Exception { r.getJSONObject("hourly").getJSONArray(name).put(hour, value); }

    /** Even rain between two quarter hours. The service names every quarter after its end. */
    private static JSONObject rains(JSONObject r, String from, String to, double perHour) throws Exception {
        JSONObject q = r.getJSONObject("minutely_15");
        for (int i = 0; i < DAYS * 96; i++) {
            double end = q.getJSONArray("time").getDouble(i);
            if (end - 900 >= moment(from) && end <= moment(to)) q.getJSONArray("precipitation").put(i, perHour / 4);
        }
        return r;
    }

    private static Forecast read(JSONObject r, double now) throws Exception { return OpenMeteo.read(r.toString(), now); }

    private static int firstMinute(double[] line, boolean wet) {
        for (int i = 0; i < line.length; i++) if (line[i] > 0.1 == wet) return i;
        return -1;
    }

    // The next hour

    @Test public void rainStartsAndStopsAtTheRightMinute() throws Exception {
        for (int minute = 0; minute < 15; minute++) {
            double now = moment("14:00") + minute * 60;
            assertEquals(30 - minute, firstMinute(read(rains(reply(), "14:30", "16:00", 4), now).nextHour, true));
            double[] line = read(rains(reply(), "13:00", "14:30", 4), now).nextHour;
            assertTrue(line[0] > 0.1);
            assertEquals(30 - minute, firstMinute(line, false));
        }
    }

    @Test public void amountIsPerHourAndStaysInItsQuarter() throws Exception {
        double[] expected = new double[60];
        Arrays.fill(expected, 30, 45, 6);
        assertArrayEquals(expected, read(rains(reply(), "14:30", "14:45", 6), moment("14:00")).nextHour, 1e-9);
    }

    @Test public void lineIsSmoothWhileItRains() throws Exception {
        double[] line = read(rains(rains(reply(), "13:30", "14:30", 2), "14:30", "15:30", 8), moment("14:00")).nextHour;
        for (int i = 1; i < 60; i++) assertTrue(Math.abs(line[i] - line[i - 1]) < 0.5);
        assertEquals(2, line[0], 1e-9);
        assertEquals(8, line[59], 1e-9);
    }

    @Test public void unknownRainIsNotDry() throws Exception {
        JSONObject gap = reply(), none = reply(), later = reply();
        gap.getJSONObject("minutely_15").getJSONArray("precipitation").put(14 * 4 + 2, JSONObject.NULL);
        none.remove("minutely_15");
        later.getJSONObject("minutely_15").getJSONArray("precipitation").put(90, JSONObject.NULL);
        assertEquals(0, read(gap, moment("14:00")).nextHour.length);
        assertEquals(0, read(none, moment("14:00")).nextHour.length);
        assertEquals(60, read(later, moment("14:00")).nextHour.length);
        assertEquals(0, read(reply(), moment("14:00") + 20 * 86_400).nextHour.length);
    }

    @Test public void words() {
        double[] dryThenWet = new double[60], wetThenDry = new double[60], wet = new double[60], soon = new double[60];
        Arrays.fill(dryThenWet, 20, 60, 2);
        Arrays.fill(wetThenDry, 0, 20, 2);
        Arrays.fill(wet, 2);
        Arrays.fill(soon, 1, 60, 2);
        assertEquals("Rain starts in about 20 minutes", Forecast.nextHourText(dryThenWet, "Rain"));
        assertEquals("Snow stops in about 20 minutes", Forecast.nextHourText(wetThenDry, "Snow"));
        assertEquals("Rain for the next hour", Forecast.nextHourText(wet, "Rain"));
        assertEquals("Rain starts in about 1 minute", Forecast.nextHourText(soon, "Rain"));
        assertEquals("", Forecast.nextHourText(new double[0], "Rain"));
    }

    // Hours and days

    /** The service reports the rain between 17:00 and 19:00 at 18:00 and 19:00. */
    @Test public void hourlyRainBeginsOnTheRightHour() throws Exception {
        JSONObject r = reply();
        for (int i = 18; i <= 19; i++) { set(r, "precipitation", i, 2); set(r, "precipitation_probability", i, 80); set(r, "weather_code", i, 61); }
        Forecast f = read(r, moment("00:00"));
        for (int i = 0; i < 24; i++) {
            boolean wet = i == 17 || i == 18;
            assertEquals(wet ? 2 : 0, f.hours.get(i).precipitation, 0);
            assertEquals(wet ? 0.8 : 0.05, f.hours.get(i).chance, 1e-9);
            assertEquals(wet ? Condition.RAIN : Condition.CLEAR, f.hours.get(i).condition);
        }
        assertEquals(moment("17:00"), f.conditionEnds(moment("12:00")), 0);
        assertEquals(moment("19:00"), f.conditionEnds(moment("17:20")), 0);
    }

    @Test public void rainBeforeMidnightBelongsToTheEveningBefore() throws Exception {
        JSONObject r = reply();
        set(r, "precipitation", 24, 6);
        set(r, "precipitation_probability", 24, 90);
        Forecast f = read(r, moment("00:00"));
        assertEquals(6, f.days.get(0).precipitation, 0);
        assertEquals(0.9, f.days.get(0).chance, 1e-9);
        assertEquals(0, f.days.get(1).precipitation, 0);
    }

    @Test public void gustsAreNeverWeakerThanTheWind() throws Exception {
        JSONObject r = reply().put("current", new JSONObject().put("time", moment("14:00")).put("wind_speed_10m", 35));
        for (Forecast.Hour h : read(r, moment("14:00")).hours) assertTrue(h.windGust >= h.windSpeed);
    }

    // Sunrise and sunset

    @Test public void onceTheSunIsDownTheNextDayCounts() throws Exception {
        Forecast f = read(reply(), moment("12:00"));
        for (String time : new String[] {"03:00", "12:00", "17:59"}) assertEquals(f.days.get(0), f.reading(moment(time), false).sunDay());
        for (String time : new String[] {"18:00", "23:30"}) assertEquals(f.days.get(1), f.reading(moment(time), false).sunDay());
    }

    /** In June the sun sets in Reykjavik after midnight. */
    @Test public void sunsetAfterMidnightStillEndsTheDayBefore() throws Exception {
        double midnight = moment("2026-06-18T00:00", "Atlantic/Reykjavik");
        JSONObject r = reply("Atlantic/Reykjavik", midnight);
        r.getJSONObject("daily").put("sunrise", list(DAYS, midnight + 2 * 3600 + 55 * 60, 86_400)).put("sunset", list(DAYS, midnight + 24 * 3600 + 4 * 60, 86_400));
        for (Forecast.Day day : read(r, midnight).days) {
            assertTrue(day.isDaylight(day.start + 13 * 3600, false));
            assertFalse(day.isDaylight(day.start + 2 * 3600, false));
        }
    }

    @Test public void sunriseSurvivesClockChanges() throws Exception {
        for (String first : new String[] {"2026-03-27", "2026-10-23"}) {
            ZoneId zone = ZoneId.of("Europe/Berlin");
            ZonedDateTime start = LocalDateTime.parse(first + "T00:00").atZone(zone);
            JSONArray rise = new JSONArray(), set = new JSONArray();
            for (int i = 0; i < DAYS; i++) { rise.put(start.plusDays(i).withHour(7).toEpochSecond()); set.put(start.plusDays(i).withHour(17).toEpochSecond()); }
            JSONObject r = reply("Europe/Berlin", start.toEpochSecond());
            r.getJSONObject("daily").put("sunrise", rise).put("sunset", set);
            Forecast f = read(r, start.toEpochSecond());
            assertEquals(10, f.days.size());
            for (int i = 0; i < 10; i++) {
                assertEquals(start.plusDays(i).withHour(7).toInstant(), Instant.ofEpochSecond((long) f.days.get(i).sunrise));
                assertEquals(start.plusDays(i).withHour(17).toInstant(), Instant.ofEpochSecond((long) f.days.get(i).sunset));
            }
        }
    }

    @Test public void withoutSunriseTheUVIndexDecides() throws Exception {
        for (Object missing : new Object[] {JSONObject.NULL, 0}) {
            JSONObject r = reply();
            JSONArray none = new JSONArray();
            for (int i = 0; i < DAYS; i++) none.put(missing);
            r.getJSONObject("daily").put("sunrise", none).put("sunset", none);
            Forecast.Day day = read(r, moment("00:00")).days.get(0);
            assertEquals(0, day.sunrise, 0);
            assertTrue(day.isDaylight(moment("12:00"), true));
            assertFalse(day.isDaylight(moment("12:00"), false));
        }
    }

    /** The service reports polar summer as midnight to midnight, and polar winter as the same midnight twice. */
    @Test public void polarSummerAndWinter() throws Exception {
        for (boolean summer : new boolean[] {true, false}) {
            JSONObject r = reply();
            r.getJSONObject("daily").put("sunrise", list(DAYS, moment("00:00"), 86_400)).put("sunset", list(DAYS, moment("00:00") + (summer ? 86_400 : 0), 86_400));
            for (Forecast.Day day : read(r, moment("00:00")).days) {
                assertEquals(0, day.sunrise, 0);
                assertEquals(0, day.sunset, 0);
                for (int hour = 0; hour < 24; hour++) assertEquals(summer, day.isDaylight(day.start + hour * 3600, !summer));
            }
        }
    }
}
