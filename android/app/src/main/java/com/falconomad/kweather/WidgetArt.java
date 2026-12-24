package com.falconomad.kweather;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.BlurMaskFilter;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;

import java.util.List;
import java.util.Locale;

/**
 * Paints a widget: sky, words, numbers and lines, exactly as in the app. Only the character is left out, because it moves.
 * All sizes are in points.
 */
final class WidgetArt {
    enum Kind { NOW, HOURS, RAIN, MEASURE, PAIR }

    private final Context context;
    private final Canvas canvas;
    final Bitmap picture;
    /** What lies in front of the character: the shadow of the moon or the hand of the dial. Null if nothing does. */
    Bitmap front;
    Cast cast = Cast.CLOUD;
    /** Where the character belongs, in points. */
    final RectF spot = new RectF();
    /** The free space around it, in points. No words stand there. */
    final RectF room = new RectF();
    /** The layout with the snow or rain that comes down there. 0 when it is dry. */
    int fall;
    String description = "";
    private final float w, h, scale;
    private Sky sky = Sky.WAITING;
    private int ink = Sky.WAITING.ink();
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);

    WidgetArt(Context context, float width, float height) {
        this.context = context;
        w = Math.max(80, width);
        h = Math.max(60, height);
        scale = Math.min(3, Ui.density(context));
        picture = Bitmap.createBitmap(Math.round(w * scale), Math.round(h * scale), Bitmap.Config.ARGB_8888);
        canvas = new Canvas(picture);
        canvas.scale(scale, scale);
    }

    private boolean isLow() { return h < 200; }
    private boolean isNarrow() { return w < 240; }

    void nothing(boolean hasPlaces) {
        sky(0.5f, 0.35f);
        place(w / 2 - 60, h / 2 - 60, 120, 76);
        description = hasPlaces ? "No connection" : "Open the app to choose a place";
        if (isNarrow() && !hasPlaces) { text("Open the app to", 13, Ui.BOLD, w / 2, h / 2 + 34, 0.5f, w - 20, 1); text("choose a place", 13, Ui.BOLD, w / 2, h / 2 + 51, 0.5f, w - 20, 1); }
        else text(description, 13, Ui.BOLD, w / 2, h / 2 + 40, 0.5f, w - 20, 1);
    }

    void paint(Kind kind, Reading r, Metric measure, boolean isTomorrow) {
        Metric metric = kind == Kind.MEASURE ? measure : kind == Kind.RAIN ? Metric.RAIN : Metric.WEATHER;
        Reading morning = r;
        if (kind == Kind.PAIR && isTomorrow) {
            // Tomorrow as a whole day, in the light of the early afternoon. Its line begins at eight.
            int i = r.forecast.dayIndex(r.hour.date) + 1;
            if (i < r.forecast.days.size()) {
                double start = r.forecast.days.get(i).start;
                morning = r.forecast.reading(start + 8 * 3600, r.fahrenheit);
                r = r.forecast.readingOfDay(i, r.fahrenheit);
            } else isTomorrow = false;
        } else isTomorrow = false;
        sky = r.sky;
        ink = sky.ink();
        cast = Cast.of(r, kind == Kind.RAIN ? Metric.WEATHER : metric);
        description = metric.title + ": " + metric.value(r) + (metric.unit == null ? "" : " " + metric.unit) + ". " + metric.headline(r);
        if (isTomorrow) description = "Tomorrow: " + r.degrees(r.day.high) + ". " + r.day.condition.title(true);
        switch (kind) {
            case NOW: case PAIR:
                if (!isLow()) large(r, morning, kind == Kind.PAIR && isTomorrow);
                else if (!isNarrow()) medium(r, kind == Kind.PAIR ? (isTomorrow ? "Tomorrow" : "Now") : null, isTomorrow);
                else small(r, kind == Kind.PAIR ? (isTomorrow ? "Tomorrow" : "Now") : null, isTomorrow);
                break;
            case HOURS: hours(r); break;
            case RAIN: rain(r); break;
            default: measure(r, metric);
        }
        fall = falling(sky.isBright());
        if (cast == Cast.MOON) shadeMoon(Moon.phase(r.hour.date));
        if (cast == Cast.DIAL) hand(r.hour.pressure);
    }

    /** One quiet thing for each weather. Drops and the dial have none. */
    private int falling(boolean isBright) {
        switch (cast) {
            case RAIN: return isBright ? R.layout.fall_rain : R.layout.fall_rain_dark;
            case DRIZZLE: return isBright ? R.layout.fall_drizzle : R.layout.fall_drizzle_dark;
            case STORM: return isBright ? R.layout.fall_storm : R.layout.fall_storm_dark;
            case SNOW:
                if (Math.max(room.width(), room.height()) < 240) return isBright ? R.layout.fall_snow : R.layout.fall_snow_dark;
                return isBright ? R.layout.fall_snow_wide : R.layout.fall_snow_wide_dark;
            case WIND: return isBright ? R.layout.fall_wind : R.layout.fall_wind_dark;
            case FOG: return isBright ? R.layout.fall_fog : R.layout.fall_fog_dark;
            case CLOUD: return isBright ? R.layout.fall_cloud : R.layout.fall_cloud_dark;
            case MOON: case MOONCLOUD: return R.layout.fall_stars;
            case SUN: return R.layout.fall_sun;
            case SUNHOT: return R.layout.fall_sunhot;
            case SUNCLOUD: return R.layout.fall_suncloud;
            default: return 0;
        }
    }

    // Layouts

    private static float line(double size) { return (float) size * 1.19f; }

    private void small(Reading r, String title, boolean isTomorrow) {
        sky(0.5f, title == null ? 0.36f : 0.3f);
        float size = title == null ? 46 : 40, below = 10 + line(size) + (title == null ? 0 : 17);
        place(8, 8, w - 16, h - 8 - below);
        big(r.degrees(isTomorrow ? r.day.high : r.hour.temperature), size, w / 2, h - below, 0.5f, w - 16);
        if (title != null) text(title, 13, Ui.BOLD, w / 2, h - 10 - 17, 0.5f, w - 16, 17);
    }

    private void medium(Reading r, String title, boolean isTomorrow) {
        if (h >= 128) {
            longOne(r, r.degrees(isTomorrow ? r.day.high : r.hour.temperature), 46, title, Metric.WEATHER.quip(r), isTomorrow ? r.throughTheDay() : r.nextFullHours(4), false);
            return;
        }
        // Too low for the hours.
        sky(0.27f, 0.5f);
        float half = (w - 28 - 4) / 2, x = 14 + half + 4, size = 46;
        place(14, 0, half, h);
        String[] words = wrap(Metric.WEATHER.quip(r), 15, half);
        if ((title == null ? 0 : 17) + line(size) + words.length * 20 > h - 8) words = new String[] {Metric.WEATHER.quip(r)};
        float all = (title == null ? 0 : 17) + line(size) + words.length * 20, y = (h - all) / 2;
        if (title != null) { text(title, 13, Ui.BOLD, x, y, 0, half, 17, 0.75f); y += 17; }
        big(r.degrees(isTomorrow ? r.day.high : r.hour.temperature), size, x, y, 0, half);
        y += line(size);
        for (String s : words) { text(s, 15, Ui.BOLD, x, y, 0, half, 20); y += 20; }
    }

    /** The character on the left. On the right the answer, and below it the next hours. */
    private void longOne(Reading r, String answer, float size, String title, String words, List<Forecast.Hour> hours, boolean showsRain) {
        sky(0.22f, 0.5f);
        float all = w - 28, figure = all * 0.385f, x = 14 + figure + 12, room = w - 14 - x, row = 16 + 2 + 24 + 2 + 20;
        place(14, 8, figure, h - 16);
        float number = Math.min(room * 0.62f, font(size, Ui.SEMIBOLD).measureText(answer) + 2), side = room - number - 9;
        String[] lines = wrap(words, 13, side);
        float beside = (title == null ? 0 : 16) + lines.length * 17, top = Math.max(line(size), beside), y = (h - top - 7 - row) / 2;
        big(answer, size, x, y + (top - line(size)) / 2, 0, number);
        float at = y + (top - beside) / 2;
        if (title != null) { text(title, 12, Ui.SEMIBOLD, x + number + 9, at, 0, side, 16, 0.75f); at += 16; }
        for (String s : lines) { text(s, 13, Ui.BOLD, x + number + 9, at, 0, side, 17); at += 17; }
        y += top + 7;
        float step = room / Math.max(1, hours.size());
        for (int i = 0; i < hours.size(); i++) {
            Forecast.Hour o = hours.get(i);
            float middle = x + step * (i + 0.5f);
            text(r.clockLabel(o.date), 12, Ui.MEDIUM, middle, y, 0.5f, step - 2, 16, 0.78f);
            if (showsRain) {
                Paint p = font(13, Ui.BOLD);
                // Readable on a bright sky and on a dark one.
                p.setColor(sky.isBright() ? 0xFF0B57C4 : 0xFFA9D2FF);
                draw(percent(o.chance), p, middle, y + 18, 0.5f, step - 2, 24, 0.7f);
            } else {
                DaysView.Icons.draw(context, canvas, o.condition.form(r.isDaylight(o)), middle - 14, y + 16, 28);
            }
            text(r.degrees(o.temperature), 15, Ui.BOLD, middle, y + 44, 0.5f, step - 2, 20);
        }
    }

    /** Character and temperature side by side, then what it feels like, five facts and the next twelve hours. */
    private void large(Reading r, Reading morning, boolean isTomorrow) {
        sky(0.29f, 0.25f);
        float words = 25 + 20, facts = 10 + 53, curve = 10 + 70, top = h - 28 - words - facts - curve, x = w - 18 - 132;
        place(18, 14, w - 36 - 140, top);
        float y = 14 + (top - 20 - line(76) - 20) / 2;
        text(isTomorrow ? "Tomorrow" : "Now", 15, Ui.BOLD, x, y, 0, 132, 20, 0.75f);
        big(r.degrees(isTomorrow ? r.day.high : r.hour.temperature), 76, x, y + 20, 0, 132);
        text("High " + r.degrees(r.day.high) + "  Low " + r.degrees(r.day.low), 15, Ui.BOLD, x, y + 20 + line(76), 0, 132, 20);
        y = 14 + top;
        text(Metric.WEATHER.quip(r), 20, Ui.BOLD, w / 2, y, 0.5f, w - 36, 25);
        text(isTomorrow ? r.day.condition.title(true) : Metric.WEATHER.headline(r), 15, Ui.MEDIUM, w / 2, y + 25, 0.5f, w - 36, 20, 0.8f);
        facts(r, isTomorrow, y + 45 + 10);
        hourLine(morning, 18, h - 14 - 70, w - 36, 70);
    }

    private void facts(Reading r, boolean isTomorrow, float y) {
        String[] names, values;
        Forecast.Day d = r.day, sun = r.sunDay();
        String rise = sun.sunrise == 0 ? "–" : r.time(sun.sunrise), set = sun.sunset == 0 ? "–" : r.time(sun.sunset);
        if (isTomorrow) {
            double wind = r.hour.windSpeed;
            for (Forecast.Hour o : r.forecast.hours) if (o.date >= d.start && o.date < d.start + 86_400) wind = Math.max(wind, o.windSpeed);
            names = new String[] {"Rain", "Wind", "UV", "Sunrise", "Sunset"};
            values = new String[] {percent(d.chance), Math.round(wind) + " km/h", "" + Math.round(d.maxUV), rise, set};
        } else {
            names = new String[] {"Feels like", "Rain", "Wind", "Sunrise", "Sunset"};
            values = new String[] {r.degrees(r.hour.feelsLike), percent(r.hour.chance), Math.round(r.hour.windSpeed) + " km/h", rise, set};
        }
        paint.setColor(Sky.fade(sky.glass(), 0.7f));
        canvas.drawRoundRect(18, y, w - 18, y + 53, 14, 14, paint);
        float part = (w - 36) / names.length;
        for (int i = 0; i < names.length; i++) {
            float x = 18 + part * (i + 0.5f);
            text(names[i], 12, Ui.MEDIUM, x, y + 8, 0.5f, part - 4, 16, 0.75f);
            // Small enough for "10:30 PM" next to "14 km/h".
            text(values[i], 13, Ui.BOLD, x, y + 25, 0.5f, part - 6, 20);
        }
    }

    private static String percent(double share) { return Math.round(share * 100) + "%"; }

    private void hours(Reading r) {
        sky(0.16f, 0.36f);
        place(16, 10, 78, 78);
        float x = 16 + 78 + 8, room = w - x - 16, y = 10 + (78 - line(38) - 20) / 2;
        big(r.degrees(r.hour.temperature), 38, x, y, 0, room);
        text(Metric.WEATHER.headline(r), 15, Ui.BOLD, x, y + line(38), 0, room, 20);
        hourLine(r, 16, 92, w - 32, h - 92 - 10);
    }

    private void rain(Reading r) {
        Reading.Umbrella a = r.umbrella();
        description = a.big + ". " + a.small;
        // The rain cloud when it matters, otherwise whoever is out there.
        if (a.isWet && r.hour.condition != Condition.STORM)
            cast = a.isSnow ? Cast.SNOW : r.hour.precipitation > 1.4 ? Cast.RAIN : Cast.DRIZZLE;
        if (isNarrow()) {
            sky(0.5f, 0.34f);
            float below = 12 + line(34) + 17;
            place(10, 8, w - 20, h - 8 - below);
            big(a.big, 34, w / 2, h - below, 0.5f, w - 20);
            text(a.small, 13, Ui.BOLD, w / 2, h - 12 - 17, 0.5f, w - 20, 17);
            return;
        }
        if (h >= 128) { longOne(r, a.big, 35, null, a.small, r.nextFullHours(4), true); return; }
        // Too low for the hours.
        sky(0.22f, 0.5f);
        float x = 14 + 128 + 10, room = w - x - 14, y = (h - line(34) - 20) / 2;
        place(14, 8, 128, h - 16);
        big(a.big, 34, x, y, 0, room);
        text(a.small, 15, Ui.BOLD, x, y + line(34), 0, room, 20);
    }

    private void measure(Reading r, Metric m) {
        sky(0.5f, 0.34f);
        float below = 12 + line(32) + 17;
        place(10, 8, w - 20, h - 8 - below);
        String value = m.value(r);
        if (m.unit == null) big(value, 32, w / 2, h - below, 0.5f, w - 20);
        else {
            Paint a = font(32, Ui.SEMIBOLD), b = font(13, Ui.BOLD);
            a.setLetterSpacing(-0.025f);
            float all = a.measureText(value) + 3 + b.measureText(m.unit), x = (w - all) / 2, base = h - below + baseline(a, line(32));
            canvas.drawText(value, x, base, a);
            canvas.drawText(m.unit, x + all - b.measureText(m.unit), base, b);
        }
        text(m.quip(r), 13, Ui.BOLD, w / 2, h - 12 - 17, 0.5f, w - 20, 17);
    }

    // Parts

    /** Finds the character's place: as large as the room allows, in the middle of it. */
    private void place(float x, float y, float width, float height) {
        height = Math.max(20, height);
        // A narrow margin belongs to it too, so that nothing is cut off just before the border of the widget.
        room.set(x < 20 ? 0 : x, y < 20 ? 0 : y, x + width > w - 20 ? w : x + width, y + height > h - 20 ? h : y + height);
        float side = Math.min(Math.min(width * 0.94f / cast.width, height * 0.96f / cast.height), Math.min(width, height) * 1.5f);
        float a = side * cast.width, b = side * cast.height, left = x + (width - a) / 2, top = y + (height - b) / 2;
        spot.set(left, top, left + a, top + b);
    }

    private void sky(float lampX, float lampY) {
        paint.setShader(new LinearGradient(0, 0, 0, h, sky.topColor(), sky.bottomColor(), Shader.TileMode.CLAMP));
        canvas.drawRect(0, 0, w, h, paint);
        boolean isNight = sky.daylight < 0.5f;
        if (cast.shines) {
            float reach = Math.max(w, h) * 0.75f;
            int glow = isNight ? 0xB9C8FF : 0xFFF0D8;
            int[] colors = {alpha(glow, isNight ? 0.34f : 0.80f), alpha(glow, isNight ? 0.34f : 0.80f), alpha(0xFFFFFF, isNight ? 0.08f : 0.34f), 0x00FFFFFF};
            paint.setShader(new RadialGradient(w * lampX, h * lampY, reach, colors, new float[] {0, 0.08f, 0.35f, 1}, Shader.TileMode.CLAMP));
            canvas.drawRect(0, 0, w, h, paint);
        }
        paint.setShader(null);
        // Between falling snow or rain, stars would look like flakes that got stuck.
        boolean isWet = cast == Cast.RAIN || cast == Cast.DRIZZLE || cast == Cast.STORM || cast == Cast.SNOW;
        if (isNight && !isWet) for (int i = 0; i < 34; i++) {
            float r = 0.5f + noise(i, 3) * 0.8f;
            paint.setColor(alpha(0xFFFFFF, (0.25f + 0.5f * noise(i, 4)) * (1 - sky.daylight * 2)));
            canvas.drawCircle(noise(i, 1) * w, noise(i, 2) * h * 0.75f, r, paint);
        }
    }

    private static float noise(int i, int k) { double v = Math.sin(i * 12.9898 + k * 78.233) * 43758.5453; return (float) (v - Math.floor(v)); }
    private static int alpha(int rgb, float a) { return (rgb & 0xFFFFFF) | Math.round(a * 255) << 24; }

    private Paint font(double size, int weight) {
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG);
        p.setTypeface(Ui.font(context, weight));
        p.setTextSize((float) size);
        p.setColor(ink);
        p.setFontFeatureSettings("tnum");
        return p;
    }

    private static float baseline(Paint p, float height) { Paint.FontMetrics m = p.getFontMetrics(); return (height - m.ascent - m.descent) / 2; }

    private void big(String s, double size, float x, float y, float align, float room) {
        Paint p = font(size, Ui.SEMIBOLD);
        p.setLetterSpacing(-0.025f);
        draw(s, p, x, y, align, room, line(size), 0.5f);
    }

    private void text(String s, double size, int weight, float x, float y, float align, float room, float height) { text(s, size, weight, x, y, align, room, height, 1); }
    private void text(String s, double size, int weight, float x, float y, float align, float room, float height, float opacity) {
        Paint p = font(size, weight);
        p.setColor(Sky.fade(ink, opacity));
        draw(s, p, x, y, align, room, Math.max(height, line(size)), 0.7f);
    }

    /** `x` is the left end, the middle or the right end, depending on `align`. */
    private void draw(String s, Paint p, float x, float y, float align, float room, float height, float least) {
        float width = p.measureText(s);
        if (width > room) { p.setTextSize(p.getTextSize() * Math.max(least, room / width)); width = p.measureText(s); }
        while (width > room + 1 && s.length() > 2) { s = s.substring(0, s.length() - 2) + "…"; width = p.measureText(s); }
        canvas.drawText(s, x - width * align, y + baseline(p, height), p);
    }

    /** At most two lines. */
    private String[] wrap(String s, double size, float room) {
        Paint p = font(size, Ui.BOLD);
        if (p.measureText(s) <= room) return new String[] {s};
        int cut = -1;
        for (int i = s.indexOf(' '); i > 0; i = s.indexOf(' ', i + 1)) if (p.measureText(s.substring(0, i)) <= room) cut = i;
        return cut < 0 ? new String[] {s} : new String[] {s.substring(0, cut), s.substring(cut + 1)};
    }

    /** The temperature of the next hours as one line, with three numbers on it. */
    private void hourLine(Reading r, float x, float y, float width, float height) {
        List<Forecast.Hour> hours = r.ahead(13);
        double[] v = new double[13];
        double low = Double.MAX_VALUE, high = -Double.MAX_VALUE;
        for (int i = 0; i < 13; i++) { v[i] = hours.get(i).temperature; low = Math.min(low, v[i]); high = Math.max(high, v[i]); }
        high = Math.max(high, low + 4);
        float base = y + height - 18, room = height - 18 - 16, step = width / 12;
        double[] slope = CurveView.slopes(v);
        Path path = new Path();
        float unit = (float) (room / (high - low));
        for (int i = 0; i < 13; i++) {
            float px = x + i * step, py = base - (float) (v[i] - low) * unit;
            if (i == 0) path.moveTo(px, py);
            else path.cubicTo(px - step * 2 / 3, base - (float) (v[i - 1] + slope[i - 1] / 3 - low) * unit, px - step / 3, base - (float) (v[i] - slope[i] / 3 - low) * unit, px, py);
        }
        paint.setColor(ink);
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(3);
        paint.setStrokeCap(Paint.Cap.ROUND);
        canvas.drawPath(path, paint);
        paint.setStyle(Paint.Style.FILL);
        canvas.drawCircle(x, base - (float) (v[0] - low) * unit, 5.5f, paint);
        for (int i = 4; i <= 12; i += 4) {
            float px = x + Math.min(i * step, width - 12);
            // The last number sits a little before the end, where the line may still be higher.
            double at = i == 12 ? Math.max(v[12], (v[12] + v[11]) / 2) : v[i];
            text(r.degrees(v[i]), 11, Ui.BOLD, px, base - (float) (at - low) * unit - 18, 0.5f, 40, 14);
            text(r.clockLabel(hours.get(i).date), 11, Ui.MEDIUM, px, y + height - 13, 0.5f, 40, 14, 0.75f);
        }
    }

    // In front of the character

    /** A picture as large as the character's place. The numbers say where the square stage lies in it. */
    private Canvas inFront() {
        front = Bitmap.createBitmap(Math.max(1, Math.round(spot.width() * scale)), Math.max(1, Math.round(spot.height() * scale)), Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(front);
        float side = spot.width() / cast.width;
        c.scale(scale, scale);
        c.translate(side * (0.5f - cast.x), side * (0.5f - cast.y));
        c.scale(side, side);
        return c;
    }

    private void shadeMoon(double phase) {
        Canvas c = inFront();
        float r = 0.285f;
        // The border between light and dark is half an ellipse. North of the equator the moon fills from the right.
        double bulge = Math.cos(phase * 2 * Math.PI) * r;
        int way = phase < 0.5 ? 1 : -1;
        Path p = new Path();
        for (int i = 0; i <= 80; i++) {
            double a = i <= 40 ? -Math.PI / 2 + i / 40.0 * Math.PI : Math.PI / 2 - (i - 40) / 40.0 * Math.PI, x = i <= 40 ? -way * Math.cos(a) * r : way * Math.cos(a) * bulge;
            if (i == 0) p.moveTo((float) x, (float) (Math.sin(a) * r)); else p.lineTo((float) x, (float) (Math.sin(a) * r));
        }
        p.close();
        Path moon = new Path();
        moon.addCircle(0, 0, r, Path.Direction.CW);
        c.clipPath(moon);
        Paint shade = new Paint(Paint.ANTI_ALIAS_FLAG);
        shade.setColor(alpha(0x26306B, 0.62f));
        shade.setMaskFilter(new BlurMaskFilter(0.018f, BlurMaskFilter.Blur.NORMAL));
        c.drawPath(p, shade);
    }

    private void hand(double pressure) {
        Canvas c = inFront();
        float u = 1 / 2.68f;
        c.rotate((float) Math.toDegrees(Math.min(2.4, Math.max(-2.4, (pressure - 1013) / 28 * 2.2))));
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        p.setColor(0xFFFFFFFF);
        c.drawRoundRect(-u * 0.0425f, -u * 0.69f, u * 0.0425f, -u * 0.33f, u * 0.0425f, u * 0.0425f, p);
    }
}
