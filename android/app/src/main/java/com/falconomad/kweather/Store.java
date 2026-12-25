package com.falconomad.kweather;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/** What the phone remembers: places, settings and the last weather. App and widgets share it. */
final class Store {
    private static final String CURRENT = "current", SAVED = "saved", UNIT = "fahrenheit";
    static final String SOUND = "sound", SOUND_IN_SILENCE = "soundInSilentMode";
    private final SharedPreferences prefs;
    private final File folder;

    Store(Context context) {
        Context app = context.getApplicationContext();
        prefs = app.getSharedPreferences("weather", Context.MODE_PRIVATE);
        folder = new File(app.getNoBackupFilesDir(), "weather");
    }

    boolean flag(String name, boolean otherwise) { return prefs.getBoolean(name, otherwise); }
    void set(String name, boolean value) { prefs.edit().putBoolean(name, value).apply(); }
    String text(String name) { return prefs.getString(name, null); }
    void set(String name, String value) { prefs.edit().putString(name, value).apply(); }
    long number(String name) { return prefs.getLong(name, 0); }
    void set(String name, long value) { prefs.edit().putLong(name, value).apply(); }
    void remove(String... names) { SharedPreferences.Editor e = prefs.edit(); for (String n : names) e.remove(n); e.apply(); }

    boolean fahrenheit() { return flag(UNIT, false); }
    void setFahrenheit(boolean on) { set(UNIT, on); }

    Place current() {
        try { String s = text(CURRENT); return s == null ? null : Place.from(new JSONObject(s)); } catch (JSONException e) { return null; }
    }
    void setCurrent(Place place) {
        try { set(CURRENT, place.json().toString()); } catch (JSONException ignored) { }
    }

    List<Place> saved() {
        List<Place> list = new ArrayList<>();
        try {
            String s = text(SAVED);
            JSONArray a = s == null ? new JSONArray() : new JSONArray(s);
            for (int i = 0; i < a.length(); i++) list.add(Place.from(a.getJSONObject(i)));
        } catch (JSONException ignored) { }
        return list;
    }
    void setSaved(List<Place> places) {
        JSONArray a = new JSONArray();
        try { for (Place p : places) a.put(p.json()); } catch (JSONException ignored) { }
        set(SAVED, a.toString());
    }

    /** My location first, then the saved places. */
    List<Place> places() {
        List<Place> list = saved();
        Place here = current();
        if (here != null) list.add(0, here);
        return list;
    }

    private File file(Place p) { return new File(folder, String.format(Locale.US, "%.2f_%.2f.json", p.latitude, p.longitude)); }

    /** The stored forecast, if it is younger than `age` seconds. */
    Forecast stored(Place place, double age) {
        File file = file(place);
        double date = file.lastModified() / 1000.0, now = System.currentTimeMillis() / 1000.0;
        if (date == 0 || now - date >= age) return null;
        try (FileInputStream in = new FileInputStream(file)) {
            byte[] all = new byte[(int) file.length()];
            int at = 0;
            for (int n; at < all.length && (n = in.read(all, at, all.length - at)) > 0; ) at += n;
            Forecast f = OpenMeteo.read(new String(all, 0, at, StandardCharsets.UTF_8), now);
            f.fetched = date;
            return f;
        } catch (IOException | JSONException e) {
            return null;
        }
    }

    /** Asks for fresh weather and keeps it. Not on the main thread. */
    Forecast load(Place place) throws IOException, JSONException {
        String text = OpenMeteo.load(place.latitude, place.longitude);
        Forecast forecast = OpenMeteo.read(text, System.currentTimeMillis() / 1000.0);
        if (!folder.isDirectory() && !folder.mkdirs() && !folder.isDirectory()) return forecast;
        // Written beside it and then renamed, so that nobody ever reads half a file.
        File file = file(place), fresh = new File(folder, file.getName() + "." + Thread.currentThread().getId());
        try (FileOutputStream out = new FileOutputStream(fresh)) { out.write(text.getBytes(StandardCharsets.UTF_8)); }
        if (!fresh.renameTo(file)) fresh.delete();
        File[] files = folder.listFiles();
        // Places nobody has looked at for a week don't need to stay on the phone.
        if (files != null) for (File f : files) if (System.currentTimeMillis() - f.lastModified() > 604_800_000L) f.delete();
        return forecast;
    }
}
