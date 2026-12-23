package com.falconomad.kweather;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.ImageView;

/** Small tools for all screens. Sizes are in points, like on the iPhone, and become pixels here. */
final class Ui {
    private Ui() {}

    static final int MEDIUM = 0, SEMIBOLD = 1, BOLD = 2;
    private static final Typeface[] FONTS = new Typeface[3];

    static float density(Context c) { return c.getResources().getDisplayMetrics().density; }
    static int dp(Context c, double v) { return (int) Math.round(v * density(c)); }

    static Typeface font(Context c, int weight) {
        if (FONTS[weight] == null) {
            String[] files = {"nunito600", "nunito700", "nunito800"};
            try { FONTS[weight] = Typeface.createFromAsset(c.getAssets(), "fonts/" + files[weight] + ".ttf"); }
            catch (RuntimeException e) { FONTS[weight] = Typeface.create("sans-serif-medium", Typeface.NORMAL); }
        }
        return FONTS[weight];
    }

    static Paint text(Context c, double size, int weight) {
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG);
        p.setTypeface(font(c, weight));
        p.setTextSize((float) size * density(c));
        p.setFontFeatureSettings("tnum");
        return p;
    }

    static GradientDrawable capsule(int color) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(color);
        d.setCornerRadius(10_000);
        return d;
    }

    static void tick(View v) { v.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK); }
    static void knock(View v) { v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY); }

    static ImageView icon(Context c, int drawable, double size) {
        ImageView v = new ImageView(c);
        v.setImageResource(drawable);
        v.setScaleType(ImageView.ScaleType.FIT_CENTER);
        int p = dp(c, (44 - size) / 2);
        v.setPadding(p, p, p, p);
        return v;
    }

    /** One line of text that gets smaller before it gets cut off. */
    static final class Line extends View {
        private final Paint paint;
        private final float size, height, least;
        private String text = "";
        /** 0 left, 0.5 centre, 1 right. */
        float align = 0.5f;
        private float sides;
        boolean isButton, isChosen;

        Line(Context c, double size, int weight, double height, double least) {
            super(c);
            paint = Ui.text(c, size, weight);
            this.size = paint.getTextSize();
            this.height = (float) height * density(c);
            this.least = (float) least;
        }

        Line sides(double points) { sides = (float) points * density(getContext()); return this; }
        Line align(float a) { align = a; return this; }

        Line text(String t) {
            if (t.equals(text)) return this;
            text = t;
            setContentDescription(t);
            // While the day plays the time changes with every picture, but rarely its width. Only that concerns the rest of the screen.
            if (getLayoutParams() == null || (getLayoutParams().width != android.view.ViewGroup.LayoutParams.MATCH_PARENT && wanted() != asked)) requestLayout();
            invalidate();
            return this;
        }

        Line color(int c) {
            if (paint.getColor() != c) { paint.setColor(c); invalidate(); }
            return this;
        }

        private int asked = -1;
        private int wanted() {
            paint.setTextSize(size);
            return (int) Math.ceil(paint.measureText(text) + sides * 2);
        }

        @Override protected void onMeasure(int w, int h) {
            asked = wanted();
            setMeasuredDimension(resolveSize(asked, w), resolveSize((int) height, h));
        }

        @Override protected void onDraw(Canvas canvas) {
            paint.setTextSize(size);
            float room = getWidth() - sides * 2, width = paint.measureText(text);
            if (width > room && width > 0) {
                paint.setTextSize(size * Math.max(least, room / width));
                width = paint.measureText(text);
            }
            String shown = text;
            while (width > room + 1 && shown.length() > 2) {
                shown = shown.substring(0, shown.length() - 2) + "…";
                width = paint.measureText(shown);
            }
            Paint.FontMetrics m = paint.getFontMetrics();
            canvas.drawText(shown, sides + (room - width) * align, (getHeight() - m.ascent - m.descent) / 2, paint);
        }

        @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.setClassName(isButton ? "android.widget.Button" : "android.widget.TextView");
            info.setSelected(isChosen);
        }
    }
}
