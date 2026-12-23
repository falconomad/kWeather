package com.falconomad.kweather;

import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Build;
import android.view.Surface;

/** Which way is down, and how far a folding phone is open. Each sensor only runs while somebody needs it. */
final class Senses implements SensorEventListener {
    private static Senses shared;
    static Senses get(Context context) {
        if (shared == null) shared = new Senses(context.getApplicationContext());
        return shared;
    }

    private final SensorManager manager;
    private final Sensor gravity, hinge;
    private boolean wantsTilt, wantsHinge;
    private float gx, gy = 1;
    /** Degrees, 180 is flat. NaN on phones that don't fold. */
    double angle = Double.NaN;
    /** How far the rain leans on screen, smoothed: -1 to the left, 1 to the right. */
    double lean;
    /** How the screen is turned: Surface.ROTATION_... */
    int rotation;

    private Senses(Context context) {
        manager = (SensorManager) context.getSystemService(Context.SENSOR_SERVICE);
        Sensor g = manager.getDefaultSensor(Sensor.TYPE_GRAVITY);
        gravity = g != null ? g : manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
        hinge = Build.VERSION.SDK_INT >= 30 ? manager.getDefaultSensor(Sensor.TYPE_HINGE_ANGLE) : null;
    }

    void wantTilt(boolean on) {
        if (on == wantsTilt || gravity == null) return;
        wantsTilt = on;
        if (on) manager.registerListener(this, gravity, 50_000);
        else { manager.unregisterListener(this, gravity); gx = 0; gy = 1; }
    }

    void wantHinge(boolean on) {
        if (on == wantsHinge || hinge == null) return;
        wantsHinge = on;
        if (on) manager.registerListener(this, hinge, SensorManager.SENSOR_DELAY_GAME);
        else { manager.unregisterListener(this, hinge); angle = Double.NaN; }
    }

    @Override public void onSensorChanged(SensorEvent e) {
        if (e.sensor == hinge) { angle = e.values[0]; return; }
        // Right and down are positive. Lying flat gives a short arrow.
        gx = -e.values[0] / SensorManager.GRAVITY_EARTH;
        gy = e.values[1] / SensorManager.GRAVITY_EARTH;
    }

    @Override public void onAccuracyChanged(Sensor sensor, int accuracy) { }

    double downX() { return rotation == Surface.ROTATION_90 ? gy : rotation == Surface.ROTATION_270 ? -gy : rotation == Surface.ROTATION_180 ? -gx : gx; }
    double downY() { return rotation == Surface.ROTATION_90 ? -gx : rotation == Surface.ROTATION_270 ? gx : rotation == Surface.ROTATION_180 ? -gy : gy; }
    void settle(double target, double dt) { lean += (target - lean) * Math.min(1, dt * 7); }
}
