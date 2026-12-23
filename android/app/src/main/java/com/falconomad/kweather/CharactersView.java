package com.falconomad.kweather;

import android.content.Context;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.Switch;

/** Everyone on one screen, to meet them without waiting for the weather. */
final class CharactersView extends FrameLayout implements Choreographer.FrameCallback {
    private final SkyView back;
    private final Stage stage;
    private final Glass glass;
    private final LinearLayout column;
    private final Ui.Line title, done;
    private final Switch extreme, night;
    private final Ui.Line[] names = new Ui.Line[Form.values().length];
    private Form form = Form.SUN;
    private String scene = "";
    private long last, lastGlass;
    private boolean runs;

    CharactersView(Context c, boolean calm, Runnable close) {
        super(c);
        setClickable(true);
        LayoutParams full = new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT);
        back = new SkyView(c);
        stage = new Stage(c);
        stage.input.calm = calm;
        glass = new Glass(c);
        glass.calm = calm;
        stage.glass = glass;
        addView(back, full);
        addView(stage.light, full);
        column = new LinearLayout(c);
        column.setOrientation(LinearLayout.VERTICAL);
        column.setClipChildren(false);
        column.setClipToPadding(false);
        done = new Ui.Line(c, 17, Ui.SEMIBOLD, 44, 0.8).sides(20).text("Done");
        done.isButton = true;
        done.setOnClickListener(v -> close.run());
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, Ui.dp(c, 44));
        p.gravity = Gravity.END;
        p.topMargin = Ui.dp(c, 12);
        column.addView(done, p);
        column.addView(stage.pad, new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, 0, 1));
        title = new Ui.Line(c, 34, Ui.BOLD, 44, 0.7);
        column.addView(title, row(44, 18));
        extreme = toggle("Extreme weather");
        night = toggle("Night");
        column.addView(extreme, row(48, 18));
        column.addView(night, row(48, 4));
        LinearLayout list = new LinearLayout(c);
        for (Form f : Form.values()) {
            Ui.Line t = new Ui.Line(c, 17, Ui.SEMIBOLD, 44, 0.8).sides(15).text(f.title);
            t.isButton = true;
            t.setOnClickListener(v -> { form = f; update(); });
            LinearLayout.LayoutParams q = new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, Ui.dp(c, 44));
            q.rightMargin = Ui.dp(c, 6);
            list.addView(t, q);
            names[f.ordinal()] = t;
        }
        HorizontalScrollView scroll = new HorizontalScrollView(c);
        scroll.setHorizontalScrollBarEnabled(false);
        scroll.setClipToPadding(false);
        scroll.setPadding(Ui.dp(c, 20), 0, Ui.dp(c, 14), 0);
        scroll.setHorizontalFadingEdgeEnabled(true);
        scroll.setFadingEdgeLength(Ui.dp(c, 36));
        scroll.setOverScrollMode(View.OVER_SCROLL_NEVER);
        scroll.addView(list);
        LinearLayout.LayoutParams q = new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(c, 44));
        q.topMargin = Ui.dp(c, 18);
        q.bottomMargin = Ui.dp(c, 20);
        column.addView(scroll, q);
        addView(column, full);
        addView(glass, full);
        update();
    }

    private LinearLayout.LayoutParams row(double height, double space) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(getContext(), height));
        p.leftMargin = p.rightMargin = Ui.dp(getContext(), 20);
        p.topMargin = Ui.dp(getContext(), space);
        return p;
    }

    private Switch toggle(String text) {
        Switch s = new Switch(getContext());
        s.setText(text);
        s.setTypeface(Ui.font(getContext(), Ui.MEDIUM));
        s.setTextSize(17);
        s.setOnCheckedChangeListener((v, on) -> update());
        return s;
    }

    void insets(int left, int top, int right, int bottom) { column.setPadding(left, top, right, bottom); }

    /** Extreme: great heat, a downpour, a gale, dry air or low pressure. */
    private void update() {
        if (names[names.length - 1] == null) return;
        boolean isMoon = form == Form.MOON || form == Form.MOON_CLOUD, much = extreme.isChecked(), dark = night.isChecked() || isMoon;
        extreme.setEnabled(form == Form.SUN || form == Form.SUN_CLOUD || form == Form.RAIN || form == Form.PINWHEEL || form == Form.DROP || form == Form.DIAL);
        night.setEnabled(!isMoon);
        Condition c = Condition.CLEAR;
        switch (form) {
            case SUN_CLOUD: case MOON_CLOUD: c = Condition.PARTLY; break;
            case CLOUD: c = Condition.CLOUDY; break;
            case RAIN: c = Condition.RAIN; break;
            case STORM: c = Condition.STORM; break;
            case SNOWFLAKE: c = Condition.SNOW; break;
            case PINWHEEL: c = Condition.WIND; break;
            case FOG: c = Condition.FOG; break;
            default: break;
        }
        int[] pair = Sky.colours(c, dark);
        Sky sky = new Sky(Sky.rgb(pair[0]), Sky.rgb(pair[1]), dark ? 0 : 1);
        ObjectInput o = new ObjectInput();
        o.form = form;
        o.sky = sky;
        o.windSpeed = much ? 75 : 24;
        o.isHot = much;
        o.wetness = much ? 1 : 0.3;
        o.humidity = much ? 0.12 : 0.6;
        o.pressure = much ? 990 : 1018;
        o.calm = stage.input.calm;
        stage.input = o;
        back.show(sky, true);
        glass.sky = sky;
        int ink = sky.ink();
        title.text(form.title).color(ink);
        done.color(ink);
        extreme.setTextColor(ink);
        night.setTextColor(ink);
        for (Form f : Form.values()) names[f.ordinal()].color(f == form ? sky.bottomColor() : ink).setBackground(f == form ? Ui.capsule(ink) : null);
        // Everyone introduces themselves.
        if (!o.scene().equals(scene)) { scene = o.scene(); SoundBox.get(getContext()).playScene(scene, 200); }
    }

    void setAwake(boolean on) {
        if (on == runs) return;
        runs = on;
        last = 0;
        if (on) Choreographer.getInstance().postFrameCallback(this);
        else { Choreographer.getInstance().removeFrameCallback(this); stage.sleep(); }
    }

    @Override public void doFrame(long time) {
        if (!runs) return;
        if (last == 0) last = lastGlass = time - 33_333_333;
        if (Pace.isDue(time, last, stage.rate())) { double dt = (time - last) / 1e9; last = time; stage.step(Math.min(0.05, dt)); }
        if (stage.glassRate() == 0) lastGlass = time;
        else if (Pace.isDue(time, lastGlass, stage.glassRate())) { double dt = (time - lastGlass) / 1e9; lastGlass = time; glass.step(Math.min(0.05, dt)); }
        long now = System.nanoTime(), pause = Pace.pause(now, last, stage.rate());
        if (stage.glassRate() > 0) pause = Math.min(pause, Pace.pause(now, lastGlass, stage.glassRate()));
        Choreographer.getInstance().postFrameCallbackDelayed(this, pause);
    }
}
