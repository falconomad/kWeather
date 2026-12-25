package com.falconomad.kweather;

import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;

/** All times are seconds since 1970. */
final class Forecast {
    static final class Hour {
        double date;
        double temperature, feelsLike, dewPoint;            // °C
        double humidity, chance, cloudCover;                // 0...1
        double precipitation;                               // mm per hour
        double visibility;                                  // km
        double pressure;                                    // hPa
        double windSpeed, windGust;                         // km/h
        double windDirection;                               // degrees, where the wind comes from
        double uvIndex;
        Condition condition = Condition.CLOUDY;

        /** What falls, or would fall. The condition knows it best. Without rain or snow in it, the temperature decides. */
        boolean fallsAsSnow() {
            if (condition == Condition.SNOW) return true;
            return condition != Condition.RAIN && condition != Condition.STORM && temperature <= 1;
        }

        /** Numbers glide between hours. The condition changes on the hour. */
        Hour blended(Hour n, double t) {
            Hour h = new Hour();
            h.date = date + (n.date - date) * t;
            h.temperature = temperature + (n.temperature - temperature) * t;
            h.feelsLike = feelsLike + (n.feelsLike - feelsLike) * t;
            h.dewPoint = dewPoint + (n.dewPoint - dewPoint) * t;
            h.humidity = humidity + (n.humidity - humidity) * t;
            h.chance = chance + (n.chance - chance) * t;
            h.cloudCover = cloudCover + (n.cloudCover - cloudCover) * t;
            h.precipitation = precipitation + (n.precipitation - precipitation) * t;
            h.visibility = visibility + (n.visibility - visibility) * t;
            h.pressure = pressure + (n.pressure - pressure) * t;
            h.windSpeed = windSpeed + (n.windSpeed - windSpeed) * t;
            h.windGust = windGust + (n.windGust - windGust) * t;
            h.windDirection = windDirection;
            h.uvIndex = uvIndex + (n.uvIndex - uvIndex) * t;
            h.condition = condition;
            return h;
        }
    }

    static final class Day {
        double start, low, high, chance, precipitation, maxUV;
        Condition condition = Condition.CLOUDY;
        /** 0 if there is none, as in polar summer and winter. */
        double sunrise, sunset;
        /** Without a sunrise: true in polar summer, false in polar winter, null if unknown. */
        Boolean sunStaysUp;

        boolean isDaylight(double date, boolean otherwise) {
            if (sunrise == 0 || sunset == 0) return sunStaysUp != null ? sunStaysUp : otherwise;
            return date >= sunrise && date < sunset;
        }
    }

    ZoneId zone = ZoneId.systemDefault();
    List<Hour> hours = new ArrayList<>();
    List<Day> days = new ArrayList<>();
    /** Rain or snow in mm per hour for the 60 minutes after `nextHourStart`. Empty if unknown. */
    double[] nextHour = new double[0];
    double nextHourStart;
    double fetched;
    String sourceName = "", sourceURL = "";

    Hour hour(double date) {
        if (hours.isEmpty()) return null;
        Hour first = hours.get(0), last = hours.get(hours.size() - 1);
        if (date <= first.date) return first;
        if (date >= last.date) return last;
        // Hours are evenly spaced, so jump straight to the right one.
        double position = (date - first.date) / 3600;
        int i = Math.min(Math.max((int) position, 0), hours.size() - 2);
        return hours.get(i).blended(hours.get(i + 1), position - i);
    }

    int dayIndex(double date) {
        for (int i = days.size() - 1; i >= 0; i--) if (days.get(i).start <= date) return i;
        return 0;
    }

    /** The last quarter hour of a day. On the night when the clocks go forward the day has only 23 hours. */
    double lastQuarter(Day day) {
        double end = day.start + 23.75 * 3600;
        for (Day d : days) if (d.start > day.start) return Math.min(end, d.start - 900);
        return end;
    }

    /** The word for what falls in the next hour, decided at the moment when it falls. */
    String nextHourWord(double[] v, double now) {
        int wait = 0;
        while (wait < v.length && v[wait] <= 0.1) wait++;
        Hour hour = hour(now + (wait < v.length ? wait : 0) * 60);
        return hour != null && hour.fallsAsSnow() ? "Snow" : "Rain";
    }

    /** When rain or snow starts or stops, from one value a minute. */
    static String nextHourText(double[] v, String word) {
        if (v.length == 0) return "";
        boolean isWet = v[0] > 0.1;
        for (int i = 1; i < v.length; i++)
            if (v[i] > 0.1 != isWet) return word + (isWet ? " stops" : " starts") + " in about " + i + (i == 1 ? " minute" : " minutes");
        // Without a connection less than an hour may be known. After that it may well go on.
        if (isWet && v.length < 45) return word + " for at least " + v.length + (v.length == 1 ? " minute" : " minutes");
        return word + " for the next hour";
    }

    /** When the current condition ends, if that is within the next 12 hours. Otherwise 0. */
    double conditionEnds(double date) {
        if (hours.isEmpty()) return 0;
        int i = (int) ((date - hours.get(0).date) / 3600);
        if (i < 0 || i >= hours.size()) return 0;
        Condition now = hours.get(i).condition;
        for (int k = i; k < Math.min(hours.size(), i + 13); k++) if (hours.get(k).condition != now) return hours.get(k).date;
        return 0;
    }

    /** A whole day in one picture: the light of the early afternoon, with the condition that the list of days shows too. */
    Reading readingOfDay(int i, boolean fahrenheit) {
        Day day = days.get(i);
        double date = day.start + 13 * 3600;
        Hour known = hour(date), hour = known.blended(known, 0);        // a copy
        hour.condition = day.condition;
        return new Reading(hour, day, day.isDaylight(date, hour.uvIndex > 0), this, fahrenheit);
    }

    Reading reading(double date, boolean fahrenheit) {
        Hour hour = hour(date);
        if (hour == null || days.isEmpty()) return null;
        Day day = days.get(dayIndex(date));
        return new Reading(hour, day, day.isDaylight(date, hour.uvIndex > 0), this, fahrenheit);
    }
}
