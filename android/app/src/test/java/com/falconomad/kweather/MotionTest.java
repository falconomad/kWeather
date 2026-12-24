package com.falconomad.kweather;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

/** Plays the movement without a screen. The same checks as MotionTests in the iPhone app. */
public class MotionTest {
    private static final int KICK = 4, FROM = 12, MORPH = 3;

    private static ObjectInput input(Form form) {
        ObjectInput o = new ObjectInput();
        o.form = form;
        o.wetness = 0;
        return o;
    }

    private static void play(ObjectMotion m, ObjectInput o, double seconds, double rate) {
        for (int i = 0; i < Math.round(seconds * rate); i++) m.step(1 / rate, o, Double.NaN, false, 0);
    }

    private static float[] picture(ObjectMotion m, ObjectInput o) {
        ObjectMotion.Spot s = new ObjectMotion.Spot();
        s.half = s.width = s.height = 100;
        float[] u = new float[ObjectMotion.FLOATS];
        m.uniforms(u, s, o);
        return u;
    }

    @Test public void aBounceIsTheSameAtEveryPace() {
        for (double rate : new double[] {20, 30}) {
            ObjectMotion full = new ObjectMotion(), slow = new ObjectMotion();
            ObjectInput o = input(Form.CLOUD);
            play(full, o, 0.1, 60);
            play(slow, o, 0.1, rate);
            full.tap();
            slow.tap();
            for (int i = 0; i < 20; i++) {
                play(full, o, 0.1, 60);
                play(slow, o, 0.1, rate);
                assertEquals(picture(full, o)[KICK], picture(slow, o)[KICK], 0.0001);
            }
        }
    }

    @Test public void thePaceStaysHighUntilABounceIsOver() {
        for (Form form : Form.values()) {
            if (form == Form.STORM || form == Form.PINWHEEL) continue;
            ObjectMotion m = new ObjectMotion();
            ObjectInput o = input(form);
            Pace p = new Pace();
            play(m, o, 0.6, 60);
            m.tap();
            int changes = 0;
            for (double t = 0; t < 2.4; t += 1.0 / p.rate()) {
                int before = p.rate();
                m.step(1.0 / before, o, Double.NaN, false, 0);
                p.step(1.0 / before, m.isBusy() || m.isBlinking(), false, false);
                if (p.rate() != before) changes++;
            }
            assertTrue(form + ": " + changes, changes <= 2);
        }
    }

    @Test public void aChangeOfMindMeltsBackWithoutAJump() {
        ObjectMotion m = new ObjectMotion();
        play(m, input(Form.SUN), 0.1, 60);
        play(m, input(Form.CLOUD), 0.3, 60);
        double before = m.morph;
        m.step(1 / 60.0, input(Form.SUN), Double.NaN, false, 0);
        assertEquals(Form.CLOUD, m.from);
        assertEquals(1 - before, m.morph, 0.021);
        play(m, input(Form.SUN), 0.5, 60);
        float[] u = picture(m, input(Form.SUN));
        assertEquals(1, u[MORPH], 0);
        assertEquals(Form.SUN.ordinal(), u[FROM], 0);
    }

    @Test public void quickTabsDontQueueUp() {
        ObjectMotion m = new ObjectMotion();
        play(m, input(Form.SUN), 0.1, 60);
        play(m, input(Form.CLOUD), 0.1, 60);
        play(m, input(Form.DROP), 1.4, 60);
        assertEquals(Form.DROP, m.to);
        assertEquals(1, m.morph, 0);
    }

    private static int settle(Pace p, double seconds, boolean lively, boolean scrolls, boolean falls) {
        for (int i = 0; i < seconds * 60; i++) p.step(1 / 60.0, lively, scrolls, falls);
        return p.rate();
    }

    @Test public void thePaceFollowsWhatHappens() {
        Pace p = new Pace();
        assertEquals(60, settle(p, 1, true, false, false));
        assertEquals(30, settle(p, 1, false, false, false));
        assertEquals(60, settle(p, 1, false, false, true));
        assertEquals(20, settle(p, 46, false, false, false));
        assertEquals(30, settle(p, 1, true, false, false));
        p.wake();
        p.saves = true;
        assertEquals(30, settle(p, 1, true, false, false));
        assertEquals(60, settle(p, 1, false, true, false));
    }

    @Test public void aHotPhoneAlsoDrawsFewerPixels() {
        Pace p = new Pace();
        assertEquals(3, p.sharpest(3), 0);
        assertTrue(p.maySharpen());
        p.heat = 2;
        assertEquals(3, p.sharpest(3), 0);
        assertFalse(p.maySharpen());
        p.heat = 3;
        assertEquals(2.5, p.sharpest(3), 0);
        p.heat = 4;
        assertEquals(1.5, p.sharpest(3), 0);
    }

    private static Particles weather(double rain, Condition c, double wind) {
        Forecast.Hour h = new Forecast.Hour();
        h.precipitation = rain;
        h.condition = c;
        h.windSpeed = wind;
        h.cloudCover = 1;
        return new Particles(h, 1);
    }

    @Test public void rainTurnsIntoSnowOneFlakeAfterTheOther() {
        Particles.Flow f = new Particles.Flow();
        f.step(0.016, weather(5, Condition.RAIN, 10), false);
        assertEquals(80, f.rain, 0);
        double rain = f.rain, snow = f.snow;
        for (int i = 0; i < 180; i++) {
            f.step(1 / 60.0, weather(1, Condition.SNOW, 50), false);
            assertTrue(rain - f.rain < 5 && f.snow - snow < 5);
            rain = f.rain;
            snow = f.snow;
        }
        assertEquals(0, f.rain, 0);
        assertEquals(55, f.snow, 0);
        for (int i = 0; i < 180; i++) f.step(1 / 60.0, weather(0, Condition.CLOUDY, 10), false);
        assertTrue(f.isEmpty());
        f.step(0.016, weather(5, Condition.RAIN, 10), true);
        assertTrue(f.isEmpty());
    }

    @Test public void theSkyNeverJumpsWhileTheDayPlays() {
        int[] a = Sky.colours(Condition.CLEAR, false), b = Sky.colours(Condition.STORM, false);
        Sky shown = new Sky(Sky.rgb(a[0]), Sky.rgb(a[1]), 1), goal = new Sky(Sky.rgb(b[0]), Sky.rgb(b[1]), 1);
        for (int i = 0; i < 60; i++) {
            Sky next = SkyView.close(shown, goal, 1 / 60.0);
            for (int k = 0; k < 3; k++) assertTrue(Math.abs(next.top[k] - shown.top[k]) < 0.12);
            shown = next;
        }
        assertTrue(shown == goal);
    }
}
