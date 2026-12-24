package com.falconomad.kweather;

import android.content.Context;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.ScrollView;

/** The main screen, for every kind of phone: folded, open, upright or on its side. */
final class HomeView extends FrameLayout implements Choreographer.FrameCallback {
    interface Host { void showPlaces(); void askForLocation(); void openSettings(); }

    private final Model model;
    private final Host host;
    private final SkyView sky;
    private final Stage stage;
    private final Glass glass;
    private final FrameLayout page;
    private final Senses senses;

    // Rebuilt for each kind of screen
    private Stage.Layout layout;
    private boolean isLow;
    private int builtWidth, builtHeight;
    private Ui.Line placeName;
    private ImageView placeArrow, search;
    private ReadingView reading;
    private CurveView curve;
    private TabsView tabs;
    private DaysView days;
    private ScrollView scroll;
    private View divider;

    private LinearLayout waiting;
    private boolean isAwake, isCovered;
    private boolean calm;
    private long lastPlay, lastStage, lastGlass;
    private int top, bottom, left, right;

    HomeView(Context c, Host host) {
        super(c);
        this.host = host;
        model = Model.get(c);
        senses = Senses.get(c);
        sky = new SkyView(c);
        stage = new Stage(c);
        glass = new Glass(c);
        stage.glass = glass;
        stage.onLight = (dx, dy) -> { if (reading != null) reading.moveLight(dx, dy); };
        page = new FrameLayout(c);
        page.setClipChildren(false);
        LayoutParams full = new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT);
        addView(sky, full);
        addView(stage.light, full);
        addView(page, full);
        addView(glass, full);
    }

    void insets(int left, int top, int right, int bottom) {
        if (left == this.left && top == this.top && right == this.right && bottom == this.bottom) return;
        this.left = left; this.top = top; this.right = right; this.bottom = bottom;
        page.setPadding(left, top, right, bottom);
        builtWidth = 0;
        requestLayout();
    }

    // Layout

    private int dp(double v) { return Ui.dp(getContext(), v); }

    @Override protected void onMeasure(int w, int h) {
        int width = MeasureSpec.getSize(w), height = MeasureSpec.getSize(h);
        if (width > 0 && height > 0 && model.reading != null) fit(width - left - right, height - top - bottom);
        super.onMeasure(w, h);
    }

    /** A phone that is folded across and stands on the table: its lower half becomes a lake. */
    private boolean isStanding(int width, int height) {
        return !Double.isNaN(senses.angle) && senses.angle > 50 && senses.angle < 145 && height > width * 1.7;
    }

    private void fit(int width, int height) {
        float d = Ui.density(getContext());
        boolean isWide = width > height || width / d >= 600;
        Stage.Layout wanted = isStanding(width, height) ? Stage.Layout.LAKE : isWide ? Stage.Layout.PAGES : Stage.Layout.STACK;
        boolean low = height / d <= 540;
        if (wanted == layout && low == isLow && width == builtWidth && height == builtHeight) return;
        layout = wanted;
        isLow = low;
        builtWidth = width;
        builtHeight = height;
        build(width, height);
        update();
    }

    private static void free(View v) { if (v.getParent() != null) ((ViewGroup) v.getParent()).removeView(v); }

    private LinearLayout column() {
        LinearLayout v = new LinearLayout(getContext());
        v.setOrientation(LinearLayout.VERTICAL);
        v.setClipChildren(false);
        v.setClipToPadding(false);
        return v;
    }

    private static LinearLayout.LayoutParams at(int width, int height, float weight) { return new LinearLayout.LayoutParams(width, height, weight); }
    private static final int FILL = LayoutParams.MATCH_PARENT, WRAP = LayoutParams.WRAP_CONTENT;

    private void build(int width, int height) {
        Context c = getContext();
        free(stage.pad);
        page.removeAllViews();
        waiting = null;
        stage.layout = layout;
        stage.isScrolling = false;
        reading = new ReadingView(c);
        curve = new CurveView(c);
        divider = null;
        tabs = new TabsView(c, layout == Stage.Layout.PAGES);
        View header = header();
        switch (layout) {
            case PAGES: page.addView(pages(header, width), new LayoutParams(FILL, FILL)); break;
            case LAKE: page.addView(lake(header, height), new LayoutParams(FILL, FILL)); break;
            default: page.addView(stack(header, width, height), new LayoutParams(FILL, FILL));
        }
    }

    /** Every normal phone. The object takes whatever height the text and the curve leave over. */
    private View stack(View header, int width, int height) {
        int side = Math.max(dp(170), Math.min(Math.min(width - dp(40), height - dp(455)), dp(460)));
        LinearLayout first = column();
        first.setPadding(dp(20), 0, dp(20), 0);
        first.addView(header, at(FILL, dp(44), 0));
        first.addView(space(), at(FILL, 0, 1));
        LinearLayout.LayoutParams p = at(side, side, 0);
        p.gravity = Gravity.CENTER_HORIZONTAL;
        first.addView(stage.pad, p);
        first.addView(space(), at(FILL, 0, 1));
        numbers(first);
        LinearLayout.LayoutParams t = at(FILL, dp(44), 0);
        t.topMargin = dp(6);
        t.leftMargin = t.rightMargin = -dp(20);
        first.addView(tabs, t);
        LinearLayout all = column();
        all.addView(first, at(FILL, Math.max(dp(585), height - dp(40)), 0));
        scroll = scroller(all);
        days = new DaysView(getContext(), 26, () -> scroll.smoothScrollTo(0, 0));
        LinearLayout.LayoutParams q = at(FILL, WRAP, 0);
        q.leftMargin = q.rightMargin = dp(20);
        all.addView(days, q);
        return scroll;
    }

    private void numbers(LinearLayout into) {
        into.addView(reading, at(FILL, WRAP, 0));
        LinearLayout.LayoutParams p = at(FILL, dp(96), 0);
        p.topMargin = dp(8);
        into.addView(curve, p);
    }

    /** An open folding phone, a tablet, or any phone on its side: the object on the left, the numbers on the right, all tabs below. */
    private View pages(View header, int width) {
        LinearLayout all = column(), halves = new LinearLayout(getContext()), leftPage = column(), rightPage = column();
        halves.setClipChildren(false);
        LinearLayout.LayoutParams h = at(FILL, dp(44), 0);
        h.leftMargin = h.rightMargin = dp(20);
        leftPage.addView(header, h);
        leftPage.addView(stage.pad, at(FILL, 0, 1));
        halves.addView(leftPage, at(width / 2, FILL, 0));
        rightPage.setPadding(dp(20), 0, dp(20), 0);
        if (!isLow) {
            // The value and the curve stay where they are. Only the days scroll.
            rightPage.addView(space(), at(FILL, dp(10), 0));
            numbers(rightPage);
            divider = new View(getContext());
            LinearLayout.LayoutParams p = at(FILL, Math.max(1, dp(1)), 0);
            p.topMargin = p.bottomMargin = dp(10);
            rightPage.addView(divider, p);
            days = new DaysView(getContext(), 0, () -> { });
            scroll = scroller(days);
            rightPage.addView(scroll, at(FILL, 0, 1));
        } else {
            LinearLayout inside = column();
            inside.setPadding(0, dp(12), 0, 0);
            numbers(inside);
            scroll = scroller(inside);
            days = new DaysView(getContext(), 26, () -> scroll.smoothScrollTo(0, 0));
            inside.addView(days, at(FILL, WRAP, 0));
            rightPage.addView(scroll, at(FILL, FILL, 1));
        }
        halves.addView(rightPage, at(0, FILL, 1));
        all.addView(halves, at(FILL, 0, 1));
        LinearLayout.LayoutParams t = at(FILL, dp(44), 0);
        t.setMargins(dp(12), dp(8), dp(12), dp(8));
        all.addView(tabs, t);
        return all;
    }

    /** A small folding phone that stands half open: the object floats above the fold, and the lower half is its lake. */
    private View lake(View header, int height) {
        int fold = (height + top + bottom) / 2;
        stage.fold = fold;
        LinearLayout all = column();
        FrameLayout upper = new FrameLayout(getContext());
        upper.setClipChildren(false);
        upper.addView(stage.pad, new LayoutParams(FILL, FILL));
        LayoutParams h = new LayoutParams(FILL, dp(44));
        h.leftMargin = h.rightMargin = dp(20);
        upper.addView(header, h);
        all.addView(upper, at(FILL, fold - top, 0));
        LinearLayout lower = column();
        lower.setPadding(dp(20), dp(12), dp(20), 0);
        numbers(lower);
        scroll = scroller(lower);
        days = new DaysView(getContext(), 26, () -> scroll.smoothScrollTo(0, 0));
        lower.addView(days, at(FILL, WRAP, 0));
        all.addView(scroll, at(FILL, 0, 1));
        all.addView(tabs, at(FILL, dp(56), 0));
        return all;
    }

    private View space() { return new View(getContext()); }

    private ScrollView scroller(View inside) {
        ScrollView s = new ScrollView(getContext());
        s.setVerticalScrollBarEnabled(false);
        s.setClipToPadding(false);
        s.setFillViewport(true);
        s.addView(inside, new LayoutParams(FILL, WRAP));
        // The columns around it don't clip. On a normal phone the page glides under the system bars, everywhere else the list has to end above the tabs.
        if (layout != Stage.Layout.STACK) s.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> { if (r - l != or - ol || b - t != ob - ot) v.setClipBounds(new android.graphics.Rect(0, 0, r - l, b - t)); });
        s.setOnScrollChangeListener((v, x, y, oldX, oldY) -> { stage.isScrolling = true; removeCallbacks(rested); postDelayed(rested, 120); });
        return s;
    }

    private final Runnable rested = this::rest;
    private void rest() { stage.isScrolling = false; }

    private View header() {
        Context c = getContext();
        LinearLayout row = new LinearLayout(c);
        row.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout name = new LinearLayout(c);
        name.setGravity(Gravity.CENTER_VERTICAL);
        placeArrow = new ImageView(c);
        placeArrow.setImageResource(R.drawable.ic_near);
        LinearLayout.LayoutParams p = at(dp(15), dp(15), 0);
        p.rightMargin = dp(7);
        name.addView(placeArrow, p);
        placeName = new Ui.Line(c, 20, Ui.BOLD, 44, 0.7).align(0);
        placeName.isButton = true;
        name.addView(placeName, at(WRAP, dp(44), 0));
        name.setOnClickListener(v -> host.showPlaces());
        row.addView(name, at(0, dp(44), 1));
        search = Ui.icon(c, R.drawable.ic_search, 24);
        search.setContentDescription("Search for a place");
        search.setOnClickListener(v -> host.showPlaces());
        row.addView(search, at(dp(44), dp(44), 0));
        return row;
    }

    // Content

    Sky sky() { return model.reading == null ? Sky.WAITING : model.reading.sky; }

    void setCalm(boolean calm) { this.calm = calm; glass.calm = calm; }

    /** After every change of the model. */
    void update() {
        Reading r = model.reading;
        if (model.isPlaying && !calm) sky.follow(sky()); else sky.show(sky(), !calm);
        glass.sky = sky();
        if (r == null) { showWaiting(); return; }
        if (reading == null) { requestLayout(); return; }
        stage.input = r.object(model.metric);
        stage.input.calm = calm;
        stage.particles = new Particles(r.hour, r.sky.daylight);
        String who = model.metric.form(r).title + ". Drag to move it, tap to play";
        if (!who.contentEquals(stage.pad.getContentDescription() == null ? "" : stage.pad.getContentDescription())) stage.pad.setContentDescription(who);
        int ink = r.sky.ink();
        placeName.text(model.place.name).color(ink);
        placeArrow.setVisibility(model.place.isCurrent ? VISIBLE : GONE);
        placeArrow.setColorFilter(ink);
        search.setColorFilter(ink);
        if (divider != null) divider.setBackgroundColor(r.sky.line());
        reading.update(r);
        curve.update();
        tabs.update(r.sky);
        days.update(r);
        greet(r);
    }

    // Sound of the weather

    private String lastPlace, lastScene;

    private void greet(Reading r) {
        String place = model.place.id, scene = stage.input.scene();
        boolean isStart = lastScene == null, moved = !place.equals(lastPlace);
        if (!isStart && !moved && scene.equals(lastScene)) return;
        lastPlace = place;
        lastScene = scene;
        SoundBox box = SoundBox.get(getContext());
        if (model.isNow()) box.playScene(scene, isStart ? 500 : moved ? 350 : 120);
        // While you move through the day it plays its melody. A new character only says a word in between.
        else box.voice(model.metric.form(r), r.isHot(), 0.45f);
    }

    /** Back after a while: the weather says hello again. */
    void sayHello() { if (lastScene != null) SoundBox.get(getContext()).playScene(lastScene, 400); }

    // Before the first forecast

    private String waitingFor = "";

    private void showWaiting() {
        String state = model.place == null ? "location " + model.location : model.place.id + model.hasFailed();
        if (waiting != null && state.equals(waitingFor)) return;
        waitingFor = state;
        Context c = getContext();
        free(stage.pad);
        page.removeAllViews();
        reading = null;
        layout = null;
        builtWidth = 0;
        waiting = column();
        waiting.setGravity(Gravity.CENTER);
        waiting.setPadding(dp(28), 0, dp(28), 0);
        stage.layout = Stage.Layout.STACK;
        stage.input = new ObjectInput();
        stage.input.form = Form.SUN_CLOUD;
        stage.input.calm = calm;
        stage.particles = Particles.NONE;
        waiting.addView(stage.pad, at(dp(280), dp(280), 0));
        if (model.place != null) {
            if (model.hasFailed()) {
                say("Couldn't load the weather", true);
                say("Check your connection, then try again.", false);
                pill("Try again", model::retry);
            } else {
                say(model.place.name, true);
                spin();
            }
        } else if (model.location == Model.Location.DENIED) {
            say("Where should I look?", true);
            say("Location is off for this app.", false);
            pill("Search for a place", host::showPlaces);
            pill("Open settings", host::openSettings);
        } else if (model.location == Model.Location.FAILED) {
            say("Couldn't find where you are", true);
            pill("Try again", host::askForLocation);
            pill("Search for a place", host::showPlaces);
        } else {
            say("Finding where you are", true);
            spin();
        }
        page.addView(waiting, new LayoutParams(FILL, FILL));
    }

    private void say(String text, boolean isTitle) {
        LinearLayout.LayoutParams p = at(FILL, WRAP, 0);
        p.topMargin = dp(14);
        waiting.addView(new Ui.Line(getContext(), isTitle ? 20 : 17, isTitle ? Ui.BOLD : Ui.MEDIUM, 26, 0.7).text(text).color(Sky.WAITING.ink()), p);
    }

    private void spin() {
        ProgressBar bar = new ProgressBar(getContext());
        bar.setIndeterminateTintList(android.content.res.ColorStateList.valueOf(Sky.WAITING.ink()));
        LinearLayout.LayoutParams p = at(dp(28), dp(28), 0);
        p.topMargin = dp(14);
        waiting.addView(bar, p);
    }

    private void pill(String text, Runnable action) {
        Ui.Line b = new Ui.Line(getContext(), 17, Ui.SEMIBOLD, 48, 0.8).sides(22).text(text).color(Sky.WAITING.ink());
        b.isButton = true;
        b.setBackground(Ui.capsule(Sky.WAITING.glass()));
        b.setOnClickListener(v -> action.run());
        LinearLayout.LayoutParams p = at(WRAP, dp(48), 0);
        p.topMargin = dp(14);
        waiting.addView(b, p);
    }

    // Life

    /** Nothing is drawn while the app isn't in front or something else covers this screen. */
    void setAwake(boolean on) { isAwake = on; run(); }
    /** The app has left the screen. */
    void leave() { stage.rest(); }
    void setCovered(boolean on) { isCovered = on; run(); }

    private boolean runs;
    private void run() {
        boolean should = isAwake && !isCovered;
        if (should == runs) return;
        runs = should;
        lastStage = 0;
        if (should) Choreographer.getInstance().postFrameCallback(this);
        else { Choreographer.getInstance().removeFrameCallback(this); stage.sleep(); }
    }

    @Override public void doFrame(long time) {
        if (!runs) return;
        if (lastStage == 0) lastPlay = lastStage = lastGlass = time - 33_333_333;
        // The day plays with 60 pictures a second, also on screens that could show more.
        if (!model.isPlaying) lastPlay = time;
        else if (Pace.isDue(time, lastPlay, 60)) { double dt = (time - lastPlay) / 1e9; lastPlay = time; model.playOn(dt); }
        if (Pace.isDue(time, lastStage, stage.rate())) { double dt = (time - lastStage) / 1e9; lastStage = time; stage.step(Math.min(0.05, dt)); }
        // The drops have a pace of their own, so that everything else needn't hurry along with them.
        if (stage.glassRate() == 0) lastGlass = time;
        else if (Pace.isDue(time, lastGlass, stage.glassRate())) { double dt = (time - lastGlass) / 1e9; lastGlass = time; glass.step(Math.min(0.05, dt)); }
        if (layout != null && isStanding(getWidth(), getHeight()) != (layout == Stage.Layout.LAKE)) { builtWidth = 0; requestLayout(); }
        // Until the first of them is due again there is a pause. So the phone sleeps in between, and fast screens may slow down.
        long now = System.nanoTime(), pause = Pace.pause(now, lastStage, stage.rate());
        if (model.isPlaying) pause = Math.min(pause, Pace.pause(now, lastPlay, 60));
        if (stage.glassRate() > 0) pause = Math.min(pause, Pace.pause(now, lastGlass, stage.glassRate()));
        Choreographer.getInstance().postFrameCallbackDelayed(this, pause);
    }
}
