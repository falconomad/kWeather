package com.falconomad.kweather;

import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/** One moment at one place: everything a screen or a widget needs. */
final class Reading {
    final Forecast.Hour hour;
    final Forecast.Day day;
    final boolean isDay, fahrenheit;
    final Forecast forecast;
    final Sky sky;

    /** Whether the phone shows 24 hours. Set once from the system settings. */
    static boolean is24Hours = true;

    Reading(Forecast.Hour hour, Forecast.Day day, boolean isDay, Forecast forecast, boolean fahrenheit) {
        this.hour = hour;
        this.day = day;
        this.isDay = isDay;
        this.forecast = forecast;
        this.fahrenheit = fahrenheit;
        sky = Sky.at(hour, day, isDay);
    }

    /** From here on the sun is angry. */
    boolean isHot() { return isDay && (hour.temperature >= 32 || hour.uvIndex >= 8); }

    static String degrees(double celsius, boolean fahrenheit) {
        int v = (int) Math.round(fahrenheit ? celsius * 1.8 + 32 : celsius);
        return (v < 0 ? "−" : "") + Math.abs(v) + "°";
    }
    String degrees(double celsius) { return degrees(celsius, fahrenheit); }

    private String format(double date, String pattern) {
        return DateTimeFormatter.ofPattern(pattern, Locale.ENGLISH).withZone(forecast.zone).format(Instant.ofEpochSecond((long) date));
    }
    String time(double date) { return format(date, is24Hours ? "HH:mm" : "h:mm a"); }
    String clockLabel(double date) { return format(date, is24Hours ? "HH" : "h a"); }
    String weekday(double date) { return format(date, "EEEE"); }
    String shortWeekday(double date) { return format(date, "EEE"); }

    /** The day whose sunrise and sunset matter: the shown one, and once the sun is down the next one. */
    Forecast.Day sunDay() {
        if (day.sunset != 0 && day.sunset <= hour.date) for (Forecast.Day d : forecast.days) if (d.start > day.start) return d;
        return day;
    }

    /** The hours from now on, for curves and bars. */
    List<Forecast.Hour> ahead(int count) {
        List<Forecast.Hour> list = new ArrayList<>();
        for (int i = 0; i < count; i++) list.add(forecast.hour(hour.date + i * 3600.0));
        return list;
    }

    /** The next hours on the hour. At 16:29 the first is 17:00. */
    List<Forecast.Hour> nextFullHours(int count) {
        List<Forecast.Hour> list = new ArrayList<>();
        for (Forecast.Hour h : forecast.hours) if (h.date > hour.date && list.size() < count) list.add(h);
        return list;
    }

    /** How the shown day goes: morning, noon, afternoon and evening. */
    List<Forecast.Hour> throughTheDay() {
        List<Forecast.Hour> list = new ArrayList<>();
        for (int h = 9; h <= 18; h += 3) list.add(forecast.hour(day.start + h * 3600.0));
        return list;
    }

    boolean isDaylight(Forecast.Hour h) { return forecast.days.get(forecast.dayIndex(h.date)).isDaylight(h.date, h.uvIndex > 0); }

    /** What is known of the next hour from now on, one value a minute. */
    double[] coming(double now) {
        int gone = Math.max(0, (int) ((now - forecast.nextHourStart) / 60));
        if (gone >= forecast.nextHour.length) return new double[0];
        double[] rest = new double[forecast.nextHour.length - gone];
        System.arraycopy(forecast.nextHour, gone, rest, 0, rest.length);
        return rest;
    }

    ObjectInput object(Metric metric) {
        ObjectInput o = new ObjectInput();
        o.form = metric.form(this);
        o.sky = sky;
        o.windSpeed = hour.windSpeed;
        o.cloudCover = hour.cloudCover;
        o.wetness = metric == Metric.RAIN ? Math.min(1, hour.precipitation / 4) : Math.min(1, 0.35 + hour.precipitation / 6);
        o.humidity = hour.humidity;
        o.isHot = isHot();
        o.icy = hour.condition == Condition.SNOW || hour.temperature < -2;
        o.pressure = hour.pressure;
        o.moonPhase = Moon.phase(hour.date);
        return o;
    }

    /** When it gets wet or dry: a word or two, and a line below. */
    static final class Umbrella {
        final String big, small;
        final boolean isWet, isSnow;
        Umbrella(String big, String small, boolean isWet, boolean isSnow) { this.big = big; this.small = small; this.isWet = isWet; this.isSnow = isSnow; }
    }

    private static String word(boolean isSnow) { return isSnow ? "Snow" : "Rain"; }

    /**
     * A widget may stay as it is for half an hour or longer. "12 min" would soon be wrong, a time of day stays right.
     * The forecast changes on the quarter hour, so a minute more or less is only rounding.
     */
    private String clock(int minute) {
        int gone = Math.max(0, (int) ((hour.date - forecast.nextHourStart) / 60));
        return time(Math.round((forecast.nextHourStart + (gone + minute) * 60) / 300) * 300.0);
    }

    Umbrella umbrella() {
        boolean isSnow = hour.fallsAsSnow();
        double[] minutes = coming(hour.date);
        boolean wet = (minutes.length > 0 ? minutes[0] : hour.precipitation) > 0.1;
        if (wet) {
            String stops = word(isSnow) + " stops";
            for (int i = 0; i < minutes.length; i++) if (minutes[i] <= 0.1) return new Umbrella(clock(i), stops, true, isSnow);
            for (Forecast.Hour h : forecast.hours) if (h.date > hour.date && h.precipitation <= 0.1) return new Umbrella(time(h.date), stops, true, isSnow);
            return new Umbrella(word(isSnow), "All day", true, isSnow);
        }
        for (int i = 1; i < minutes.length; i++) if (minutes[i] > 0.1) {
            boolean willSnow = forecast.hour(hour.date + i * 60).fallsAsSnow();
            return new Umbrella(clock(i), word(willSnow) + " starts", true, willSnow);
        }
        for (Forecast.Hour h : forecast.hours)
            if (h.date > hour.date && h.date < hour.date + 86_400 && h.precipitation > 0.1 && h.chance >= 0.3)
                return new Umbrella(time(h.date), word(h.fallsAsSnow()) + " starts", false, h.fallsAsSnow());
        return new Umbrella("Dry", "For 24 hours", false, false);
    }
}
