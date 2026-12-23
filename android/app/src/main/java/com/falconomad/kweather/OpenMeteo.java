package com.falconomad.kweather;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TreeMap;

/**
 * Where the weather comes from. Free for apps without advertising and subscriptions, and it has to be named in the app.
 * To change to WeatherKit, only this class has to be replaced: everything else knows nothing but Forecast.
 */
final class OpenMeteo {
    private OpenMeteo() {}

    /** The answer as text, so that it can be kept as it is. Never call this on the main thread. */
    static String load(double latitude, double longitude) throws IOException {
        // Two decimals is about a kilometre: enough for a forecast, and kinder to privacy.
        return get(String.format(Locale.US, "https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f"
                + "&hourly=temperature_2m,apparent_temperature,dew_point_2m,relative_humidity_2m,precipitation,precipitation_probability,cloud_cover,visibility,"
                + "pressure_msl,wind_speed_10m,wind_gusts_10m,wind_direction_10m,uv_index,weather_code"
                + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,cloud_cover,pressure_msl,wind_speed_10m,wind_gusts_10m,wind_direction_10m,weather_code"
                + "&daily=sunrise,sunset&minutely_15=precipitation&timezone=auto&timeformat=unixtime&forecast_days=11", latitude, longitude));
    }

    /** Places by name, for the search. */
    static List<Place> search(String text) throws IOException, JSONException {
        List<Place> found = new ArrayList<>();
        JSONArray list = new JSONObject(get("https://geocoding-api.open-meteo.com/v1/search?count=10&language=en&name=" + URLEncoder.encode(text, "UTF-8"))).optJSONArray("results");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject o = list.getJSONObject(i);
            String region = o.optString("admin1", ""), country = o.optString("country", ""), name = o.getString("name");
            String detail = region.isEmpty() || region.equals(name) ? country : country.isEmpty() ? region : region + ", " + country;
            Place place = new Place(name, detail, o.getDouble("latitude"), o.getDouble("longitude"), false);
            boolean isNew = true;
            for (Place p : found) if (p.id.equals(place.id)) { isNew = false; break; }
            if (isNew) found.add(place);
        }
        return found;
    }

    private static String get(String address) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(address).openConnection();
        c.setConnectTimeout(10_000);
        c.setReadTimeout(12_000);
        try {
            if (c.getResponseCode() != 200) throw new IOException("Answer " + c.getResponseCode());
            ByteArrayOutputStream all = new ByteArrayOutputStream();
            try (InputStream in = c.getInputStream()) {
                byte[] part = new byte[16_384];
                for (int n; (n = in.read(part)) > 0; ) all.write(part, 0, n);
            }
            return new String(all.toByteArray(), StandardCharsets.UTF_8);
        } finally {
            c.disconnect();
        }
    }

    /** A missing number repeats the last known one, so that one gap doesn't break the curve. */
    private static double[] filled(JSONObject from, String name, int count, double start) {
        JSONArray list = from.optJSONArray(name);
        double[] out = new double[count];
        double last = start;
        if (list != null) for (int i = 0; i < list.length(); i++) if (!list.isNull(i)) { last = list.optDouble(i, start); break; }
        for (int i = 0; i < count; i++) {
            if (list != null && i < list.length() && !list.isNull(i)) last = list.optDouble(i, last);
            out[i] = last;
        }
        return out;
    }

    static Forecast read(String text, double now) throws JSONException {
        JSONObject r = new JSONObject(text), h = r.getJSONObject("hourly");
        JSONArray time = h.getJSONArray("time");
        int n = time.length();
        if (n < 2) throw new JSONException("No hours");
        Forecast f = new Forecast();
        try { f.zone = ZoneId.of(r.getString("timezone")); } catch (RuntimeException e) { f.zone = ZoneId.systemDefault(); }

        double[] temp = filled(h, "temperature_2m", n, 0), feels = filled(h, "apparent_temperature", n, 0), dew = filled(h, "dew_point_2m", n, 0);
        double[] humidity = filled(h, "relative_humidity_2m", n, 50), rain = filled(h, "precipitation", n, 0), chance = filled(h, "precipitation_probability", n, 0);
        double[] cloud = filled(h, "cloud_cover", n, 0), sight = filled(h, "visibility", n, 20_000), pressure = filled(h, "pressure_msl", n, 1013);
        double[] wind = filled(h, "wind_speed_10m", n, 0), gust = filled(h, "wind_gusts_10m", n, 0), way = filled(h, "wind_direction_10m", n, 0);
        double[] uv = filled(h, "uv_index", n, 0), code = filled(h, "weather_code", n, 0);
        for (int i = 0; i < n; i++) {
            Forecast.Hour o = new Forecast.Hour();
            o.date = time.getDouble(i);
            o.temperature = temp[i];
            o.feelsLike = feels[i];
            o.dewPoint = dew[i];
            o.humidity = humidity[i] / 100;
            o.precipitation = rain[i];
            o.chance = chance[i] / 100;
            o.cloudCover = cloud[i] / 100;
            o.visibility = sight[i] / 1000;
            o.pressure = pressure[i];
            o.windSpeed = wind[i];
            o.windGust = Math.max(gust[i], wind[i]);
            o.windDirection = way[i];
            o.uvIndex = uv[i];
            o.condition = condition((int) code[i], wind[i]);
            f.hours.add(o);
        }
        JSONObject current = r.optJSONObject("current");
        if (current != null) adjust(f.hours, current);

        // Days as people there count them.
        JSONObject daily = r.optJSONObject("daily");
        Map<LocalDate, List<Forecast.Hour>> groups = new TreeMap<>();
        for (Forecast.Hour o : f.hours) {
            LocalDate d = Instant.ofEpochSecond((long) o.date).atZone(f.zone).toLocalDate();
            List<Forecast.Hour> list = groups.get(d);
            if (list == null) groups.put(d, list = new ArrayList<>());
            list.add(o);
        }
        for (Map.Entry<LocalDate, List<Forecast.Hour>> g : groups.entrySet()) {
            if (f.days.size() == 10) break;
            Forecast.Day d = new Forecast.Day();
            d.start = g.getKey().atStartOfDay(f.zone).toEpochSecond();
            d.low = Double.MAX_VALUE;
            d.high = -Double.MAX_VALUE;
            for (Forecast.Hour o : g.getValue()) {
                d.low = Math.min(d.low, o.temperature);
                d.high = Math.max(d.high, o.temperature);
                d.chance = Math.max(d.chance, o.chance);
                d.precipitation += o.precipitation;
                d.maxUV = Math.max(d.maxUV, o.uvIndex);
            }
            d.condition = typical(g.getValue(), f.zone);
            d.sunrise = sun(daily, "sunrise", g.getKey(), f.zone);
            d.sunset = sun(daily, "sunset", g.getKey(), f.zone);
            f.days.add(d);
        }
        f.nextHour = minutes(r.optJSONObject("minutely_15"), now);
        f.nextHourStart = now;
        f.fetched = now;
        f.sourceName = "Open-Meteo.com";
        f.sourceURL = "https://open-meteo.com/";
        return f;
    }

    private static double sun(JSONObject daily, String name, LocalDate day, ZoneId zone) {
        JSONArray list = daily == null ? null : daily.optJSONArray(name);
        for (int i = 0; list != null && i < list.length(); i++) {
            double at = list.optDouble(i, 0);
            if (at > 0 && Instant.ofEpochSecond((long) at).atZone(zone).toLocalDate().equals(day)) return at;
        }
        return 0;
    }

    /** Moves the two hours around the present, so that the curve runs through what is measured now. */
    private static void adjust(List<Forecast.Hour> hours, JSONObject c) {
        double position = (c.optDouble("time", 0) - hours.get(0).date) / 3600;
        int i = (int) position;
        if (position < 0 || i + 1 >= hours.size()) return;
        Forecast.Hour a = hours.get(i), b = hours.get(i + 1), guess = a.blended(b, position - i);
        double d = c.optDouble("temperature_2m", guess.temperature) - guess.temperature;
        a.temperature += d; b.temperature += d;
        d = c.optDouble("apparent_temperature", guess.feelsLike) - guess.feelsLike;
        a.feelsLike += d; b.feelsLike += d;
        d = c.optDouble("relative_humidity_2m", guess.humidity * 100) / 100 - guess.humidity;
        a.humidity = share(a.humidity + d); b.humidity = share(b.humidity + d);
        d = c.optDouble("cloud_cover", guess.cloudCover * 100) / 100 - guess.cloudCover;
        a.cloudCover = share(a.cloudCover + d); b.cloudCover = share(b.cloudCover + d);
        d = c.optDouble("pressure_msl", guess.pressure) - guess.pressure;
        a.pressure += d; b.pressure += d;
        d = c.optDouble("wind_speed_10m", guess.windSpeed) - guess.windSpeed;
        a.windSpeed = Math.max(0, a.windSpeed + d); b.windSpeed = Math.max(0, b.windSpeed + d);
        d = c.optDouble("wind_gusts_10m", guess.windGust) - guess.windGust;
        a.windGust = Math.max(a.windSpeed, a.windGust + d); b.windGust = Math.max(b.windSpeed, b.windGust + d);
        a.windDirection = c.optDouble("wind_direction_10m", a.windDirection);
        if (c.has("weather_code") && !c.isNull("weather_code")) a.condition = condition(c.optInt("weather_code", 3), c.optDouble("wind_speed_10m", a.windSpeed));
    }

    private static double share(double v) { return Math.min(1, Math.max(0, v)); }

    static Condition condition(int code, double wind) {
        Condition base = Condition.CLOUDY;
        if (code == 0 || code == 1) base = Condition.CLEAR;
        else if (code == 2) base = Condition.PARTLY;
        else if (code == 45 || code == 48) return Condition.FOG;
        else if ((code >= 71 && code <= 77) || code == 85 || code == 86) return Condition.SNOW;
        else if (code >= 95 && code <= 99) return Condition.STORM;
        else if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return Condition.RAIN;
        return wind >= 40 ? Condition.WIND : base;
    }

    /** The daytime condition that matters most: wet hours count for more than dry ones. */
    private static Condition typical(List<Forecast.Hour> list, ZoneId zone) {
        Map<Condition, Double> score = new EnumMap<>(Condition.class);
        for (int round = 0; round < 2 && score.isEmpty(); round++) {
            for (Forecast.Hour o : list) {
                int hour = Instant.ofEpochSecond((long) o.date).atZone(zone).getHour();
                if (round == 1 || (hour >= 7 && hour < 21)) score.merge(o.condition, o.precipitation > 0.1 ? 2.5 : 1.0, Double::sum);
            }
        }
        Condition best = Condition.CLOUDY;
        double most = 0;
        for (Map.Entry<Condition, Double> e : score.entrySet()) if (e.getValue() > most) { most = e.getValue(); best = e.getKey(); }
        return best;
    }

    /** Quarter-hour totals turned into a smooth line with one value a minute. */
    private static double[] minutes(JSONObject q, double now) {
        JSONArray time = q == null ? null : q.optJSONArray("time"), rain = q == null ? null : q.optJSONArray("precipitation");
        if (time == null || rain == null || time.length() < 2) return new double[0];
        double[] out = new double[60];
        for (int m = 0; m < 60; m++) {
            double x = (now + m * 60 - time.optDouble(0, 0)) / 900 - 0.5;
            int i = (int) Math.floor(x);
            double a = i >= 0 && i < rain.length() ? rain.optDouble(i, 0) * 4 : 0, b = i + 1 >= 0 && i + 1 < rain.length() ? rain.optDouble(i + 1, 0) * 4 : 0;
            out[m] = (Double.isNaN(a) ? 0 : a) + ((Double.isNaN(b) ? 0 : b) - (Double.isNaN(a) ? 0 : a)) * (x - i);
        }
        return out;
    }
}
