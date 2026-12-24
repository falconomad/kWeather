package com.falconomad.kweather;

import android.content.Context;
import android.os.Build;
import android.os.PowerManager;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.widget.FrameLayout;

/**
 * The living object and its light.
 *
 * It draws in two parts. The light fills the screen, but is soft and cheap. The object is sharp and costly, and has a small
 * view of its own inside the scrolling page. So the system moves it together with the text, and scrolling never waits for a drawing.
 */
final class Stage {
    enum Layout { STACK, PAGES, LAKE }

    /** The object's place in the layout. It takes the touches. */
    final Pad pad;
    /** Behind everything, as large as the screen. */
    final LiveView light;
    private final LiveView figure;
    private final Context context;
    private final float density;
    private final Senses senses;
    private final SoundBox sounds;
    private final PowerManager power;

    ObjectInput input = new ObjectInput();
    Particles particles = Particles.NONE;
    Glass glass;
    Layout layout = Layout.STACK;
    /** Height of the fold for a lake, in pixels of the light view. */
    float fold;
    boolean isScrolling;
    /** Called with the place the finger has moved the light to, for the shadow of the big number. */
    interface LightListener { void moved(double dx, double dy); }
    LightListener onLight;

    private final ObjectMotion motion = new ObjectMotion();
    private static final double MARGIN = 1.75 / 1.34;
    private double clock, sinceFigure = 1, sinceLight = 1, sinceCheck = 10;
    private final Pace pace = new Pace();
    /** The rain, snow and stars that are on screen. They follow `particles` softly. */
    private final Particles.Flow flow = new Particles.Flow();
    private double lastX, lastY, lastGone, lastHalf, saidX, saidY;
    private boolean isBlank;
    private Form lastForm;
    private double shaken, poured;
    private Layout lastLayout;
    private int lastWidth;
    /** Pixels per point. It starts modest and gets sharper when the phone has time to spare. */
    private double sharpness = 2;
    private final double sharpest;
    private double gpuTime;
    private int late, early, patience = 45;

    Stage(Context context) {
        this.context = context;
        density = Ui.density(context);
        sharpest = Math.max(1.5, Math.min(3, density));
        sharpness = Math.min(sharpness, sharpest);
        senses = Senses.get(context);
        sounds = SoundBox.get(context);
        power = (PowerManager) context.getSystemService(Context.POWER_SERVICE);
        light = new LiveView(context);
        figure = new LiveView(context);
        pad = new Pad(context);
        pad.setClipChildren(false);
        pad.setClipToPadding(false);
        pad.addView(figure, new FrameLayout.LayoutParams(2, 2));
    }

    // Place. Everything below is in points and measured from the top left of the light view.

    private double x, y, half;
    private final int[] a = new int[2], b = new int[2];

    private void place() {
        pad.getLocationInWindow(a);
        light.getLocationInWindow(b);
        double w = pad.getWidth() / density, h = pad.getHeight() / density;
        half = Math.max(1, Math.min(w, h) / 2);
        x = (a[0] - b[0]) / density + w / 2;
        y = (a[1] - b[1]) / density + h / 2;
        double gone = motion.gone(), hidden = Math.max(0, gone);
        switch (layout) {
            case LAKE:
                // Closing the phone lets the object set into the lake. Opening it is a sunrise.
                half *= 0.92;
                y += gone * (fold / density - y + half * 0.95);
                break;
            case PAGES:
                // Out of the left border when the phone opens.
                x -= gone * (x + half * 0.95);
                half *= 1 - 0.25 * hidden;
                break;
            default:
                // The left border of the open phone is the right border of the closed one. So it comes in from there, in a small arc.
                x += gone * (light.getWidth() / density - x + half * 0.95);
                y -= Math.sin(Math.min(1, hidden) * Math.PI) * half * 0.28;
                half *= 1 - 0.25 * hidden;
        }
    }

    /** The same scene goes on living when the phone folds, so a new screen means: the object has to move house. */
    private void noticeNewScreen() {
        int width = light.getWidth();
        if (lastLayout != null && (lastLayout != layout || Math.abs(lastWidth - width) > 60 * density) && !Double.isNaN(senses.angle)) {
            motion.enter();
            Ui.knock(pad);
            if (Math.abs(lastWidth - width) > 60 * density) sounds.play(width > lastWidth ? SoundBox.Sound.UNFOLD : SoundBox.Sound.FOLD, 0.6f);
        }
        lastLayout = layout;
        lastWidth = width;
    }

    /** Pictures a second that make sense right now. */
    int rate() { return pace.rate(); }
    /** The same for the drops on the glass. None while it is dry. */
    int glassRate() { return glass == null || !glass.isAwake() ? 0 : pace.isSlow() ? 30 : 60; }

    /** Called for every picture of the screen, at most `rate()` times a second. */
    void step(double dt) {
        if (light.getWidth() == 0 || pad.getWidth() < 2 || !pad.isAttachedToWindow()) return;
        noticeNewScreen();
        flow.step(dt, particles, input.calm);
        boolean isWet = input.form == Form.RAIN || input.form == Form.STORM || input.form == Form.SNOWFLAKE || flow.isFalling();
        senses.wantTilt(isWet && !input.calm);
        double lean = isWet ? senses.downX() : 0;
        // After an hour everything in the sky is exactly where it began, so its clock can start again unseen. sky.vert.glsl counts on it.
        if (!input.calm) clock = (clock + dt) % 3600;

        // While the page scrolls, a phone without time to spare keeps the object as it is. It still moves with the page.
        boolean holds = isScrolling && gpuTime > 0.007;
        if (!holds) {
            motion.step(dt, input, senses.angle, layout != Layout.STACK, lean);
            if (motion.takeSnap()) { Ui.knock(pad); splash(10, 0, 0); }
            pour(lean, dt);
            if (motion.takeShake()) splash(7, 0, 0);
            double thunder = motion.takeThunder();
            if (thunder > 0) sounds.play(SoundBox.Sound.THUNDER, (float) thunder, thunder < 1 ? -3 : 0, -1);
        }
        boolean pours = motion.isPouring() && !input.calm && pace.affordsDrops(gpuTime);
        boolean isLively = motion.isBusy() || pours || (!input.calm && (input.form == Form.PINWHEEL || motion.isBlinking()));
        pace(isLively, dt);
        place();
        if (onLight != null && Math.abs(motion.lightX - saidX) + Math.abs(motion.lightY - saidY) > 0.003) onLight.moved(saidX = motion.lightX, saidY = motion.lightY);

        if (layout == Layout.LAKE) {
            // The lake mirrors the object, so there both are drawn in one picture.
            figure.setVisibility(View.INVISIBLE);
            if (!holds) drawWhole();
        } else {
            figure.setVisibility(View.VISIBLE);
            sinceLight += dt;
            if (needsLight()) drawLight();
            sinceFigure += dt;
            moveFigure();
            if (!holds && (sinceFigure > 0.030 || (isLively && !isScrolling))) drawFigure();
        }
    }

    private ObjectMotion.Spot spot(double cx, double cy, double width, double height, double scale) {
        ObjectMotion.Spot s = new ObjectMotion.Spot();
        s.x = cx * scale;
        s.y = cy * scale;
        s.half = half * scale;
        s.width = Math.round(width * scale);
        s.height = Math.round(height * scale);
        s.scale = scale;
        s.pressesSideways = layout == Layout.PAGES;
        return s;
    }

    private void drawWhole() {
        double w = light.getWidth() / density, h = light.getHeight() / density;
        ObjectMotion.Spot s = spot(x, y, w, h, sharpness);
        s.waterline = fold / density * sharpness;
        float[] u = new float[ObjectMotion.FLOATS];
        motion.uniforms(u, s, input);
        isBlank = false;
        light.setAlpha(1);
        Rain rain = new Rain();
        light.paint(sharpness, (p, pw, ph) -> { p.object(u); rain.draw(p); }, this::adapt);
    }

    /** Rain needs every frame, and so does light that moves. At rest ten times a second is plenty for rays that drift as slowly as clouds. */
    private boolean needsLight() {
        double lx = x + motion.lightX * 100, ly = y + motion.lightY * 100, gone = motion.gone();
        boolean moves = Math.abs(lx - lastX) + Math.abs(ly - lastY) + Math.abs(gone - lastGone) * 100 + Math.abs(half - lastHalf) >= 0.25;
        if (!moves && !flow.isFalling() && motion.morph >= 1 && !motion.isFlashing() && sinceLight <= 0.098) return false;
        lastX = lx;
        lastY = ly;
        lastGone = gone;
        lastHalf = half;
        return true;
    }

    private static boolean shines(Form f) { return f.isLight() || f == Form.STORM; }

    private void drawLight() {
        boolean shines = shines(motion.from) || shines(motion.to), isEmpty = !shines && flow.isEmpty();
        if (isEmpty && isBlank) { sinceLight = 0; return; }       // nothing to see, nothing to pay for
        light.setAlpha(isEmpty ? 0 : 1);
        double w = light.getWidth() / density, h = light.getHeight() / density;
        // Light alone is so soft that one pixel per point is enough. Stars and rain need a little more.
        double scale = flow.isEmpty() ? 1 : 1.5;
        float[] u = new float[ObjectMotion.FLOATS];
        motion.uniforms(u, spot(x, y, w, h, scale), input);
        Rain rain = new Rain();
        if (light.paint(scale, (p, pw, ph) -> { if (shines) p.light(u); rain.draw(p); }, null)) {
            sinceLight = 0;
            isBlank = isEmpty;
        }
    }

    /** What falls or twinkles, as it was when the picture was ordered. */
    private final class Rain {
        final float rain = (float) flow.rain, snow = (float) flow.snow, stars = (float) flow.stars, wind = (float) flow.wind;
        final float width = light.getWidth() / density, height = light.getHeight() / density, time = (float) clock, lean = (float) senses.lean;
        void draw(Painter p) {
            if (stars > 0) p.particles(0, Particles.STARS, width, height, time, lean, wind, stars);
            p.particles(1, rain, width, height, time, lean, wind, stars);
            p.particles(2, snow, width, height, time, lean, wind, stars);
        }
    }

    private void moveFigure() {
        int side = (int) Math.ceil(Math.min(pad.getWidth(), pad.getHeight()) * MARGIN);
        FrameLayout.LayoutParams p = (FrameLayout.LayoutParams) figure.getLayoutParams();
        if (p.width != side) { p.width = p.height = side; figure.setLayoutParams(p); }
        // Whole pixels, because between two of them everything would look soft.
        figure.setTranslationX(Math.round((x * density + b[0] - a[0]) - side / 2f));
        figure.setTranslationY(Math.round((y * density + b[1] - a[1]) - side / 2f));
    }

    private void drawFigure() {
        double side = figure.getWidth() / density, top = y - side / 2;
        // Scrolled away: nothing to draw.
        if (side < 4 || top > light.getHeight() / density || top + side < 0) return;
        ObjectMotion.Spot s = spot(side / 2, side / 2, side, side, sharpness);
        s.isFigure = true;
        float[] u = new float[ObjectMotion.FLOATS];
        motion.uniforms(u, s, input);
        if (figure.paint(sharpness, (p, w, h) -> p.object(u), this::adapt)) sinceFigure = 0;
    }

    /** Tells `Pace` what is going on. */
    private void pace(boolean isLively, double dt) {
        sinceCheck += dt;
        if (sinceCheck > 2) {
            sinceCheck = 0;
            pace.heat = Build.VERSION.SDK_INT >= 29 ? power.getCurrentThermalStatus() : 0;
            pace.saves = power.isPowerSaveMode() || pace.heat >= PowerManager.THERMAL_STATUS_SEVERE;
            sharpness = Math.min(sharpness, pace.sharpest(sharpest));
        }
        if (isScrolling || input.form != lastForm || motion.gone() != 0) pace.wake();
        lastForm = input.form;
        pace.step(dt, isLively, isScrolling, flow.isFalling());
    }

    /** Keeps the animation smooth on slower phones, and makes it sharper on faster ones. */
    private void adapt(double seconds) {
        gpuTime = gpuTime == 0 ? seconds : gpuTime * 0.9 + seconds * 0.1;
        double turn = 1.0 / Math.max(pace.rate(), 1), sharpest = pace.sharpest(this.sharpest);
        late = seconds > turn * 0.7 ? late + 1 : 0;
        // A sharper picture has more pixels. It only gets one if that would still be ready in good time.
        double next = Math.min(sharpest, sharpness + 0.5), cost = seconds * (next * next) / (sharpness * sharpness);
        early = cost < 1 / 60.0 * 0.6 ? early + 1 : 0;
        if (late > 20 && sharpness > 1.25) {
            sharpness = Math.max(1.25, sharpness - 0.5);
            // Twice as long after every setback, so it never swings to and fro.
            patience = Math.min(20_000, Math.max(900, patience * 2));
        } else if (early > patience && sharpness < sharpest && pace.maySharpen()) {
            sharpness = next;
        } else {
            return;
        }
        late = early = 0;
    }

    // Water on the glass

    private void splash(int count, double vx, double vy) {
        if (glass == null || (input.form != Form.RAIN && input.form != Form.STORM)) return;
        glass.splash(x, y, vx, vy, count);
    }

    /** Tilting the phone pours water out of the cloud, across the glass to the lower side. */
    private void pour(double lean, double dt) {
        senses.settle(lean, dt);
        double change = lean - poured;
        if (Math.abs(change) <= 0.14) return;
        poured = lean;
        // Only when tilting further, not on the way back to upright.
        if (Math.abs(lean) > 0.18 && change * lean > 0) splash(5, lean * 900, 420);
    }

    // Touch

    final class Pad extends FrameLayout {
        private VelocityTracker speed;
        private float downX, downY, px, py;
        private boolean drags, decided;
        private final int slop;

        Pad(Context c) {
            super(c);
            slop = ViewConfiguration.get(c).getScaledTouchSlop();
            setClickable(true);
        }

        private float sceneX(float vx) { return (float) (((vx + a[0] - b[0]) / density - x) / half * 1.34); }
        private float sceneY(float vy) { return (float) ((y - (vy + a[1] - b[1]) / density) / half * 1.34); }

        @Override public boolean onTouchEvent(MotionEvent e) {
            pace.wake();
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: {
                    downX = px = e.getX();
                    downY = py = e.getY();
                    drags = decided = false;
                    speed = VelocityTracker.obtain();
                    speed.addMovement(e);
                    motion.touch(sceneX(downX), sceneY(downY));
                    // Up and down still scrolls the page, except on the object itself when it is something you hold.
                    boolean isHeld = input.form == Form.SUN || input.form == Form.MOON || input.form == Form.RAIN || input.form == Form.STORM;
                    if (isHeld && Math.hypot(sceneX(downX), sceneY(downY)) < 0.62 * 1.34) hold();
                    return true;
                }
                case MotionEvent.ACTION_MOVE: {
                    speed.addMovement(e);
                    float dx = e.getX() - downX, dy = e.getY() - downY;
                    if (!drags && Math.hypot(dx, dy) > slop) {
                        if (decided || Math.abs(dx) > Math.abs(dy)) { hold(); drags = true; px = e.getX(); py = e.getY(); }
                    }
                    if (drags) {
                        float mx = (e.getX() - px) / density, my = (e.getY() - py) / density;
                        motion.drag(sceneX(e.getX()), sceneY(e.getY()), mx, my, half / 1.34);
                        px = e.getX();
                        py = e.getY();
                        // Shaking the cloud throws water across the screen, the way you move it.
                        shaken += Math.hypot(mx, my);
                        if (shaken > 26) {
                            shaken = 0;
                            speed.computeCurrentVelocity(1000);
                            splash(2, speed.getXVelocity() / density, speed.getYVelocity() / density);
                            if (input.form == Form.RAIN || input.form == Form.STORM) sounds.play(SoundBox.Sound.PLINK, 0.5f);
                        }
                    }
                    return true;
                }
                case MotionEvent.ACTION_UP:
                    if (drags) {
                        speed.addMovement(e);
                        speed.computeCurrentVelocity(1000);
                        double vx = speed.getXVelocity() / density, vy = speed.getYVelocity() / density;
                        if (Math.hypot(vx, vy) > 450) splash(9, vx, vy);
                    } else {
                        performClick();
                    }
                    end();
                    return true;
                default:
                    if (e.getActionMasked() == MotionEvent.ACTION_CANCEL) end();
                    return true;
            }
        }

        private void hold() { decided = true; getParent().requestDisallowInterceptTouchEvent(true); }

        private void end() {
            motion.release();
            shaken = 0;
            if (speed != null) speed.recycle();
            speed = null;
        }

        @Override public boolean performClick() {
            super.performClick();
            motion.tap();
            // The storm answers with its own lightning.
            if (input.form != Form.STORM) sounds.voice(input.form, input.isHot, 1);
            splash(9, 0, 0);
            Ui.knock(this);
            return true;
        }
    }

    void sleep() { senses.wantTilt(false); }
    /** The app has left the screen. */
    void rest() { motion.rest(); }
}
