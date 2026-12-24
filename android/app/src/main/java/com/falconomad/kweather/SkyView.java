package com.falconomad.kweather;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;
import android.view.View;

/** The sky behind everything. It fades from one weather to the next. */
final class SkyView extends View {
    private final Paint paint = new Paint(Paint.DITHER_FLAG);
    private Sky from = Sky.WAITING, to = Sky.WAITING, shown = Sky.WAITING;
    private ValueAnimator animator;
    private long lastFollow;

    SkyView(Context c) { super(c); }

    void show(Sky sky, boolean gently) {
        if (sky.sameAs(to) && (shown.sameAs(to) || (animator != null && animator.isRunning()))) return;
        if (animator != null) animator.cancel();
        from = shown;
        to = sky;
        if (!gently || getWidth() == 0) { shown = sky; fit(); return; }
        animator = ValueAnimator.ofFloat(0, 1).setDuration(600);
        animator.addUpdateListener(a -> {
            float t = (float) a.getAnimatedValue();
            shown = new Sky(Sky.blend(from.top, to.top, t), Sky.blend(from.bottom, to.bottom, t), to.daylight);
            fit();
        });
        animator.start();
    }

    /**
     * For every picture while the day plays. At a full hour the weather may be another one, and then its colour would jump.
     * So the sky follows a little behind.
     */
    void follow(Sky sky) {
        if (animator != null) animator.cancel();
        long now = System.nanoTime();
        shown = close(shown, sky, (now - lastFollow) / 1e9);
        lastFollow = now;
        to = sky;
        fit();
    }

    /** The colours after `dt` seconds on the way to a goal that may move as well. */
    static Sky close(Sky from, Sky goal, double dt) {
        float share = (float) (1 - Math.exp(-Math.min(0.05, dt) * 14));
        Sky next = new Sky(Sky.blend(from.top, goal.top, share), Sky.blend(from.bottom, goal.bottom, share), goal.daylight);
        return next.sameAs(goal) ? goal : next;
    }

    private void fit() {
        paint.setShader(new LinearGradient(0, 0, 0, getHeight() * 0.72f, shown.topColor(), shown.bottomColor(), Shader.TileMode.CLAMP));
        invalidate();
    }

    @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) { super.onSizeChanged(w, h, oldW, oldH); fit(); }
    @Override protected void onDraw(Canvas canvas) { canvas.drawRect(0, 0, getWidth(), getHeight(), paint); }
}
