package com.falconomad.kweather;

import java.util.Locale;

/** Each measure changes the object, the big number, the text and the curve. */
enum Metric {
    WEATHER("Weather", null), RAIN("Rain", "mm/h"), WIND("Wind", "km/h"), UV("UV", null), HUMIDITY("Humidity", null),
    VISIBILITY("Visibility", "km"), PRESSURE("Pressure", "hPa"), SUN_MOON("Sun and moon", null);

    final String title, unit;
    Metric(String title, String unit) { this.title = title; this.unit = unit; }

    /** For narrow tabs. */
    String shortTitle() { return this == SUN_MOON ? "Sun" : title; }

    Form form(Reading r) {
        switch (this) {
            case WEATHER: return r.hour.condition.form(r.isDay);
            case RAIN: return r.hour.condition == Condition.SNOW ? Form.SNOWFLAKE : Form.RAIN;
            case WIND: return Form.PINWHEEL;
            case UV: return Form.SUN;
            case HUMIDITY: return Form.DROP;
            case VISIBILITY: return Form.FOG;
            case PRESSURE: return Form.DIAL;
            default: return Form.MOON;
        }
    }

    private static String whole(double v) { return Long.toString(Math.round(v)); }

    String value(Reading r) {
        Forecast.Hour h = r.hour;
        switch (this) {
            case WEATHER: return r.degrees(h.temperature);
            case RAIN: return h.precipitation < 0.05 ? "0" : String.format(Locale.US, "%.1f", h.precipitation);
            case WIND: return whole(h.windSpeed);
            case UV: return whole(h.uvIndex);
            case HUMIDITY: return whole(h.humidity * 100) + "%";
            case VISIBILITY: return h.visibility < 10 ? String.format(Locale.US, "%.1f", h.visibility) : whole(h.visibility);
            case PRESSURE: return whole(h.pressure);
            default: {
                double[] next = nextSunEvent(r);
                return next == null ? "–" : r.time(next[1]);
            }
        }
    }

    String headline(Reading r) {
        Forecast.Hour h = r.hour;
        switch (this) {
            case WEATHER: {
                String name = h.condition.title(r.isDay);
                double end = r.forecast.conditionEnds(h.date);
                return end == 0 ? name : name + " until " + r.time(end);
            }
            case RAIN:
                if (h.precipitation < 0.05) return "Dry";
                if (h.condition == Condition.SNOW) return "Snow";
                return h.precipitation > 5 ? "Heavy rain" : "Rain";
            case WIND: {
                String[] names = {"north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"};
                return "From the " + names[(int) (Math.round(h.windDirection / 45) % 8)];
            }
            case UV: {
                long uv = Math.round(h.uvIndex);
                return uv < 3 ? "Low" : uv < 6 ? "Moderate" : uv < 8 ? "High" : uv < 11 ? "Very high" : "Extreme";
            }
            case HUMIDITY: return h.humidity > 0.8 ? "Damp air" : h.humidity < 0.4 ? "Dry air" : "Comfortable";
            case VISIBILITY: return h.visibility < 1 ? "Very poor" : h.visibility < 5 ? "Poor" : h.visibility < 12 ? "Good" : "Very clear";
            case PRESSURE: {
                double change = r.forecast.hour(h.date + 3 * 3600).pressure - h.pressure;
                return change > 0.8 ? "Rising" : change < -0.8 ? "Falling" : "Steady";
            }
            default: {
                double[] next = nextSunEvent(r);
                return next == null ? "No sunrise or sunset" : next[0] == 0 ? "Sunrise" : "Sunset";
            }
        }
    }

    String detail(Reading r) {
        Forecast.Hour h = r.hour;
        Forecast.Day d = r.day;
        switch (this) {
            case WEATHER: return "Feels like " + r.degrees(h.feelsLike);
            case RAIN: return whole(h.chance * 100) + "% chance. " + whole(d.precipitation) + " mm over the day";
            case WIND: return "Gusts up to " + whole(h.windGust) + " km/h";
            case UV: return d.maxUV < 2.5 ? "Low all day" : "Peaks at " + whole(d.maxUV) + " today";
            case HUMIDITY: return "Dew point " + r.degrees(h.dewPoint);
            case VISIBILITY: return "Cloud cover " + whole(h.cloudCover * 100) + "%";
            case PRESSURE: return (h.pressure > 1013 ? "High" : "Low") + " pressure";
            default: {
                double phase = Moon.phase(h.date);
                return Moon.name(phase) + ", " + whole(Moon.illumination(phase) * 100) + "% lit";
            }
        }
    }

    /** The facts behind the playful line. */
    String facts(Reading r) {
        if (this == SUN_MOON || (this == RAIN && r.hour.precipitation < 0.05)) return detail(r);
        return headline(r) + ". " + detail(r);
    }

    /** The playful line. It changes every three hours, and differs from place to place. */
    String quip(Reading r) {
        long place = (long) ((r.day.sunrise != 0 ? r.day.sunrise : r.day.start) / 60) % 97;
        String topic = topic(r), line = topic == null ? null : Talk.line(topic, (long) (r.hour.date / 10_800) + place);
        return line == null ? headline(r) : line;
    }

    private String topic(Reading r) {
        Forecast.Hour h = r.hour;
        double t = h.temperature;
        switch (this) {
            case WEATHER:
                switch (h.condition) {
                    case CLEAR:
                        if (!r.isDay) return "clear night";
                        // The sun can also be angry about the UV index on a cool day. The words are about the warmth.
                        return "clear " + (t < 2 ? "freezing" : t < 11 ? "cold" : t < 20 ? "mild" : t < 28 ? "warm" : t < 32 ? "hot" : "scorching");
                    case PARTLY:
                        if (!r.isDay) return "partly night";
                        if (t >= 32) return "clear scorching";
                        return "partly " + (t < 11 ? "cold" : t < 20 ? "mild" : "warm");
                    case CLOUDY:
                        if (!r.isDay) return "cloudy night";
                        return "cloudy " + (t < 2 ? "freezing" : t < 11 ? "cold" : t < 20 ? "mild" : "warm");
                    case RAIN:
                        if (h.precipitation > 4) return "pouring";
                        if (!r.isDay) return "rain night";
                        return h.precipitation > 0.6 ? "rain" : "drizzle";
                    case STORM: return "storm";
                    case SNOW: return "snow";
                    case WIND: return "wind";
                    default: return "fog";
                }
            case RAIN:
                if (h.precipitation < 0.05) return "no rain";
                if (h.condition == Condition.SNOW) return "snow";
                return h.precipitation > 4 ? "pouring" : h.precipitation > 0.6 ? "rain" : "drizzle";
            case WIND: return h.windSpeed < 8 ? "calm" : h.windSpeed < 32 ? "breeze" : "wind";
            case UV: {
                if (!r.isDay) return "uv none";
                long uv = Math.round(h.uvIndex);
                return uv < 3 ? "uv low" : uv < 6 ? "uv mid" : "uv high";
            }
            case HUMIDITY: return h.humidity > 0.8 ? "damp" : h.humidity < 0.4 ? "dry" : "comfy";
            case VISIBILITY: return h.visibility < 5 ? "near" : "far";
            case PRESSURE: {
                String way = headline(r);
                return way.equals("Rising") ? "up" : way.equals("Falling") ? "down" : "steady";
            }
            // The number is a time here, so the line has to say what happens then.
            default: return null;
        }
    }

    /** What the sun does next: 0 for up and 1 for down, and when. Null in polar summer and winter. */
    private static double[] nextSunEvent(Reading r) {
        double now = r.hour.date;
        for (Forecast.Day day : r.forecast.days) {
            if (day.start < r.day.start) continue;
            if (day.sunrise > now) return new double[] {0, day.sunrise};
            if (day.sunset > now) return new double[] {1, day.sunset};
        }
        return null;
    }

    /** Height of the curve at a moment. */
    double level(Forecast.Hour h, Forecast.Day day) {
        switch (this) {
            case WEATHER: return h.temperature;
            case RAIN: return h.precipitation;
            case WIND: return h.windSpeed;
            case UV: return h.uvIndex;
            case HUMIDITY: return h.humidity;
            case VISIBILITY: return Math.min(h.visibility, 30);
            case PRESSURE: return h.pressure;
            default: {
                // A simple arc: zero at sunrise and sunset, one at midday.
                if (day.sunrise == 0 || day.sunset == 0) return 0;
                double length = day.sunset - day.sunrise, noon = day.sunrise + length / 2, half = Math.cos(Math.PI * length / 86_400);
                return (Math.cos(2 * Math.PI * (h.date - noon) / 86_400) - half) / Math.max(0.05, 1 - half);
            }
        }
    }

    /** Bottom and top of the curve, padded so that a flat day looks flat. */
    double[] range(double[] values) {
        double low = Double.MAX_VALUE, high = -Double.MAX_VALUE, least;
        for (double v : values) { low = Math.min(low, v); high = Math.max(high, v); }
        if (values.length == 0) { low = 0; high = 1; }
        boolean fromZero = false;
        switch (this) {
            case HUMIDITY: return new double[] {0, 1};
            case VISIBILITY: return new double[] {0, 30};
            case RAIN: case UV: fromZero = true; least = 4; break;
            case WIND: fromZero = true; least = 30; break;
            case PRESSURE: least = 14; break;
            case SUN_MOON: least = 1; break;
            default: least = 5;
        }
        if (fromZero) low = 0;
        if (high - low < least) {
            if (fromZero) high = least;
            else { double middle = (high + low) / 2; low = middle - least / 2; high = middle + least / 2; }
        }
        return new double[] {low, high};
    }
}
