package com.falconomad.kweather;

import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.net.Uri;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.LinearLayout;

/** Below the main screen: the next hour and the next ten days. */
final class DaysView extends LinearLayout {
    private final Model model;
    private final Runnable scrollToTop;
    private final NextHour nextHour;
    private final LinearLayout list;
    private final Ui.Line source;
    private String key = "";

    DaysView(Context c, double top, Runnable scrollToTop) {
        super(c);
        model = Model.get(c);
        this.scrollToTop = scrollToTop;
        setOrientation(VERTICAL);
        setPadding(0, Ui.dp(c, top), 0, Ui.dp(c, 24));
        nextHour = new NextHour(c);
        LayoutParams p = new LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(c, 122));
        p.bottomMargin = Ui.dp(c, 28);
        addView(nextHour, p);
        list = new LinearLayout(c);
        list.setOrientation(VERTICAL);
        addView(list, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT));
        source = new Ui.Line(c, 13, Ui.MEDIUM, 44, 0.8).align(0);
        source.isButton = true;
        source.setOnClickListener(v -> {
            Forecast f = model.forecast();
            if (f != null) try { c.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(f.sourceURL))); } catch (RuntimeException ignored) { }
        });
        p = new LayoutParams(LayoutParams.WRAP_CONTENT, Ui.dp(c, 44));
        p.topMargin = Ui.dp(c, 28);
        addView(source, p);
    }

    /** The table shows whole days. While you move through the hours nothing in it changes, so it isn't built again. */
    void update(Reading r) {
        Forecast f = r.forecast;
        String now = model.place.id + f.fetched + model.fahrenheit + r.sky.isBright() + (long) (model.now / 60);
        if (now.equals(key)) return;
        key = now;
        int ink = r.sky.ink();
        double[] coming = r.coming(model.now);
        double peak = 0;
        for (double v : coming) peak = Math.max(peak, v);
        nextHour.setVisibility(peak > 0.1 ? VISIBLE : GONE);
        Forecast.Hour hour = f.hour(model.now);
        nextHour.set(coming, peak, hour.temperature <= 1 ? "Snow" : "Rain", ink);
        double low = Double.MAX_VALUE, high = -Double.MAX_VALUE;
        for (Forecast.Day d : f.days) { low = Math.min(low, d.low); high = Math.max(high, d.high); }
        while (list.getChildCount() > f.days.size()) list.removeViewAt(list.getChildCount() - 1);
        while (list.getChildCount() < f.days.size()) {
            Row row = new Row(getContext());
            row.setOnClickListener(v -> { model.show(row.day); scrollToTop.run(); });
            list.addView(row, new LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(getContext(), 73)));
        }
        double today = f.days.get(f.dayIndex(model.now)).start;
        for (int i = 0; i < f.days.size(); i++) {
            Forecast.Day d = f.days.get(i);
            ((Row) list.getChildAt(i)).set(d, d.start == today ? "Today" : r.shortWeekday(d.start), low, high, r, i < f.days.size() - 1);
        }
        source.text("Weather data by " + f.sourceName).color(ink);
    }

    /** Small pictures of the app's own objects, so that lists and main screen match. */
    static final class Icons {
        private static final Bitmap[] ALL = new Bitmap[Form.values().length];
        private static final RectF BOX = new RectF();
        private static final Paint PAINT = new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);

        static synchronized void draw(Context c, Canvas canvas, Form f, float x, float y, float side) {
            int[] ids = {R.drawable.icon_sun, R.drawable.icon_suncloud, R.drawable.icon_cloud, R.drawable.icon_rain, R.drawable.icon_storm, R.drawable.icon_snowflake,
                    R.drawable.icon_pinwheel, R.drawable.icon_fog, R.drawable.icon_moon, R.drawable.icon_mooncloud, R.drawable.icon_rain, R.drawable.icon_sun};
            int i = f.ordinal();
            if (ALL[i] == null) ALL[i] = BitmapFactory.decodeResource(c.getResources(), ids[i]);
            BOX.set(x, y, x + side, y + side);
            canvas.drawBitmap(ALL[i], null, BOX, PAINT);
        }
    }

    private static final class Row extends View {
        private final Paint text, small, bar = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF box = new RectF();
        Forecast.Day day;
        private String name = "", low = "", high = "", chance = "", rise = "", set = "";
        private final Path sun = new Path();
        private float from, to;
        private boolean hasLine;
        private int ink;

        Row(Context c) {
            super(c);
            text = Ui.text(c, 17, Ui.SEMIBOLD);
            small = Ui.text(c, 13, Ui.SEMIBOLD);
        }

        void set(Forecast.Day d, String name, double least, double most, Reading r, boolean hasLine) {
            day = d;
            this.name = name;
            this.hasLine = hasLine;
            ink = r.sky.ink();
            low = r.degrees(d.low);
            high = r.degrees(d.high);
            chance = d.chance >= 0.3 ? Math.round(d.chance * 100) + "%" : "";
            double span = Math.max(most - least, 1);
            from = (float) ((d.low - least) / span);
            to = (float) ((d.high - least) / span);
            rise = d.sunrise == 0 ? "" : r.time(d.sunrise);
            set = d.sunset == 0 ? "" : r.time(d.sunset);
            setContentDescription(name + ", " + d.condition.title(true) + ", high " + high + ", low " + low
                    + (rise.isEmpty() && set.isEmpty() ? ", no sunrise or sunset" : (rise.isEmpty() ? "" : ", sunrise " + rise) + (set.isEmpty() ? "" : ", sunset " + set)));
            invalidate();
        }

        private void put(Canvas c, String s, Paint p, float x, float width, float align, float middle) {
            float size = p.getTextSize(), w = p.measureText(s);
            if (w > width) { p.setTextSize(size * Math.max(0.7f, width / w)); w = p.measureText(s); }
            Paint.FontMetrics m = p.getFontMetrics();
            c.drawText(s, x + (width - w) * align, middle - (m.ascent + m.descent) / 2, p);
            p.setTextSize(size);
        }

        /** When the sun rises and sets, below the temperatures. */
        private void sunTimes(Canvas c, float right, float middle, float d) {
            if (rise.isEmpty() && set.isEmpty()) { String s = "No sunrise or sunset"; put(c, s, small, right - small.measureText(s), small.measureText(s), 0, middle); return; }
            if (!set.isEmpty()) right = sunTime(c, set, false, right, middle, d) - 16 * d;
            if (!rise.isEmpty()) sunTime(c, rise, true, right, middle, d);
        }

        /** Half a sun on the horizon with an arrow above it, and the time. Returns where it begins. */
        private float sunTime(Canvas c, String time, boolean isUp, float right, float middle, float d) {
            float width = small.measureText(time), x = right - width - 12 * d, y = middle + 4.5f * d;
            put(c, time, small, right - width, width, 0, middle);
            bar.setShader(null);
            bar.setColor(small.getColor());
            box.set(x - 4 * d, y - 6 * d, x + 4 * d, y + 2 * d);
            c.drawArc(box, 180, 180, true, bar);
            c.drawRoundRect(x - 7.5f * d, y - 0.7f * d, x + 7.5f * d, y + 0.7f * d, 0.7f * d, 0.7f * d, bar);
            float tip = y - (isUp ? 11.5f : 7.5f) * d, end = y - (isUp ? 8.5f : 10.5f) * d;
            sun.rewind();
            sun.moveTo(x, tip);
            sun.lineTo(x - 3 * d, end);
            sun.lineTo(x + 3 * d, end);
            sun.close();
            c.drawPath(sun, bar);
            return x - 7.5f * d;
        }

        @Override protected void onDraw(Canvas canvas) {
            if (day == null) return;
            // Name and picture in the middle of the row, the temperatures above the times of the sun.
            float d = Ui.density(getContext()), w = getWidth(), centre = 34 * d, middle = 24 * d;
            text.setColor(ink);
            small.setColor(ink);
            put(canvas, name, text, 0, 54 * d, 0, centre);
            Icons.draw(getContext(), canvas, day.condition.form(true), 63 * d, centre - 18 * d, 36 * d);
            put(canvas, chance, small, 108 * d, 42 * d, 0, middle);
            put(canvas, low, text, 158 * d, 40 * d, 1, middle);
            float left = 206 * d, right = w - 48 * d, room = right - left;
            bar.setShader(null);
            bar.setColor(Sky.fade(ink, 0.14f));
            box.set(left, middle - 3 * d, right, middle + 3 * d);
            canvas.drawRoundRect(box, 3 * d, 3 * d, bar);
            float a = left + from * room, b = Math.max(a + 6 * d, left + to * room);
            bar.setColor(0xFFFFFFFF);
            bar.setShader(new LinearGradient(a, 0, b, 0, 0xFF3B9BFF, 0xFFFFB914, Shader.TileMode.CLAMP));
            box.set(a, middle - 3 * d, b, middle + 3 * d);
            canvas.drawRoundRect(box, 3 * d, 3 * d, bar);
            put(canvas, high, text, w - 40 * d, 40 * d, 1, middle);
            small.setColor(Sky.fade(ink, 0.8f));
            sunTimes(canvas, w, 48 * d, d);
            if (hasLine) {
                bar.setShader(null);
                bar.setColor(Sky.fade(ink, 0.14f));
                canvas.drawRect(0, 68 * d, w, 69 * d, bar);
            }
        }

        @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.setClassName("android.widget.Button");
        }
    }

    private static final class NextHour extends View {
        private final Paint title, small, bar = new Paint(Paint.ANTI_ALIAS_FLAG);
        private double[] values = new double[0];
        private double peak;
        private String text = "";

        NextHour(Context c) {
            super(c);
            title = Ui.text(c, 17, Ui.SEMIBOLD);
            small = Ui.text(c, 13, Ui.MEDIUM);
        }

        void set(double[] v, double peak, String word, int ink) {
            values = v;
            this.peak = Math.max(peak, 1);
            title.setColor(ink);
            small.setColor(ink);
            bar.setColor(Sky.fade(ink, 0.85f));
            text = Forecast.nextHourText(v, word);
            setContentDescription(text);
            invalidate();
        }

        @Override protected void onDraw(Canvas canvas) {
            if (values.length == 0) return;
            float d = Ui.density(getContext()), gap = 2 * d, w = (getWidth() - gap * (values.length - 1)) / values.length, base = 90 * d;
            canvas.drawText(text, 0, 17 * d, title);
            for (int i = 0; i < values.length; i++) {
                float h = Math.max(3, (float) (values[i] / peak) * 60) * d, x = i * (w + gap);
                canvas.drawRoundRect(x, base - h, x + w, base, 2 * d, 2 * d, bar);
            }
            String half = values.length / 2 + " min", all = values.length + " min";
            canvas.drawText("Now", 0, 112 * d, small);
            canvas.drawText(half, (getWidth() - small.measureText(half)) / 2, 112 * d, small);
            canvas.drawText(all, getWidth() - small.measureText(all), 112 * d, small);
        }
    }
}
