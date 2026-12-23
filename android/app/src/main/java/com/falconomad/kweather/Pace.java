package com.falconomad.kweather;

/**
 * When the next picture is due. Screens show 60, 90, 120 or 144 pictures a second, and most things here need fewer.
 * Times are in nanoseconds, as Android counts them for its pictures.
 */
final class Pace {
    private Pace() {}

    /** True if it is time for the next of `rate` pictures a second. The nearest picture of the screen counts, also when it comes a little early. */
    static boolean isDue(long time, long last, int rate) {
        long gap = 1_000_000_000L / rate;
        return time - last > gap - Math.max(4_000_000, gap * 12 / 100);
    }

    /** Milliseconds to sleep before asking the screen again. It wakes up early enough never to miss a picture. */
    static long pause(long now, long last, int rate) {
        return Math.max(0, (last + 1_000_000_000L / rate - 10_000_000 - now) / 1_000_000);
    }
}
