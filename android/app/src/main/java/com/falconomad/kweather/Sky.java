package com.falconomad.kweather;

/** The background is the colour of the sky at that place and hour. */
final class Sky {
    final float[] top, bottom;
    /** 0 at night, 1 by day. */
    final float daylight;

    Sky(float[] top, float[] bottom, float daylight) {
        this.top = top;
        this.bottom = bottom;
        this.daylight = daylight;
    }

    static final Sky WAITING = new Sky(rgb(0x74BDF8), rgb(0xE6F4FF), 1);

    private static float light(float[] c) { return c[0] * 0.30f + c[1] * 0.59f + c[2] * 0.11f; }

    /** Text is dark on a bright sky and white on a dark one. */
    boolean isBright() { return light(top) * 0.4f + light(bottom) * 0.6f > 0.52f; }

    int ink() { return isBright() ? 0xFF0B1D33 : 0xFFFFFFFF; }
    int glass() { return isBright() ? 0x8CFFFFFF : 0x26FFFFFF; }
    int line() { return fade(ink(), 0.14f); }
    int topColor() { return color(top); }
    int bottomColor() { return color(bottom); }

    static int color(float[] c) { return 0xFF000000 | byteOf(c[0]) << 16 | byteOf(c[1]) << 8 | byteOf(c[2]); }
    private static int byteOf(float v) { return Math.max(0, Math.min(255, Math.round(v * 255))); }
    static int fade(int color, float alpha) { return (color & 0xFFFFFF) | Math.round((color >>> 24) * alpha) << 24; }
    static float[] rgb(int hex) { return new float[] {((hex >> 16) & 255) / 255f, ((hex >> 8) & 255) / 255f, (hex & 255) / 255f}; }
    static float[] blend(float[] a, float[] b, float t) { return new float[] {a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t}; }

    static double smooth(double a, double b, double x) {
        double t = Math.min(1, Math.max(0, (x - a) / (b - a)));
        return t * t * (3 - 2 * t);
    }

    boolean sameAs(Sky o) {
        if (o == null || Math.abs(daylight - o.daylight) > 0.001f) return false;
        for (int i = 0; i < 3; i++) if (Math.abs(top[i] - o.top[i]) > 0.001f || Math.abs(bottom[i] - o.bottom[i]) > 0.001f) return false;
        return true;
    }

    static Sky at(Forecast.Hour hour, Forecast.Day day, boolean isDay) {
        float daylight = isDay ? 1 : 0, glow = 0;
        if (day.sunrise != 0 && day.sunset != 0) {
            double h = hour.date / 3600, up = day.sunrise / 3600, down = day.sunset / 3600;
            daylight = (float) (smooth(up - 0.6, up + 0.7, h) * (1 - smooth(down - 0.7, down + 0.6, h)));
            double near = Math.exp(-(h - up) * (h - up) * 1.1) + Math.exp(-(h - down) * (h - down) * 1.1);
            glow = (float) Math.min(1, near * (1 - hour.cloudCover * 0.75));
        }
        int[] d = colours(hour.condition, false), n = colours(hour.condition, true);
        float[] top = blend(rgb(n[0]), rgb(d[0]), daylight), bottom = blend(rgb(n[1]), rgb(d[1]), daylight);
        return new Sky(blend(top, rgb(0x7A8DF0), glow * 0.6f), blend(bottom, rgb(0xFFC7A1), glow * 0.95f), daylight);
    }

    static int[] colours(Condition c, boolean night) {
        switch (c) {
            case CLEAR: return night ? new int[] {0x050A26, 0x2B3A7A} : new int[] {0x48A9FF, 0xD9F1FF};
            case PARTLY: return night ? new int[] {0x0A1030, 0x35427A} : new int[] {0x74BDF8, 0xE6F4FF};
            case CLOUDY: return night ? new int[] {0x131A35, 0x434D75} : new int[] {0x9FB9D2, 0xEAF0F6};
            case RAIN: return night ? new int[] {0x0D1836, 0x34496F} : new int[] {0x6FA0CA, 0xD3E4F1};
            case STORM: return night ? new int[] {0x0B0B26, 0x3B386B} : new int[] {0x3A3F74, 0x7A80B4};
            case SNOW: return night ? new int[] {0x1A2850, 0x5B71A6} : new int[] {0xA9CDF0, 0xFFFFFF};
            case WIND: return night ? new int[] {0x08202F, 0x24596B} : new int[] {0x5FC6D2, 0xE2F8F5};
            default: return night ? new int[] {0x1C2336, 0x56607A} : new int[] {0xB4BFCA, 0xF1F3F5};
        }
    }
}
