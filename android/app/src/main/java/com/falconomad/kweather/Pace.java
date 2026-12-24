package com.falconomad.kweather;

/**
 * How many pictures a second make sense, how sharp they may be, and when the next one is due. Screens show 60, 90, 120 or 144 pictures a second, and most things here need fewer.
 * Times are in nanoseconds, as Android counts them for its pictures.
 */
final class Pace {
    // How many pictures make sense right now: 60 while something moves, 30 at rest, and less when the phone needs to save energy.

    /** The phone saves energy or is hot. */
    boolean saves;
    /** How hot it is, as PowerManager counts: 0 is cool, 2 moderate, 3 severe. */
    int heat;
    private int rate = 60;
    /** Seconds since a finger, the page, the fold or the weather last changed anything, and since something last moved quickly. */
    private double untouched, calmFor = 1;
    /** For how long drops must do with every second picture, because the graphics chip needs too long for one. */
    private double tooCostly, penalty = 30;
    /** The movement goes on for a moment after it has become slow. Otherwise the pace would jump up and down while something swings. */
    static final double LINGER = 0.3;

    int rate() { return rate; }
    void wake() { untouched = 0; }
    /** Nobody has touched it for a while, or it has to save. Half as many pictures look the same from there. */
    boolean isSlow() { return saves || untouched > 45; }

    void step(double dt, boolean isLively, boolean isScrolling, boolean isFalling) {
        untouched += dt;
        calmFor = isLively ? 0 : calmFor + dt;
        boolean fast = calmFor < LINGER || isScrolling || isFalling;
        rate = fast ? (isSlow() && !isScrolling ? 30 : 60) : (isSlow() ? 20 : 30);
        tooCostly = Math.max(0, tooCostly - dt);
    }

    /** Whether the drops that fall from a cloud may have every picture. Not on a phone that needs most of its time to draw one. */
    boolean affordsDrops(double chip) {
        if (tooCostly > 0) return false;
        if (chip <= 0.009) return true;
        tooCostly = penalty;
        // Twice as long after every setback, so that it doesn't swing to and fro.
        penalty = Math.min(600, penalty * 2);
        return false;
    }

    /** The most pixels per point. A slower pace alone doesn't cool a phone whose every picture stays as costly as before. */
    double sharpest(double usual) { return heat >= 4 ? Math.min(usual, 1.5) : heat >= 3 ? Math.min(usual, Math.max(1.5, usual - 0.5)) : usual; }
    /** A warm phone keeps the sharpness it has, but doesn't try more. */
    boolean maySharpen() { return heat < 2; }

    // When the next of them is due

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
