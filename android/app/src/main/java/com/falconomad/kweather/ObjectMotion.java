package com.falconomad.kweather;

import java.util.Random;

/** Springs, spin and melting. It knows nothing about drawing. The same numbers as in the iPhone app. */
final class ObjectMotion {
    /** Number of floats the shader expects. */
    static final int FLOATS = 56;

    Form from = Form.SUN, to = Form.SUN;
    double morph = 1;
    /** Where the finger holds the sun or the moon. */
    double lightX, lightY;

    private final Random random = new Random();
    private boolean started;
    private double time, spin, spinSpeed, kick, kickSpeed, yaw, yawSpeed, pitch, pitchSpeed;
    private double bolt, nextBolt = 2, boltShape = 0.7, charge, thunder, heat;
    private double shake, nextShake = 3;
    private boolean hasShaken, snapped, loaded, metHinge;
    private double wet = 0.5, wind, cover = 0.5, level = 0.6, dial, ice;
    private double lightSpeedX, lightSpeedY, pullX, pullY;
    private boolean pulls;
    private double presence = 1, presenceSpeed, entrance, entranceSpeed, patience;
    private double angle = Double.NaN, foldSpeed, squeeze;
    private float[] top = new float[3], bottom = {1, 1, 1};
    private double daylight = 1;
    private float fingerX, fingerY;
    private double press, pressTarget;

    void touch(float x, float y) { fingerX = x; fingerY = y; pressTarget = 1; }

    /** Movement in points. `unit` is one unit of the scene in points. */
    void drag(float x, float y, double dx, double dy, double unit) {
        fingerX = x;
        fingerY = y;
        if (to.isLight()) {
            if (!pulls) { pullX = lightX; pullY = lightY; pulls = true; }
            pullX += dx / Math.max(unit, 1);
            pullY -= dy / Math.max(unit, 1);
        }
        pressTarget = 0.35;
        yawSpeed += dx * 0.055;
        pitchSpeed -= dy * 0.03;
        if (to == Form.PINWHEEL) spinSpeed += dx * 0.05;
    }

    void release() { pressTarget = 0; pulls = false; }

    /** True while something moves quickly. Otherwise a lower frame rate looks the same and saves battery. */
    boolean isBusy() {
        if (entrance != 0 || Math.abs(presenceSpeed) > 0.02 || (presence > 0.003 && presence < 0.997)) return true;
        if (morph < 1 || pulls || pressTarget > 0 || bolt > 0.05 || charge > 0.01 || shake > 0.03) return true;
        // Whatever swings stands still for a moment at each end. So its place counts as well as its speed.
        double bouncing = Math.abs(kickSpeed) + Math.abs(kick) * 12;
        double turning = Math.abs(yawSpeed) + Math.abs(pitchSpeed) + (Math.abs(yaw) + Math.abs(pitch)) * 4.7;
        double swinging = Math.abs(lightX) + Math.abs(lightY) + (Math.abs(lightSpeedX) + Math.abs(lightSpeedY)) / 6.8;
        return bouncing > 0.25 || turning > 0.05 || swinging > 0.01 || Math.abs(foldSpeed) > 4;
    }

    /**
     * The eyes are about to close or to open. That takes an eighth of a second, too fast for 30 pictures a second.
     * The beats are those of `mood` in object.frag.glsl. The moon sleeps.
     */
    boolean isBlinking() {
        if (to == Form.MOON || to == Form.MOON_CLOUD) return false;
        return Math.abs(time % 4.7 - 4.3) < 0.2 || Math.abs((time + 2.1) % 11.3 - 3.0) < 0.2;
    }

    /** Drops fall from the cloud. */
    boolean isPouring() { return from == Form.STORM || to == Form.STORM || ((from == Form.RAIN || to == Form.RAIN) && wet > 0.02); }

    /** While nobody can see it: starts the clock again, because after hours the graphics chip can't count its small steps any more. */
    void rest() { if (time > 1800) time = 0; }

    boolean isFlashing() { return bolt > 0.01; }

    void tap() {
        kickSpeed += 7;
        spinSpeed += to == Form.PINWHEEL ? 14 : 5;
        if (to == Form.STORM) strike(1);
    }

    /** The loudness of a new strike, once. 0 if there was none. */
    double takeThunder() { double t = thunder; thunder = 0; return t; }
    /** True once after the cloud has shaken itself, for the drops on the glass. */
    boolean takeShake() { boolean s = hasShaken; hasShaken = false; return s; }
    /** True once after the phone was snapped open, for the vibration. */
    boolean takeSnap() { boolean s = snapped; snapped = false; return s; }

    private void strike(double loudness) {
        thunder = loudness;
        bolt = 1;
        charge = 0;
        kickSpeed += 3;
        // The next one lands somewhere else.
        boltShape = (boltShape + 0.3 + random.nextDouble() * 0.4) % 1;
    }

    static double openness(double angle) { return Sky.smooth(22, 96, angle); }

    /** The hinge as a pair of hands: closing squeezes the object, snapping open lets it burst. */
    private void follow(double hinge, double dt) {
        if (Double.isNaN(hinge)) { angle = Double.NaN; foldSpeed = 0; loaded = false; squeeze *= Math.exp(-dt * 12); return; }
        double before = Double.isNaN(angle) ? hinge : angle, now = before + (hinge - before) * Math.min(1, dt * 18);
        angle = now;
        if (dt <= 0) return;
        foldSpeed += ((now - before) / dt - foldSpeed) * Math.min(1, dt * 20);
        double closing = Math.min(0.35, Math.max(0, -foldSpeed / 900));
        double target = Math.min(1, 1 - Sky.smooth(56, 116, now) + closing) * (to.isLight() ? 0.3 : 1); // light and rock hardly give
        squeeze += (target - squeeze) * Math.min(1, dt * 22);
        if (now < 115) loaded = true;
        if (loaded && now > 140 && foldSpeed > 170) {
            loaded = false;
            snapped = true;
            kickSpeed += 11;
            if (to == Form.STORM) strike(1);
            if (to == Form.SUN) spinSpeed += 7;
        }
        if (to == Form.PINWHEEL) spinSpeed += Math.min(1500, Math.abs(foldSpeed)) * dt * 0.16; // flap to make wind
        if (to == Form.FOG && foldSpeed > 40) kickSpeed += Math.min(1500, foldSpeed) * dt * 0.05; // opening parts the fog
    }

    private void comeAndGo(boolean followsHinge, double hinge, boolean calm, double dt) {
        if (Double.isNaN(hinge) || calm) { presence = 1; presenceSpeed = 0; return; }
        if (followsHinge) {
            double target = openness(hinge);
            if (!metHinge) presence = target;
            presence += (target - presence) * Math.min(1, dt * 9);
        } else {
            presence = 1;
            presenceSpeed = 0;
        }
        metHinge = true;
    }

    /** How far the object is hidden in the fold: 0 in its place, 1 gone. It dips below 0 when it swings past its place. */
    double gone() {
        double away = 1 - presence;
        return entrance > 0 ? Math.max(away, entrance) : away + entrance;
    }

    /** The object has just changed screens. It starts out of sight and rolls into its new place. */
    void enter() { entrance = 1; entranceSpeed = 0; patience = 0.22; presence = 1; presenceSpeed = 0; }

    private void rollIn(double dt, boolean calm) {
        if (calm) { entrance = 0; return; }
        if (patience > 0) { patience -= dt; return; }
        if (entrance == 0) return;
        entranceSpeed += (-entrance * 34 - entranceSpeed * 7.6) * dt;
        entrance += entranceSpeed * dt;
        if (Math.abs(entrance) < 0.002 && Math.abs(entranceSpeed) < 0.02) { entrance = 0; entranceSpeed = 0; }
    }

    private static double clamp(double x) { return Math.min(1, Math.max(0, x)); }

    /**
     * Goes on by `dt` seconds, in steps of a sixtieth. So everything moves in the same way at every pace, also when the pace changes on the way.
     * `hinge` in degrees, NaN on phones that don't fold. `lean` is how far the phone is tilted sideways, -1...1.
     */
    void step(double dt, ObjectInput input, double hinge, boolean followsHinge, double lean) {
        int count = (int) Math.max(1, Math.round(dt * 60));
        for (int i = 0; i < count; i++) advance(dt / count, input, hinge, followsHinge, lean);
    }

    private void advance(double dt, ObjectInput input, double hinge, boolean followsHinge, double lean) {
        time += dt;
        rollIn(dt, input.calm);
        follow(hinge, dt);
        comeAndGo(followsHinge, hinge, input.calm, dt);
        double near5 = Math.min(1, dt * 5);
        if (!started) {
            started = true;
            from = to = input.form;
            top = input.sky.top.clone();
            bottom = input.sky.bottom.clone();
            daylight = input.sky.daylight;
            wet = input.wetness;
            level = input.humidity;
            cover = clamp(input.cloudCover * 1.25);
        }
        if (morph < 1) {
            // Changed its mind: it melts back from where it is, instead of finishing first. Both ways look alike.
            if (input.form == from && from != to) { from = to; to = input.form; morph = 1 - morph; }
            // Somebody else is already waiting.
            double hurry = input.form == to ? 1 : 2;
            morph = input.calm ? 1 : Math.min(1, morph + dt / 0.85 * hurry);
            // The old form is gone. Otherwise the light of a sun that left long ago would still be drawn.
            if (morph == 1) from = to;
        } else if (input.form != to) {
            from = to;
            to = input.form;
            morph = 0;
            kickSpeed += 1.2;
        }

        kickSpeed += (-kick * 150 - kickSpeed * 9) * dt;
        kick = Math.min(1, Math.max(-0.5, kick + kickSpeed * dt));
        yawSpeed += (-yaw * 22 - yawSpeed * 5) * dt;
        pitchSpeed += (-pitch * 26 - pitchSpeed * 6) * dt;
        yaw += yawSpeed * dt;
        pitch += pitchSpeed * dt;

        // The sun follows the finger, ever more slowly the further it goes, and swings back when let go.
        double tx = 0, ty = 0;
        if (pulls) {
            double far = Math.hypot(pullX, pullY), share = 0.46 / (0.46 + far);
            tx = pullX * share;
            ty = pullY * share;
        }
        double stiff = pulls ? 170 : 46, brake = pulls ? 21 : 6.5;
        lightSpeedX += ((tx - lightX) * stiff - lightSpeedX * brake) * dt;
        lightSpeedY += ((ty - lightY) * stiff - lightSpeedY * brake) * dt;
        lightX += lightSpeedX * dt;
        lightY += lightSpeedY * dt;

        double cruise = input.calm ? 0 : to == Form.PINWHEEL ? input.windSpeed * 0.085 : 0.12;
        spinSpeed += (cruise - spinSpeed) * Math.min(1, dt * 0.9);
        spin += spinSpeed * dt;
        // Small numbers stay exact on every graphics chip. After six turns the wheel looks the same.
        if (spin > 12 * Math.PI) spin -= 12 * Math.PI;
        press += (pressTarget - press) * Math.min(1, dt * 12);

        bolt *= Math.exp(-dt * 4);
        if (to == Form.STORM && !input.calm) {
            nextBolt -= dt;
            charge = 1 - Sky.smooth(0.05, 0.9, nextBolt);
            // Lightning often strikes twice. Most of them are silent, so that the thunder stays special.
            if (nextBolt < 0) {
                strike(random.nextDouble() < 0.35 ? 0.3 : 0);
                nextBolt = random.nextDouble() < 0.3 ? 0.5 : 2.6 + random.nextDouble() * 3.4;
            }
        } else {
            charge = 0;
        }
        shake *= Math.exp(-dt * 2.6);
        if (to == Form.RAIN && wet > 0.6 && !input.calm) {
            nextShake -= dt;
            if (nextShake < 0) { shake = 1; hasShaken = true; nextShake = 6 + random.nextDouble() * 4; }
        }
        boolean isAngry = input.isHot && (to == Form.SUN || to == Form.SUN_CLOUD);
        heat += ((isAngry ? 1 : 0) - heat) * Math.min(1, dt * 2.2);

        wet += (input.wetness - wet) * near5;
        double blow = input.calm ? 0 : clamp(input.windSpeed / 65) + lean * 1.1;
        wind += (blow - wind) * near5;
        cover += (clamp(input.cloudCover * 1.25) - cover) * near5;
        ice += ((input.icy ? 1 : 0) - ice) * Math.min(1, dt * 3);
        level += (input.humidity - level) * near5;
        dial += ((input.pressure - 1013) / 28 * 2.2 - dial) * Math.min(1, dt * 3);
        for (int i = 0; i < 3; i++) {
            top[i] += (input.sky.top[i] - top[i]) * (float) near5;
            bottom[i] += (input.sky.bottom[i] - bottom[i]) * (float) near5;
        }
        daylight += (input.sky.daylight - daylight) * near5;
    }

    private static double tilt(Form f) {
        switch (f) {
            case RAIN: return -0.16;
            case STORM: return -0.06;
            case SNOWFLAKE: return 0.18;
            case PINWHEEL: return -0.08;
            case DROP: return -0.04;
            case DIAL: return -0.12;
            default: return 0.06;
        }
    }

    /** Where the object sits in a picture, in pixels from the top left. */
    static final class Spot {
        double x, y, half, width, height, scale = 1;
        /** Everything below this line is water. NaN if there is no lake. */
        double waterline = Double.NaN;
        boolean pressesSideways, lightsScreen = true;
        /** The light of the room is drawn somewhere else. */
        boolean isFigure;
    }

    private static int put(float[] u, int i, double a, double b, double c, double d) {
        u[i] = (float) a; u[i + 1] = (float) b; u[i + 2] = (float) c; u[i + 3] = (float) d;
        return i + 4;
    }

    void uniforms(float[] u, Spot s, ObjectInput input) {
        double base = tilt(from) + (tilt(to) - tilt(from)) * Sky.smooth(0, 1, morph);
        double sway = input.calm ? 0 : Math.sin(time * 0.6) * 0.16, a = input.moonPhase * 2 * Math.PI, gone = gone();
        double line = Double.isNaN(s.waterline) ? -99 : (s.y - s.waterline) / s.half * 1.34;
        int i = 0;
        i = put(u, i, s.half * 2, time, spin, morph);
        i = put(u, i, kick, level, dial, daylight);
        i = put(u, i, bolt, to == Form.RAIN ? Math.min(1, wet + squeeze * 0.6) : wet, wind, cover);
        i = put(u, i, from.ordinal(), to.ordinal(), yaw + sway + gone * 1.5 + Math.sin(time * 30) * shake * 0.30, pitch + base);
        i = put(u, i, top[0], top[1], top[2], 1);
        i = put(u, i, bottom[0], bottom[1], bottom[2], 1);
        i = put(u, i, Math.sin(a), 0.12, -Math.cos(a), 0);
        i = put(u, i, fingerX, fingerY, 0.55, to.isLight() ? 0 : press);
        i = put(u, i, s.x, s.y, s.half, line);
        i = put(u, i, s.pressesSideways ? squeeze : 0, s.pressesSideways ? 0 : squeeze, ice, 0);
        i = put(u, i, lightX, lightY, clamp(gone), 0);
        i = put(u, i, s.width, s.height, 50 * s.scale, s.scale);
        i = put(u, i, -1e6, 1e6, s.lightsScreen ? 0 : 1, s.isFigure ? 1 : 0);
        put(u, i, heat, charge, boltShape, 0);
    }
}
