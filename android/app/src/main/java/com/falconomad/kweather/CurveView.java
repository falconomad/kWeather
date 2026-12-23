package com.falconomad.kweather;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.accessibility.AccessibilityNodeInfo;

/** The day as one line. Drag along it to move through time. */
final class CurveView extends View {
    private static final float INSET = 14, TOP = 10, BASE = 66;
    private final Model model;
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG), fill = new Paint(Paint.ANTI_ALIAS_FLAG), label;
    private final Path path = new Path();
    private final String[] labels = new String[4];

    // The numbers behind the curve of one day. They stay the same while you move through its hours.
    private double keyDay, keyFetched;
    private Metric keyMetric;
    private String keyPlace;
    private int keyWidth;
    private double[] levels = new double[0], slopes = new double[0], rain = new double[0], range = {0, 1};
    private int lastHour = -1;

    CurveView(Context c) {
        super(c);
        model = Model.get(c);
        label = Ui.text(c, 13, Ui.MEDIUM);
        label.setTextAlign(Paint.Align.CENTER);
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeCap(Paint.Cap.ROUND);
        slop = ViewConfiguration.get(c).getScaledTouchSlop();
    }

    private float width() { return getWidth() / Ui.density(getContext()); }
    private float step() { return (width() - INSET * 2) / 24; }
    private float x(double hour) { return INSET + (float) hour * step(); }
    private float y(double level) { return BASE - (float) ((level - range[0]) / (range[1] - range[0])) * (BASE - TOP); }

    void update() {
        Reading r = model.reading;
        if (r == null) return;
        if (r.day.start != keyDay || model.metric != keyMetric || r.forecast.fetched != keyFetched || !model.place.id.equals(keyPlace) || getWidth() != keyWidth) prepare(r);
        // Every hour is a note, and its height is the height of the curve. Play the day and you hear its melody.
        int hour = (int) model.hourOfDay();
        if (hour != lastHour) {
            if (lastHour >= 0 && !model.isNow() && hour < levels.length) {
                SoundBox.get(getContext()).playNote((levels[hour] - range[0]) / Math.max(range[1] - range[0], 0.001));
                if (!model.isPlaying) Ui.tick(this);
            }
            lastHour = hour;
        }
        if (!model.isPlaying) setContentDescription("Time of day: " + r.time(model.date()) + ", " + model.metric.value(r) + (model.metric.unit == null ? "" : " " + model.metric.unit));
        invalidate();
    }

    private void prepare(Reading r) {
        keyDay = r.day.start;
        keyMetric = model.metric;
        keyFetched = r.forecast.fetched;
        keyPlace = model.place.id;
        keyWidth = getWidth();
        int n = 25;
        levels = new double[n];
        rain = new double[n];
        for (int i = 0; i < n; i++) {
            Forecast.Hour h = r.forecast.hour(r.day.start + i * 3600.0);
            levels[i] = keyMetric.level(h, r.day);
            rain[i] = h.precipitation;
        }
        range = keyMetric.range(levels);
        // How steep the curve is at each hour. It is flat only at peaks and dips, and never swings past the real values.
        slopes = slopes(levels);
        path.reset();
        float third = step() / 3;
        for (int i = 0; i < n; i++) {
            if (i == 0) path.moveTo(x(0), y(levels[0]));
            else path.cubicTo(x(i - 1) + third, y(levels[i - 1] + slopes[i - 1] / 3), x(i) - third, y(levels[i] - slopes[i] / 3), x(i), y(levels[i]));
        }
        for (int i = 0; i < 4; i++) labels[i] = r.clockLabel(r.day.start + i * 6 * 3600);
    }

    static double[] slopes(double[] v) {
        double[] out = new double[v.length];
        for (int i = 0; i < v.length && v.length > 1; i++) {
            if (i == 0) { out[i] = v[1] - v[0]; continue; }
            if (i == v.length - 1) { out[i] = v[i] - v[i - 1]; continue; }
            double before = v[i] - v[i - 1], after = v[i + 1] - v[i];
            out[i] = before * after > 0 ? 2 * before * after / (before + after) : 0;
        }
        return out;
    }

    private double value(double hour) {
        int i = Math.min(Math.max((int) hour, 0), levels.length - 2);
        // The same curve as the line, so the handle always sits on it.
        double t = Math.min(1, hour - i), s = 1 - t, a = levels[i], b = levels[i + 1], c1 = a + slopes[i] / 3, c2 = b - slopes[i + 1] / 3;
        return s * s * s * a + 3 * s * s * t * c1 + 3 * s * t * t * c2 + t * t * t * b;
    }

    @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) { super.onSizeChanged(w, h, oldW, oldH); keyWidth = -1; update(); }

    @Override protected void onDraw(Canvas canvas) {
        Reading r = model.reading;
        if (r == null || levels.length < 2) return;
        float d = Ui.density(getContext());
        canvas.save();
        canvas.scale(d, d);
        int ink = r.sky.ink();
        Metric m = keyMetric;
        if (m == Metric.WEATHER || m == Metric.RAIN) {
            boolean large = m == Metric.RAIN;
            for (int i = 0; i < 24; i++) {
                double mm = rain[i];
                if (!large && mm < 0.1) continue;
                float height = large ? Math.max(3, BASE - y(mm)) : Math.min(16, 4 + (float) mm * 3), base = large ? BASE : 72, left = x(i) + 1.5f;
                fill.setColor(large ? Sky.fade(ink, mm >= 0.05 ? 0.85f : 0.25f) : 0xA61F7BFF);
                canvas.drawRoundRect(left, base - height, left + Math.max(2, step() - 3), base, 3, 3, fill);
            }
        }
        line.setColor(ink);
        if (m == Metric.SUN_MOON) {
            line.setStrokeWidth(1);
            line.setPathEffect(new DashPathEffect(new float[] {2, 5}, 0));
            line.setAlpha(153);
            canvas.drawLine(INSET, y(0), width() - INSET, y(0), line);
            line.setPathEffect(null);
            line.setAlpha(255);
        }
        line.setStrokeWidth(3);
        if (m != Metric.RAIN) canvas.drawPath(path, line);
        double hour = model.hourOfDay();
        float hx = x(hour), hy = m == Metric.RAIN ? BASE : y(value(hour));
        fill.setColor(Sky.fade(ink, 0.5f));
        if (hy < 74) canvas.drawRect(hx - 0.75f, hy, hx + 0.75f, 74, fill);
        fill.setColor(r.sky.bottomColor());
        canvas.drawCircle(hx, hy, 11, fill);
        line.setStrokeWidth(4);
        canvas.drawCircle(hx, hy, 9, line);
        canvas.restore();
        label.setColor(ink);
        for (int i = 0; i < 4; i++) canvas.drawText(labels[i], (i == 0 ? INSET + 10 : x(i * 6)) * d, 90.5f * d, label);
    }

    // Up and down scrolls the page, also when the finger starts here. Sideways moves through the day.

    private final int slop;
    private float downX, downY;
    private boolean isScrubbing;

    @Override public boolean onTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = e.getX();
                downY = e.getY();
                isScrubbing = false;
                return true;
            case MotionEvent.ACTION_MOVE: {
                float dx = Math.abs(e.getX() - downX), dy = Math.abs(e.getY() - downY);
                if (!isScrubbing && dx > slop * 0.8f && dx > dy) { isScrubbing = true; getParent().requestDisallowInterceptTouchEvent(true); }
                if (isScrubbing) scrub(e.getX());
                return true;
            }
            case MotionEvent.ACTION_UP:
                if (!isScrubbing && Math.hypot(e.getX() - downX, e.getY() - downY) < slop) performClick();
                return true;
            default: return true;
        }
    }

    @Override public boolean performClick() { super.performClick(); scrub(downX); return true; }

    private void scrub(float px) {
        double quarter = Math.round((px / Ui.density(getContext()) - INSET) / step() * 4) / 4.0;
        // Many touches fall into the same quarter of an hour. Only a new one is worth a new picture.
        if (Math.abs(quarter - model.hourOfDay()) > 0.01 || model.isNow()) model.scrub(quarter);
    }

    @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
        super.onInitializeAccessibilityNodeInfo(info);
        info.setClassName("android.widget.SeekBar");
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD);
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD);
    }

    @Override public boolean performAccessibilityAction(int action, Bundle arguments) {
        if (action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD) { model.scrub(model.hourOfDay() + 1); return true; }
        if (action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD) { model.scrub(model.hourOfDay() - 1); return true; }
        return super.performAccessibilityAction(action, arguments);
    }
}
