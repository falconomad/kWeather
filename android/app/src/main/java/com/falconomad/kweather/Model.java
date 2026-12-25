package com.falconomad.kweather;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** What the app knows and what is on screen. Only used on the main thread. */
final class Model {
    enum Location { UNKNOWN, SEARCHING, FOUND, DENIED, FAILED }

    private static Model shared;
    /** One for the whole app, so that it survives when the phone folds or turns. */
    static Model get(Context context) {
        if (shared == null) shared = new Model(context.getApplicationContext());
        return shared;
    }

    final Store store;
    private final Context context;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService radio = Executors.newFixedThreadPool(2);
    private final Map<String, Forecast> forecasts = new HashMap<>();
    private final Set<String> loading = new HashSet<>(), failed = new HashSet<>();

    // Places
    private Place current, visiting;
    private final List<Place> saved;
    private String selected = "current";
    List<Place> places = new ArrayList<>();
    Place place;
    Location location = Location.UNKNOWN;
    double lastFix;

    // What is on screen
    Metric metric = Metric.WEATHER;
    double now = seconds();
    /** 0 means now. */
    private double picked;
    boolean isPlaying;
    boolean fahrenheit;
    Reading reading;
    /** Called after every change. */
    Runnable onChange;

    static double seconds() { return System.currentTimeMillis() / 1000.0; }

    private Model(Context context) {
        this.context = context;
        store = new Store(context);
        current = store.current();
        saved = store.saved();
        fahrenheit = store.fahrenheit();
        arrange();
    }

    private void changed() { if (onChange != null) onChange.run(); }

    double date() { return picked == 0 ? now : picked; }
    boolean isNow() { return picked == 0; }
    Forecast forecast() { return place == null ? null : forecasts.get(place.id); }
    Reading readingFor(Place p) { Forecast f = forecasts.get(p.id); return f == null ? null : f.reading(now, fahrenheit); }
    boolean hasFailed() { return place != null && failed.contains(place.id); }

    private void arrange() {
        List<Place> list = new ArrayList<>(saved);
        if (current != null) list.add(0, current);
        if (visiting != null) {
            boolean isKnown = false;
            for (Place p : list) if (p.id.equals(visiting.id)) isKnown = true;
            if (!isKnown) list.add(visiting);
        }
        places = list;
        place = list.isEmpty() ? null : list.get(0);
        for (Place p : list) if (p.id.equals(selected)) place = p;
        read();
    }

    private void read() { Forecast f = forecast(); reading = f == null ? null : f.reading(date(), fahrenheit); }

    /** 0...24 within the shown day. */
    double hourOfDay() { return reading == null ? 0 : Math.min(24, Math.max(0, (date() - reading.day.start) / 3600)); }

    // Actions

    /** Called when the app comes to the front, and every minute while it is there. */
    void tick() {
        now = seconds();
        read();
        refresh();
        changed();
    }

    void refresh() {
        for (Place p : places) {
            if (loading.contains(p.id)) continue;
            boolean isShown = place != null && p.id.equals(place.id);
            if (forecasts.get(p.id) == null && isShown) {
                // First what the phone still knows, so that there is weather at once.
                Forecast known = store.stored(p, 21_600);
                if (known != null) forecasts.put(p.id, known);
            }
            Forecast f = forecasts.get(p.id);
            // The place on screen is kept fresh. The others only need to be right when they are opened.
            if (f != null && now - f.fetched < (isShown ? 900 : 3600)) continue;
            load(p);
        }
        read();
    }

    private void load(Place p) {
        loading.add(p.id);
        boolean isUnknown = forecasts.get(p.id) == null;
        radio.execute(() -> {
            // Another place may still be known from an hour ago or from a widget. Reading that doesn't hold up the screen.
            Forecast known = isUnknown ? store.stored(p, 3600) : null, f = known;
            if (f == null) try { f = store.load(p); } catch (Exception ignored) { }
            Forecast fresh = f;
            main.post(() -> {
                loading.remove(p.id);
                // The phone may have found itself in another town while the weather was on its way. Then that weather belongs to the old one.
                if (hasMoved(p)) { refresh(); changed(); return; }
                if (fresh == null) failed.add(p.id);
                else {
                    failed.remove(p.id);
                    forecasts.put(p.id, fresh);
                    // The widgets show the same weather as the app.
                    if (known == null) Widgets.refreshSoon(context);
                }
                read();
                changed();
            });
        });
    }

    private boolean hasMoved(Place p) {
        for (Place known : places) if (known.id.equals(p.id)) return !known.isNear(p);
        return false;
    }

    void retry() { failed.clear(); refresh(); changed(); }

    void located(Place fix) {
        Place found = fix.namedLike(current);
        lastFix = seconds();
        location = Location.FOUND;
        if (current != null) {
            double moved = Math.abs(current.latitude - found.latitude) + Math.abs(current.longitude - found.longitude);
            // Every fix differs by a few metres. Within about a kilometre it is still the same place.
            if (current.name.equals(found.name) && moved < 0.015) { refresh(); changed(); return; }
            // A move of more than about 3 km needs a new forecast.
            if (!found.isNear(current)) forecasts.remove("current");
        }
        current = found;
        store.setCurrent(found);
        arrange();
        refresh();
        Widgets.refreshSoon(context);
        changed();
    }

    void locationFailed(boolean denied) {
        location = denied ? Location.DENIED : current == null ? Location.FAILED : Location.FOUND;
        changed();
    }

    void setMetric(Metric m) { metric = m; changed(); }

    void setFahrenheit(boolean on) {
        fahrenheit = on;
        store.setFahrenheit(on);
        read();
        Widgets.refreshSoon(context);
        changed();
    }

    void open(Place p) {
        isPlaying = false;
        boolean isKnown = false;
        for (Place q : places) if (q.id.equals(p.id)) isKnown = true;
        if (!isKnown) visiting = p;
        selected = p.id;
        picked = 0;
        arrange();
        refresh();
        changed();
    }

    /** From a widget. */
    void open(String id, String metricName) {
        for (Place p : places) if (p.id.equals(id)) { open(p); break; }
        if (metricName != null) try { setMetric(Metric.valueOf(metricName)); } catch (IllegalArgumentException ignored) { }
    }

    void step(int by) {
        int i = places.indexOf(place);
        if (places.size() > 1 && i >= 0) open(places.get((i + by + places.size()) % places.size()));
    }

    boolean isSaved(Place p) { for (Place q : saved) if (q.id.equals(p.id)) return true; return false; }

    void toggleSaved(Place p) {
        if (isSaved(p)) saved.removeIf(q -> q.id.equals(p.id)); else saved.add(p);
        store.setSaved(saved);
        arrange();
        refresh();
        Widgets.refreshSoon(context);
        changed();
    }

    void scrub(double hour) {
        if (reading == null) return;
        isPlaying = false;
        picked = Math.min(reading.forecast.lastQuarter(reading.day), reading.day.start + Math.max(0, hour) * 3600);
        read();
        changed();
    }

    void show(Forecast.Day day) {
        Forecast f = forecast();
        if (f == null) return;
        isPlaying = false;
        picked = day.start == f.days.get(f.dayIndex(now)).start ? 0 : day.start + 13 * 3600;
        read();
        changed();
    }

    void backToNow() { isPlaying = false; picked = 0; read(); changed(); }

    /** Plays the shown day like a timelapse. */
    void togglePlay() {
        if (isPlaying) { stop(); return; }
        if (reading == null) return;
        picked = hourOfDay() > 22 ? reading.day.start : date();
        isPlaying = true;
        read();
        changed();
    }

    void stop() { if (isPlaying) { isPlaying = false; changed(); } }

    /** Called for every picture of the screen while the day plays. */
    void playOn(double dt) {
        if (!isPlaying || reading == null) return;
        double end = reading.forecast.lastQuarter(reading.day);
        picked = Math.min(end, picked + Math.min(dt, 0.1) * 2.1 * 3600);
        if (picked >= end) isPlaying = false;
        read();
        changed();
    }
}
