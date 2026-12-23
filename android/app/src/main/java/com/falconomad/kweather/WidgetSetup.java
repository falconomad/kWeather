package com.falconomad.kweather;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.Intent;
import android.os.Bundle;
import android.view.Gravity;
import android.view.WindowInsets;
import android.widget.LinearLayout;
import android.widget.ScrollView;

/** What a widget shows: hold it on the home screen and choose its settings. */
public final class WidgetSetup extends Activity {
    private int id;
    private Store store;
    private LinearLayout list;
    private final Sky sky = Sky.WAITING;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        id = getIntent().getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID);
        setResult(RESULT_CANCELED, result());
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) { finish(); return; }
        store = new Store(this);
        android.widget.FrameLayout root = new android.widget.FrameLayout(this);
        SkyView back = new SkyView(this);
        back.show(new Sky(Sky.rgb(0x74BDF9), sky.bottom, 1), false);
        root.addView(back);
        ScrollView scroll = new ScrollView(this);
        list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        scroll.addView(list);
        root.addView(scroll);
        root.setOnApplyWindowInsetsListener((v, i) -> { fit(i); return i; });
        setContentView(root);
        fill();
    }

    @SuppressWarnings("deprecation")
    private void fit(WindowInsets i) {
        int side = Ui.dp(this, 20);
        list.setPadding(side, i.getSystemWindowInsetTop() + side, side, i.getSystemWindowInsetBottom() + side);
    }

    private Intent result() { return new Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id); }

    private void fill() {
        list.removeAllViews();
        WidgetArt.Kind kind = Widgets.kind(this, id);
        if (kind == WidgetArt.Kind.MEASURE) {
            title("Show");
            String now = store.text(Widgets.key(id, Widgets.MEASURE));
            for (Metric m : new Metric[] {Metric.WIND, Metric.UV, Metric.HUMIDITY, Metric.VISIBILITY, Metric.PRESSURE, Metric.SUN_MOON})
                choice(m.title, m.name().equals(now == null ? "WIND" : now), () -> store.set(Widgets.key(id, Widgets.MEASURE), m.name()));
        }
        if (kind == WidgetArt.Kind.PAIR) {
            title("Show");
            boolean isTomorrow = store.flag(Widgets.key(id, Widgets.TOMORROW), false);
            choice("Now", !isTomorrow, () -> store.set(Widgets.key(id, Widgets.TOMORROW), false));
            choice("Tomorrow", isTomorrow, () -> store.set(Widgets.key(id, Widgets.TOMORROW), true));
        }
        title("Place");
        java.util.List<Place> places = store.places();
        String wanted = store.text(Widgets.key(id, Widgets.PLACE));
        boolean isKnown = false;
        for (Place p : places) if (p.id.equals(wanted)) isKnown = true;
        for (int i = 0; i < places.size(); i++) {
            Place p = places.get(i);
            choice(p.isCurrent ? "My location" : p.name, isKnown ? p.id.equals(wanted) : i == 0, () -> store.set(Widgets.key(id, Widgets.PLACE), p.id));
        }
        if (places.isEmpty()) list.addView(line("Open the app first to choose a place", 17, Ui.MEDIUM), high(48));
        title("Animation");
        boolean isStill = store.flag(Widgets.key(id, Widgets.STILL), false);
        choice("Alive", !isStill, () -> store.set(Widgets.key(id, Widgets.STILL), false));
        choice("Still", isStill, () -> store.set(Widgets.key(id, Widgets.STILL), true));
        Ui.Line done = line("Done", 17, Ui.SEMIBOLD).align(0.5f);
        done.isButton = true;
        done.setBackground(Ui.capsule(sky.ink()));
        done.color(0xFFFFFFFF);
        done.setOnClickListener(v -> {
            Widgets.refreshSoon(this);
            setResult(RESULT_OK, result());
            finish();
        });
        LinearLayout.LayoutParams p = high(50);
        p.topMargin = Ui.dp(this, 28);
        list.addView(done, p);
    }

    private Ui.Line line(String text, double size, int weight) { return new Ui.Line(this, size, weight, size * 1.35, 0.7).align(0).text(text).color(sky.ink()); }
    private LinearLayout.LayoutParams high(double height) { return new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Ui.dp(this, height)); }

    private void title(String text) {
        LinearLayout.LayoutParams p = high(34);
        p.topMargin = Ui.dp(this, list.getChildCount() == 0 ? 0 : 18);
        list.addView(line(text, 20, Ui.BOLD), p);
    }

    private void choice(String text, boolean isChosen, Runnable choose) {
        Ui.Line l = line(text, 17, isChosen ? Ui.BOLD : Ui.MEDIUM).sides(16);
        l.isButton = true;
        l.isChosen = isChosen;
        l.setBackground(isChosen ? Ui.capsule(sky.glass()) : null);
        l.setOnClickListener(v -> { choose.run(); fill(); });
        LinearLayout.LayoutParams p = high(46);
        p.topMargin = Ui.dp(this, 2);
        p.gravity = Gravity.START;
        list.addView(l, p);
    }
}
