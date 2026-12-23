package com.falconomad.kweather;

import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.text.Editable;
import android.text.InputType;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;

import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Places, search and the few settings there are. */
final class PlacesView extends FrameLayout {
    interface Host { void close(); void askForLocation(); void showCharacters(); }

    private final Model model;
    private final Host host;
    private final Sky sky;
    private final LinearLayout column, list;
    private final EditText field;
    private final ExecutorService radio = Executors.newSingleThreadExecutor();
    private final Handler main = new Handler(Looper.getMainLooper());
    private int question;

    PlacesView(Context c, Sky sky, Host host) {
        super(c);
        this.sky = sky;
        this.host = host;
        model = Model.get(c);
        setClickable(true);
        SkyView back = new SkyView(c);
        back.show(sky, false);
        addView(back, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));
        column = new LinearLayout(c);
        column.setOrientation(LinearLayout.VERTICAL);
        FrameLayout bar = new FrameLayout(c);
        bar.addView(line("Places", 17, Ui.SEMIBOLD).align(0.5f), new LayoutParams(LayoutParams.MATCH_PARENT, dp(44)));
        Ui.Line done = line("Done", 17, Ui.SEMIBOLD).sides(12);
        done.isButton = true;
        done.setOnClickListener(v -> host.close());
        bar.addView(done, new LayoutParams(LayoutParams.WRAP_CONTENT, dp(44), Gravity.END));
        column.addView(bar, new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(44)));

        field = new EditText(c);
        field.setHint("Search for a city");
        field.setTypeface(Ui.font(c, Ui.MEDIUM));
        field.setTextSize(17);
        field.setTextColor(sky.ink());
        field.setHintTextColor(Sky.fade(sky.ink(), 0.6f));
        field.setSingleLine(true);
        field.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_WORDS);
        field.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        GradientDrawable box = new GradientDrawable();
        box.setColor(sky.glass());
        box.setCornerRadius(dp(12));
        field.setBackground(box);
        field.setPadding(dp(14), 0, dp(14), 0);
        field.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) { }
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) { }
            @Override public void afterTextChanged(Editable s) { search(s.toString().trim()); }
        });
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(44));
        p.setMargins(dp(16), dp(4), dp(16), dp(8));
        column.addView(field, p);

        ScrollView scroll = new ScrollView(c);
        scroll.setVerticalScrollBarEnabled(false);
        list = new LinearLayout(c);
        list.setOrientation(LinearLayout.VERTICAL);
        list.setPadding(dp(20), 0, dp(20), dp(24));
        scroll.addView(list);
        column.addView(scroll, new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, 0, 1));
        addView(column, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));
        update();
    }

    void insets(int left, int top, int right, int bottom) { column.setPadding(left, top, right, bottom); }

    private int dp(double v) { return Ui.dp(getContext(), v); }
    private Ui.Line line(String text, double size, int weight) { return new Ui.Line(getContext(), size, weight, size * 1.35, 0.7).align(0).text(text).color(sky.ink()); }
    private LinearLayout.LayoutParams high(double height) { return new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(height)); }

    private void separate() {
        View v = new View(getContext());
        v.setBackgroundColor(sky.line());
        list.addView(v, new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, Math.max(1, dp(1))));
    }

    /** After every change of the model, unless somebody is searching. */
    void update() {
        if (field.length() > 0) return;
        list.removeAllViews();
        if (model.store.current() == null) {
            Ui.Line here = line(model.location == Model.Location.DENIED ? "Location is off. Allow it in Settings" : model.location == Model.Location.FAILED ? "Couldn't find you. Try again" : "Use my current location", 17, Ui.SEMIBOLD);
            here.isButton = true;
            here.setOnClickListener(v -> host.askForLocation());
            list.addView(here, high(52));
            separate();
        }
        for (Place p : model.places) { list.addView(row(p), high(68)); separate(); }

        LinearLayout units = new LinearLayout(getContext());
        units.setGravity(Gravity.CENTER_VERTICAL);
        units.addView(line("Temperature", 17, Ui.MEDIUM), new LinearLayout.LayoutParams(0, dp(44), 1));
        for (int i = 0; i < 2; i++) {
            boolean isF = i == 1, on = model.fahrenheit == isF;
            Ui.Line u = line(isF ? "°F" : "°C", 15, Ui.SEMIBOLD).sides(16).align(0.5f);
            u.isButton = true;
            u.isChosen = on;
            u.setContentDescription(isF ? "Fahrenheit" : "Celsius");
            u.setBackground(on ? Ui.capsule(sky.ink()) : null);
            u.color(on ? sky.bottomColor() : sky.ink());
            u.setOnClickListener(v -> model.setFahrenheit(isF));
            units.addView(u, new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, dp(36)));
        }
        list.addView(units, high(56));
        separate();
        boolean hasSound = model.store.flag(Store.SOUND, true);
        list.addView(toggle("Sounds", hasSound, on -> {
            model.store.set(Store.SOUND, on);
            if (!on) SoundBox.get(getContext()).hush();
            update();
        }), high(56));
        separate();
        if (hasSound) {
            list.addView(toggle("Also in silent mode", model.store.flag(Store.SOUND_IN_SILENCE, false), on -> model.store.set(Store.SOUND_IN_SILENCE, on)), high(56));
            separate();
        }
        Ui.Line meet = line("Meet the characters", 17, Ui.MEDIUM);
        meet.isButton = true;
        meet.setOnClickListener(v -> host.showCharacters());
        list.addView(meet, high(56));
    }

    private interface Switched { void to(boolean on); }

    private View toggle(String text, boolean on, Switched then) {
        Switch s = new Switch(getContext());
        s.setText(text);
        s.setTypeface(Ui.font(getContext(), Ui.MEDIUM));
        s.setTextSize(17);
        s.setTextColor(sky.ink());
        s.setChecked(on);
        s.setOnCheckedChangeListener((v, value) -> then.to(value));
        return s;
    }

    private View row(Place p) {
        Context c = getContext();
        LinearLayout row = new LinearLayout(c);
        row.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout names = new LinearLayout(c);
        names.setOrientation(LinearLayout.VERTICAL);
        names.addView(line(p.name, 20, Ui.BOLD));
        names.addView(line(p.isCurrent ? "Current location" : p.detail, 15, Ui.MEDIUM));
        row.addView(names, new LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1));
        Reading r = model.readingFor(p);
        if (r != null) {
            row.addView(new Icon(c, r.hour.condition.form(r.isDay)), new LinearLayout.LayoutParams(dp(36), dp(36)));
            row.addView(line(r.degrees(r.hour.temperature), 22, Ui.SEMIBOLD).align(1), new LinearLayout.LayoutParams(dp(58), dp(44)));
        }
        row.setOnClickListener(v -> { model.open(p); host.close(); });
        if (!p.isCurrent) {
            boolean isSaved = model.isSaved(p);
            ImageView mark = Ui.icon(c, isSaved ? R.drawable.ic_bookmark : R.drawable.ic_bookmark_empty, 22);
            mark.setColorFilter(sky.ink());
            mark.setContentDescription((isSaved ? "Remove " : "Save ") + p.name);
            mark.setOnClickListener(v -> model.toggleSaved(p));
            row.addView(mark, new LinearLayout.LayoutParams(dp(44), dp(44)));
        }
        return row;
    }

    private static final class Icon extends View {
        private final Form form;
        Icon(Context c, Form form) { super(c); this.form = form; }
        @Override protected void onDraw(android.graphics.Canvas canvas) { DaysView.Icons.draw(getContext(), canvas, form, 0, 0, getWidth()); }
    }

    // Search

    private void search(String text) {
        int mine = ++question;
        if (text.isEmpty()) { update(); return; }
        // Wait until the typing pauses, so that not every letter becomes a question.
        main.postDelayed(() -> {
            if (mine != question) return;
            radio.execute(() -> {
                List<Place> found = null;
                try { found = OpenMeteo.search(text); } catch (Exception ignored) { }
                List<Place> answer = found;
                main.post(() -> { if (mine == question) show(answer, text); });
            });
        }, 280);
    }

    private void show(List<Place> found, String text) {
        list.removeAllViews();
        if (found == null || found.isEmpty()) {
            list.addView(line(found == null ? "Search isn't available. Check your connection." : "No place called \"" + text + "\"", 17, Ui.MEDIUM), high(56));
            return;
        }
        for (Place p : found) {
            LinearLayout names = new LinearLayout(getContext());
            names.setOrientation(LinearLayout.VERTICAL);
            names.setGravity(Gravity.CENTER_VERTICAL);
            names.addView(line(p.name, 17, Ui.SEMIBOLD));
            if (!p.detail.isEmpty()) names.addView(line(p.detail, 15, Ui.MEDIUM));
            names.setOnClickListener(v -> {
                if (!model.isSaved(p)) model.toggleSaved(p);
                model.open(p);
                host.close();
            });
            list.addView(names, high(60));
            separate();
        }
    }

    void putAwayKeyboard() {
        InputMethodManager m = (InputMethodManager) getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
        m.hideSoftInputFromWindow(getWindowToken(), 0);
        question++;
        radio.shutdown();
    }
}
