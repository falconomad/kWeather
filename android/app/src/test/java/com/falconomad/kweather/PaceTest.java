package com.falconomad.kweather;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

/** Plays ten seconds on screens of different speed, just as the main screen does. */
public class PaceTest {
    /** The longest gap between two pictures in milliseconds, and how many there were in a second. */
    private static double[] play(int screen, int rate) {
        long picture = 1_000_000_000L / screen, time = 0, last = 0;
        double longest = 0;
        int count = 0;
        while (time < 10_000_000_000L) {
            if (Pace.isDue(time, last, rate)) { longest = Math.max(longest, (time - last) / 1e6); last = time; count++; }
            // Android calls back with the first picture after the pause. Half a millisecond has passed meanwhile.
            long wakes = time + 500_000 + Pace.pause(time + 500_000, last, rate) * 1_000_000;
            time = (wakes / picture + 1) * picture;
        }
        return new double[] {longest, count / 10.0};
    }

    @Test public void restingScenesKeepTheirPaceOnEveryScreen() {
        for (int screen : new int[] {60, 90, 120, 144}) {
            assertEquals(screen + " Hz", 30, play(screen, 30)[1], 1.5);
            assertEquals(screen + " Hz", 20, play(screen, 20)[1], 2.6);
        }
    }

    /** A step is never longer than 0.05 seconds. With longer gaps everything would move in slow motion. */
    @Test public void nothingEverMovesInSlowMotion() {
        for (int screen : new int[] {60, 90, 120, 144})
            for (int rate : new int[] {20, 30, 60}) assertTrue(screen + " Hz, " + rate, play(screen, rate)[0] < 50.1);
    }

    @Test public void movementIsFullySmooth() {
        assertEquals(60, play(60, 60)[1], 0.2);
        assertEquals(60, play(120, 60)[1], 0.2);
    }
}
