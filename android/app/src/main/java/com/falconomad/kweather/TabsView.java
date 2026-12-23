package com.falconomad.kweather;

import android.content.Context;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;

/** All measures: in a row that scrolls, or side by side across a wide screen. */
final class TabsView extends FrameLayout {
    private static final double[] STEPS = {0, 2, 4, 7, 9, 12, 14, 16};
    private final Model model;
    private final Ui.Line[] tabs = new Ui.Line[Metric.values().length];
    private final HorizontalScrollView scroller;
    private Metric shown;
    private int ink, bottom;

    TabsView(Context c, boolean isWide) {
        super(c);
        model = Model.get(c);
        LinearLayout row = new LinearLayout(c);
        for (Metric m : Metric.values()) {
            Ui.Line t = new Ui.Line(c, 15, Ui.SEMIBOLD, 44, 0.75).sides(isWide ? 6 : 15).text(isWide ? m.shortTitle() : m.title);
            t.setContentDescription(m.title);
            t.isButton = true;
            t.setOnClickListener(v -> choose(m));
            LinearLayout.LayoutParams p = isWide ? new LinearLayout.LayoutParams(0, Ui.dp(c, 44), 1) : new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, Ui.dp(c, 44));
            if (m.ordinal() > 0) p.leftMargin = Ui.dp(c, isWide ? 2 : 6);
            row.addView(t, p);
            tabs[m.ordinal()] = t;
        }
        if (isWide) {
            scroller = null;
            addView(row, new LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(c, 44)));
        } else {
            scroller = new HorizontalScrollView(c);
            scroller.setHorizontalScrollBarEnabled(false);
            scroller.setClipToPadding(false);
            scroller.setPadding(Ui.dp(c, 20), 0, Ui.dp(c, 20), 0);
            scroller.setHorizontalFadingEdgeEnabled(true);
            scroller.setFadingEdgeLength(Ui.dp(c, 36));
            scroller.setOverScrollMode(View.OVER_SCROLL_NEVER);
            scroller.addView(row);
            addView(scroller, new LayoutParams(LayoutParams.MATCH_PARENT, Ui.dp(c, 44)));
        }
    }

    /** Each tab knocks on the same block of wood, a little higher from left to right. */
    private void choose(Metric m) {
        if (m == model.metric) return;
        SoundBox.get(getContext()).play(SoundBox.Sound.TAB, 0.8f, STEPS[m.ordinal()] - 5, -1);
        Ui.tick(this);
        model.setMetric(m);
        if (scroller != null) {
            View t = tabs[m.ordinal()];
            scroller.smoothScrollTo(t.getLeft() + t.getWidth() / 2 - scroller.getWidth() / 2 + scroller.getPaddingLeft(), 0);
        }
    }

    void update(Sky sky) {
        int i = sky.ink(), b = sky.bottomColor();
        if (shown == model.metric && i == ink && b == bottom) return;
        for (Metric m : Metric.values()) {
            Ui.Line t = tabs[m.ordinal()];
            boolean on = m == model.metric;
            if (on != t.isChosen || i != ink || shown == null) { t.setBackground(on ? Ui.capsule(i) : null); t.isChosen = on; }
            t.color(on ? b : i);
        }
        shown = model.metric;
        ink = i;
        bottom = b;
    }
}
