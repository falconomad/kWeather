package com.falconomad.kweather;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.Bundle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.ViewConfiguration;
import android.view.animation.DecelerateInterpolator;
import android.widget.ImageView;
import android.widget.LinearLayout;

import java.util.List;

/** The big number and the two lines under it. Swipe sideways for the next place. */
final class ReadingView extends LinearLayout {
    private final Model model;
    private final ImageView play;
    private final Ui.Line time, quip, facts;
    private final Number number;
    private final Dots dots;
    private int glassColor, playIcon, playInk;

    ReadingView(Context c) {
        super(c);
        model = Model.get(c);
        setOrientation(VERTICAL);
        setGravity(Gravity.CENTER_HORIZONTAL);
        LinearLayout row = new LinearLayout(c);
        play = new ImageView(c);
        play.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
        int inset = Ui.dp(c, 10);
        play.setPadding(inset, inset, inset, inset);
        play.setOnClickListener(v -> model.togglePlay());
        time = new Ui.Line(c, 15, Ui.SEMIBOLD, 34, 0.7).sides(14);
        time.isButton = true;
        time.setOnClickListener(v -> { if (!model.isNow()) model.backToNow(); });
        row.addView(play, new LayoutParams(Ui.dp(c, 46), Ui.dp(c, 34)));
        LayoutParams p = new LayoutParams(LayoutParams.WRAP_CONTENT, Ui.dp(c, 34));
        p.leftMargin = Ui.dp(c, 6);
        row.addView(time, p);
        addView(row, new LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT));
        number = new Number(c);
        add(number, 112, 2);
        quip = new Ui.Line(c, 20, Ui.BOLD, 25, 0.7);
        add(quip, 25, 2);
        facts = new Ui.Line(c, 15, Ui.MEDIUM, 20, 0.7);
        add(facts, 20, 2);
        dots = new Dots(c);
        add(dots, 16, 2);
    }

    private void add(View v, int height, int space) {
        LayoutParams p = new LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(getContext(), height));
        p.topMargin = Ui.dp(getContext(), space);
        addView(v, p);
    }

    void update(Reading r) {
        Metric m = model.metric;
        Sky sky = r.sky;
        int ink = sky.ink();
        // This is called for every picture while the day plays. So only what has changed is set again.
        int icon = model.isPlaying ? R.drawable.ic_pause : R.drawable.ic_play;
        if (icon != playIcon) {
            playIcon = icon;
            play.setImageResource(icon);
            play.setContentDescription(model.isPlaying ? "Pause" : "Play the day");
        }
        if (ink != playInk) play.setColorFilter(playInk = ink);
        boolean isNow = model.isNow(), isNewGlass = glassColor != sky.glass() || play.getBackground() == null;
        if (isNewGlass) { glassColor = sky.glass(); play.setBackground(Ui.capsule(glassColor)); }
        if (isNewGlass || isNow != (time.getBackground() == null)) time.setBackground(isNow ? null : Ui.capsule(glassColor));
        time.color(ink);
        time.setAlpha(isNow ? 0.6f : 1);
        time.text(label(r));
        Form f = m.form(r);
        boolean castsShadow = f == Form.SUN || f == Form.SUN_CLOUD;
        number.set(m.value(r), m.unit, ink, castsShadow ? Sky.fade(Sky.color(new float[] {sky.top[0] * 0.55f, sky.top[1] * 0.55f, sky.top[2] * 0.55f}), 0.34f) : 0);
        quip.text(m.quip(r)).color(ink);
        facts.text(m.facts(r)).color(ink);
        dots.set(model.places, model.place, ink);
    }

    private String label(Reading r) {
        if (model.isNow()) return "Now";
        boolean isToday = r.forecast.dayIndex(model.now) == r.forecast.dayIndex(model.date());
        return (isToday ? "Today" : r.weekday(model.date())) + " " + r.time(model.date()) + "  ·  Back to now";
    }

    void moveLight(double dx, double dy) { number.light(dx, dy); }

    // Swiping between places

    private float downX, downY;
    private boolean isSwipe;

    @Override public boolean onInterceptTouchEvent(MotionEvent e) {
        if (e.getActionMasked() == MotionEvent.ACTION_DOWN) { downX = e.getX(); downY = e.getY(); isSwipe = false; }
        else if (e.getActionMasked() == MotionEvent.ACTION_MOVE) watch(e);
        return isSwipe;
    }

    private void watch(MotionEvent e) {
        float dx = Math.abs(e.getX() - downX), dy = Math.abs(e.getY() - downY);
        if (!isSwipe && dx > ViewConfiguration.get(getContext()).getScaledTouchSlop() * 1.5f && dx > dy * 1.5f) {
            isSwipe = true;
            getParent().requestDisallowInterceptTouchEvent(true);
        }
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        if (e.getActionMasked() == MotionEvent.ACTION_DOWN) { downX = e.getX(); downY = e.getY(); isSwipe = false; }
        if (e.getActionMasked() == MotionEvent.ACTION_MOVE) watch(e);
        if (e.getActionMasked() == MotionEvent.ACTION_UP && isSwipe) {
            float dx = e.getX() - downX;
            if (Math.abs(dx) > Ui.dp(getContext(), 45) && model.places.size() > 1) {
                SoundBox.get(getContext()).play(dx < 0 ? SoundBox.Sound.NEXT : SoundBox.Sound.BACK, 0.7f);
                Ui.knock(this);
                model.step(dx < 0 ? 1 : -1);
            }
        }
        return true;
    }

    /** The number rolls to its next value, and casts a soft shadow away from the sun. */
    private static final class Number extends View {
        private final Paint paint, small;
        private String text = "", old = "", unit;
        private float roll = 1;
        private int shadow;
        private double lightX, lightY;
        private ValueAnimator animator;

        Number(Context c) {
            super(c);
            paint = Ui.text(c, 112, Ui.SEMIBOLD);
            small = Ui.text(c, 20, Ui.BOLD);
        }

        void set(String value, String unit, int ink, int shadow) {
            boolean isNewUnit = unit == null ? this.unit != null : !unit.equals(this.unit);
            if (value.equals(text) && !isNewUnit && ink == paint.getColor() && shadow == this.shadow) return;
            paint.setColor(ink);
            small.setColor(ink);
            this.shadow = shadow;
            if (!value.equals(text)) {
                old = text;
                text = value;
                setContentDescription(value + (unit == null ? "" : " " + unit));
                if (animator != null) animator.cancel();
                if (!old.isEmpty()) {
                    roll = 0;
                    animator = ValueAnimator.ofFloat(0, 1).setDuration(350);
                    animator.setInterpolator(new DecelerateInterpolator(1.6f));
                    animator.addUpdateListener(a -> { roll = (float) a.getAnimatedValue(); invalidate(); });
                    animator.start();
                }
            }
            this.unit = unit;
            invalidate();
        }

        // Swiping belongs to TalkBack while it is on. So the places are in its menu of actions.

        @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            if (Model.get(getContext()).places.size() < 2) return;
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.next_place, "Next place"));
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.previous_place, "Previous place"));
        }

        @Override public boolean performAccessibilityAction(int action, Bundle arguments) {
            if (action != R.id.next_place && action != R.id.previous_place) return super.performAccessibilityAction(action, arguments);
            Model.get(getContext()).step(action == R.id.next_place ? 1 : -1);
            return true;
        }

        void light(double dx, double dy) { lightX = dx; lightY = dy; if (shadow != 0) invalidate(); }

        @Override protected void onDraw(Canvas canvas) {
            float d = Ui.density(getContext()), size = (text.length() > 3 || unit != null ? 82 : 112) * d;
            paint.setTextSize(size);
            paint.setLetterSpacing(-3 * d / size);
            float gap = unit == null ? 0 : 4 * d, unitWidth = unit == null ? 0 : small.measureText(unit), width = paint.measureText(text) + gap + unitWidth;
            if (width > getWidth()) {
                paint.setTextSize(size * Math.max(0.6f, getWidth() / width));
                width = paint.measureText(text) + gap + unitWidth;
            }
            if (shadow != 0) paint.setShadowLayer(7 * d, (float) (-lightX * 34 * d), (float) ((7 - lightY * 18) * d), shadow);
            else paint.clearShadowLayer();
            Paint.FontMetrics m = paint.getFontMetrics();
            float base = (getHeight() - m.ascent - m.descent) / 2, x = (getWidth() - width) / 2;
            int ink = paint.getColor();
            // Only the digits that change move. The others stay.
            boolean same = old.length() == text.length();
            float at = x;
            for (int i = 0; i < text.length(); i++) {
                String now = text.substring(i, i + 1), before = same ? old.substring(i, i + 1) : "";
                if (roll < 1 && !now.equals(before)) {
                    float step = paint.getTextSize() * 0.35f;
                    if (same) { paint.setColor(Sky.fade(ink, 1 - roll)); canvas.drawText(before, at, base - step * roll, paint); }
                    paint.setColor(Sky.fade(ink, roll));
                    canvas.drawText(now, at, base + step * (1 - roll), paint);
                    paint.setColor(ink);
                } else {
                    canvas.drawText(now, at, base, paint);
                }
                at += paint.measureText(now);
            }
            if (unit != null) canvas.drawText(unit, x + width - unitWidth, base, small);
        }
    }

    /** One dot for each place. */
    private static final class Dots extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private int count, chosen;
        private float shown;
        private long lastDraw;

        Dots(Context c) { super(c); }

        void set(List<Place> places, Place place, int ink) {
            int i = Math.max(0, places.indexOf(place));
            if (count == places.size() && i == chosen && ink == paint.getColor()) return;
            if (count != places.size()) shown = i;
            count = places.size();
            chosen = i;
            paint.setColor(ink);
            invalidate();
        }

        @Override protected void onDraw(Canvas canvas) {
            if (count < 2) return;
            // The same speed on every screen, whether it shows 60 or 120 pictures a second.
            long now = android.os.SystemClock.uptimeMillis();
            shown += (chosen - shown) * (float) (1 - Math.exp(-Math.min(50, now - lastDraw) * 0.0173));
            lastDraw = now;
            if (Math.abs(chosen - shown) < 0.01f) shown = chosen; else postInvalidateOnAnimation();
            float d = Ui.density(getContext()), x = (getWidth() - (count * 6 + 10 + (count - 1) * 6) * d) / 2, y = getHeight() / 2f;
            int ink = paint.getColor();
            for (int i = 0; i < count; i++) {
                float on = Math.max(0, 1 - Math.abs(i - shown)), w = (6 + 10 * on) * d;
                paint.setColor(Sky.fade(ink, 0.25f + 0.75f * on));
                canvas.drawRoundRect(x, y - 3 * d, x + w, y + 3 * d, 3 * d, 3 * d, paint);
                x += w + 6 * d;
            }
            paint.setColor(ink);
        }
    }
}
