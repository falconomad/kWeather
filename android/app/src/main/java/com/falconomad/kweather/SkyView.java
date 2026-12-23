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

    SkyView(Context c) { super(c); }

    void show(Sky sky, boolean gently) {
        if (sky.sameAs(to)) return;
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

    private void fit() {
        paint.setShader(new LinearGradient(0, 0, 0, getHeight() * 0.72f, shown.topColor(), shown.bottomColor(), Shader.TileMode.CLAMP));
        invalidate();
    }

    @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) { super.onSizeChanged(w, h, oldW, oldH); fit(); }
    @Override protected void onDraw(Canvas canvas) { canvas.drawRect(0, 0, getWidth(), getHeight(), paint); }
}
