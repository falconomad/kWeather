package com.falconomad.kweather;

import android.animation.ValueAnimator;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobScheduler;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.util.SizeF;
import android.view.View;
import android.widget.RemoteViews;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** The widgets on the home screen. Each kind answers one question. */
final class Widgets {
    private Widgets() {}

    // One class for each kind, because Android lists them by class.
    static abstract class Base extends AppWidgetProvider {
        @Override public void onUpdate(Context c, AppWidgetManager m, int[] ids) { work(c, goAsync(), ids); }
        @Override public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle options) { work(c, goAsync(), new int[] {id}); }
        @Override public void onEnabled(Context c) { plan(c); }
        @Override public void onDeleted(Context c, int[] ids) {
            Store s = new Store(c);
            for (int id : ids) s.remove(key(id, PLACE), key(id, MEASURE), key(id, TOMORROW), key(id, STILL));
            if (all(c).isEmpty()) ((JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE)).cancelAll();
        }
    }

    private static final Class<?>[] KINDS = {NowWidget.class, HoursWidget.class, RainWidget.class, MeasureWidget.class, PairWidget.class};
    static final String PLACE = "place", MEASURE = "measure", TOMORROW = "tomorrow", STILL = "still";
    private static final int JOB = 1, SOON = 2;
    static final int REDRAW = 3;
    private static final String PAINTED = "widgetsPainted";
    // One after the other: painting several at once would need several times the memory.
    private static final ExecutorService WORK = Executors.newSingleThreadExecutor();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());

    static String key(int id, String what) { return "widget" + id + "." + what; }

    static WidgetArt.Kind kind(Context c, int id) {
        android.appwidget.AppWidgetProviderInfo info = AppWidgetManager.getInstance(c).getAppWidgetInfo(id);
        String name = info == null ? "" : info.provider.getClassName();
        for (int i = 0; i < KINDS.length; i++) if (KINDS[i].getName().equals(name)) return WidgetArt.Kind.values()[i];
        return WidgetArt.Kind.NOW;
    }

    private static List<Integer> all(Context c) {
        List<Integer> list = new ArrayList<>();
        for (Class<?> k : KINDS) for (int id : AppWidgetManager.getInstance(c).getAppWidgetIds(new ComponentName(c, k))) list.add(id);
        return list;
    }

    /**
     * Fresh weather every half hour, when there is a connection. The system may wait a little and do it together with others.
     * Without a connection or with a low battery the widgets still go on to the right hour, with the weather the phone knows.
     */
    static void plan(Context c) {
        JobScheduler s = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
        if (s.getPendingJob(REDRAW) == null) s.schedule(new JobInfo.Builder(REDRAW, new ComponentName(c, WidgetJob.class)).setPeriodic(1_800_000, 600_000).build());
        if (s.getPendingJob(JOB) == null) s.schedule(new JobInfo.Builder(JOB, new ComponentName(c, WidgetJob.class)).setPeriodic(1_800_000, 600_000)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setRequiresBatteryNotLow(true).build());
    }

    /**
     * The system wants an answer within a few seconds. So the widgets show at once what the phone already knows,
     * and anything that needs a connection is left to a job.
     */
    private static void work(Context c, BroadcastReceiver.PendingResult result, int[] ids) {
        Context app = c.getApplicationContext();
        plan(app);
        WORK.execute(() -> {
            try {
                if (!update(app, ids, false)) ((JobScheduler) app.getSystemService(Context.JOB_SCHEDULER_SERVICE)).schedule(
                        new JobInfo.Builder(SOON, new ComponentName(app, WidgetJob.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).build());
            } finally { if (result != null) result.finish(); }
        });
    }

    /** Several changes often arrive together. The widgets only need to hear about it once. */
    private static Runnable soon;
    static void refreshSoon(Context c) {
        Context app = c.getApplicationContext();
        if (soon != null) MAIN.removeCallbacks(soon);
        soon = () -> refresh(app, null);
        MAIN.postDelayed(soon, 1000);
    }

    static void refresh(Context c, Runnable done) { paintAll(c, true, done); }

    /** The next hour of the weather the phone already knows. Nothing to do if they were painted a moment ago. */
    static void redraw(Context c, Runnable done) {
        double age = Model.seconds() - new Store(c).number(PAINTED);
        if (age >= 0 && age < 1500) done.run(); else paintAll(c, false, done);
    }

    private static void paintAll(Context c, boolean mayAsk, Runnable done) {
        WORK.execute(() -> {
            List<Integer> list = all(c);
            int[] ids = new int[list.size()];
            for (int i = 0; i < ids.length; i++) ids[i] = list.get(i);
            try {
                update(c, ids, mayAsk);
                new Store(c).set(PAINTED, (long) Model.seconds());
            } finally { if (done != null) MAIN.post(done); }
        });
    }

    /** At night, while most phones lie still, an hour is enough. */
    private static double freshness() { return java.time.LocalTime.now().getHour() < 6 ? 3300 : 1500; }

    /** True if all of them show fresh weather, or there is no place to show it for. */
    private static boolean update(Context c, int[] ids, boolean mayAsk) {
        boolean isFresh = true;
        Reading.is24Hours = android.text.format.DateFormat.is24HourFormat(c);
        Store store = new Store(c);
        List<Place> places = store.places();
        Map<String, Forecast> known = new HashMap<>();
        boolean saves = ((PowerManager) c.getSystemService(Context.POWER_SERVICE)).isPowerSaveMode();
        for (int id : ids) {
            Place place = null;
            String wanted = store.text(key(id, PLACE));
            for (Place p : places) if (place == null || p.id.equals(wanted)) place = p;
            Forecast f = null;
            if (place != null) {
                f = known.get(place.id);
                // The app or another widget may have asked just now.
                if (f == null) f = store.stored(place, freshness());
                if (f == null) isFresh = false;
                if (f == null && mayAsk) try { f = store.load(place); } catch (Exception ignored) { }
                // Up to a day old is better than nothing.
                if (f == null) f = store.stored(place, 86_400);
                if (f != null) known.put(place.id, f);
            }
            Reading r = f == null ? null : f.reading(Model.seconds(), store.fahrenheit());
            try { AppWidgetManager.getInstance(c).updateAppWidget(id, views(c, store, id, place, r, saves)); }
            catch (RuntimeException e) { android.util.Log.e("kWeather", "Widget " + id, e); }
        }
        return isFresh;
    }

    private static RemoteViews views(Context c, Store store, int id, Place place, Reading r, boolean saves) {
        Bundle o = AppWidgetManager.getInstance(c).getAppWidgetOptions(id);
        if (Build.VERSION.SDK_INT >= 31) {
            ArrayList<SizeF> sizes = o.getParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES);
            if (sizes != null && !sizes.isEmpty()) {
                Map<SizeF, RemoteViews> each = new HashMap<>();
                // Two are enough: upright and on its side. Every one more costs memory.
                for (SizeF s : sizes) if (each.size() < 2) each.put(s, view(c, store, id, place, r, saves, s.getWidth(), s.getHeight()));
                return new RemoteViews(each);
            }
        }
        float w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 160), h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 160);
        return view(c, store, id, place, r, saves, w <= 0 ? 160 : w, h <= 0 ? 160 : h);
    }

    private static RemoteViews view(Context c, Store store, int id, Place place, Reading r, boolean saves, float w, float h) {
        WidgetArt.Kind kind = kind(c, id);
        Metric measure = Metric.WIND;
        String m = store.text(key(id, MEASURE));
        if (m != null) try { measure = Metric.valueOf(m); } catch (IllegalArgumentException ignored) { }
        WidgetArt art = new WidgetArt(c, w, h);
        if (r == null) art.nothing(place != null); else art.paint(kind, r, measure, store.flag(key(id, TOMORROW), false));

        RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget);
        v.setImageViewBitmap(R.id.picture, art.picture);
        v.setContentDescription(R.id.picture, (place == null ? "" : place.name + ". ") + art.description);
        // The character stands in a frame whose edges are pushed in until it is in the right place.
        float d = Ui.density(c);
        v.setViewPadding(R.id.spot, Math.round(art.spot.left * d), Math.round(art.spot.top * d), Math.round((w - art.spot.right) * d), Math.round((h - art.spot.bottom) * d));
        v.removeAllViews(R.id.spot);
        boolean isNight = r != null && r.sky.daylight < 0.5f;
        if (saves || !ValueAnimator.areAnimatorsEnabled() || store.flag(key(id, STILL), false)) {
            RemoteViews still = new RemoteViews(c.getPackageName(), isNight && art.cast.darkens() ? R.layout.widget_still_night : R.layout.widget_still);
            still.setImageViewResource(R.id.still, art.cast.still);
            v.addView(R.id.spot, still);
        } else {
            v.addView(R.id.spot, new RemoteViews(c.getPackageName(), isNight ? art.cast.movingAtNight : art.cast.moving));
        }
        if (art.front != null) {
            RemoteViews front = new RemoteViews(c.getPackageName(), R.layout.widget_still);
            front.setImageViewBitmap(R.id.still, art.front);
            v.addView(R.id.spot, front);
        }
        Intent open = new Intent(c, MainActivity.class).setAction(Intent.ACTION_VIEW).setData(Uri.parse("kweather://widget/" + id)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        if (place != null) {
            open.putExtra(MainActivity.PLACE, place.id);
            open.putExtra(MainActivity.METRIC, (kind == WidgetArt.Kind.MEASURE ? measure : kind == WidgetArt.Kind.RAIN ? Metric.RAIN : Metric.WEATHER).name());
        }
        v.setOnClickPendingIntent(android.R.id.background, PendingIntent.getActivity(c, id, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        v.setViewVisibility(R.id.spot, View.VISIBLE);
        return v;
    }
}
