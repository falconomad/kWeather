package com.falconomad.kweather;

import android.content.Context;
import android.view.MotionEvent;
import android.view.View;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Random;

/** Water drops on the glass, above the whole app. It sleeps until something splashes. */
final class Glass extends LiveView {
    Sky sky = Sky.WAITING;
    boolean calm;
    private static final int LIMIT = 64;
    private static final double FLIGHT = 0.26;
    private final Random random = new Random();
    private final List<Drop> drops = new ArrayList<>();
    private final Senses senses;
    private double downX, downY = 1;

    private double between(double a, double b) { return a + random.nextDouble() * (b - a); }

    private final class Drop {
        double fromX, fromY, toX, toY, x, y, vx, vy, radius, age, sinceBead;
        double seed = random.nextDouble(), wait = between(0.25, 1.3), life = between(4, 6.5);
    }

    Glass(Context context) {
        super(context);
        senses = Senses.get(context);
        setVisibility(View.GONE);
    }

    @Override public boolean onTouchEvent(MotionEvent e) { return false; }
    boolean isAwake() { return !drops.isEmpty(); }

    /** From a point, in points. A speed of zero scatters the drops all around, anything else throws them that way. */
    void splash(double x, double y, double vx, double vy, int count) {
        View parent = (View) getParent();
        if (calm || parent == null || parent.getWidth() == 0) return;
        double width = parent.getWidth() / Ui.density(getContext()), height = parent.getHeight() / Ui.density(getContext()), speed = Math.hypot(vx, vy);
        boolean thrown = speed > 60;
        for (int i = 0; i < count; i++) {
            double angle = thrown ? Math.atan2(vy, vx) + between(-0.55, 0.55) : between(0, 2 * Math.PI);
            // The harder the throw, the further across the screen they land.
            double far = (thrown ? Math.min(Math.max(width, height) * 0.85, 90 + speed * 0.42) : 210) * Math.sqrt(between(0.25, 1));
            Drop d = new Drop();
            d.fromX = x;
            d.fromY = y;
            d.toX = Math.min(Math.max(x + Math.cos(angle) * far, 10), width - 10);
            d.toY = Math.min(Math.max(y + Math.sin(angle) * far, 40), height - 20);
            d.radius = i % 3 == 0 ? between(14, 23) : between(4, 11);
            d.age = -i * 0.018;
            drops.add(d);
        }
        // Water that is already there gets carried along.
        if (thrown) for (Drop d : drops) if (d.age > FLIGHT) { d.vx += vx * 0.22; d.vy += vy * 0.22; }
        while (drops.size() > LIMIT) drops.remove(0);
        setVisibility(View.VISIBLE);
    }

    void step(double dt) {
        if (drops.isEmpty()) return;
        // Tilt the phone and the water runs where gravity takes it.
        downX += (senses.downX() - downX) * Math.min(1, dt * 8);
        downY += (senses.downY() - downY) * Math.min(1, dt * 8);
        double pull = Math.hypot(downX, downY), width = getWidth() / Ui.density(getContext()), height = getHeight() / Ui.density(getContext());
        List<Drop> beads = new ArrayList<>();
        for (Iterator<Drop> all = drops.iterator(); all.hasNext(); ) {
            Drop d = all.next();
            d.age += dt;
            if (d.age < FLIGHT) {
                double t = Math.max(0, d.age / FLIGHT), ease = 1 - (1 - t) * (1 - t);
                d.x = d.fromX + (d.toX - d.fromX) * ease;
                d.y = d.fromY + (d.toY - d.fromY) * ease;
                continue;
            }
            // Small drops cling to the glass. Heavy ones let go after a moment.
            double weight = Math.max(0, d.radius * pull - (d.age < d.wait ? 30 : 11.5)) * 26;
            d.vx += (downX * weight - d.vx) * Math.min(1, dt * 2.4);
            d.vy += (downY * weight - d.vy) * Math.min(1, dt * 2.4);
            double fast = Math.hypot(d.vx, d.vy);
            if (fast > 1) {
                double wander = Math.sin((d.x + d.y) * 0.045 + d.seed * 9) * 0.12;
                d.x += (d.vx - d.vy * wander) * dt;
                d.y += (d.vy + d.vx * wander) * dt;
                d.radius -= fast * dt * 0.010;
                // A running drop leaves small beads behind.
                d.sinceBead += fast * dt;
                if (d.radius > 8 && d.sinceBead > 17) {
                    d.sinceBead = 0;
                    Drop bead = new Drop();
                    double behind = d.radius * 1.2 / fast;
                    bead.x = bead.fromX = bead.toX = d.x - d.vx * behind;
                    bead.y = bead.fromY = bead.toY = d.y - d.vy * behind;
                    bead.radius = between(1.6, 3.6);
                    bead.life = between(1.6, 3);
                    bead.age = FLIGHT;
                    beads.add(bead);
                }
            }
            if (d.age > d.life || d.radius < 1.2 || (width > 0 && (d.x < -40 || d.y < -40 || d.x > width + 40 || d.y > height + 40))) all.remove();
        }
        if (drops.size() + beads.size() <= LIMIT) drops.addAll(beads);

        float[] data = new float[LIMIT * 8];
        int n = 0;
        for (Drop d : drops) {
            if (d.age <= 0 || n >= LIMIT) continue;
            double landed = d.age - FLIGHT, size = landed < 0 ? 0.35 + 0.45 * (d.age / FLIGHT) : 1 - 0.20 * Math.exp(-landed * 12) * Math.cos(landed * 24);
            double fast = Math.hypot(d.vx, d.vy), wx = fast > 24 ? d.vx : downX, wy = fast > 24 ? d.vy : downY;
            int i = n++ * 8;
            data[i] = (float) d.x;
            data[i + 1] = (float) d.y;
            data[i + 2] = (float) (d.radius * size);
            data[i + 3] = (float) (1.03 + Math.min(0.45, fast / 380));
            data[i + 4] = (float) Math.min(1, Math.max(0, (d.life - d.age) / 0.8));
            data[i + 5] = (float) d.seed;
            data[i + 6] = (float) Math.atan2(-wx, wy);
        }
        int count = n;
        Sky colours = sky;
        paint(Math.min(3, Ui.density(getContext())), (p, w, h) -> p.drops(data, count, (float) width, (float) height, colours), null);
        // Gone completely, so that it takes no memory while it is dry.
        if (drops.isEmpty()) setVisibility(View.GONE);
    }
}
