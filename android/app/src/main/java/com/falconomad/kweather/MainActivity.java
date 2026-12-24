package com.falconomad.kweather;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.location.Address;
import android.location.Geocoder;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.text.format.DateFormat;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;

import java.io.IOException;
import java.util.List;
import java.util.Locale;

public final class MainActivity extends Activity implements HomeView.Host, PlacesView.Host {
    static final String PLACE = "place", METRIC = "metric";
    private final Handler main = new Handler(Looper.getMainLooper());
    private Model model;
    private FrameLayout root;
    private HomeView home;
    private PlacesView places;
    private CharactersView characters;
    private int left, top, right, bottom;
    private long leftAt;
    private boolean calm, isInFront;
    private OnBackInvokedCallback back;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        Reading.is24Hours = DateFormat.is24HourFormat(this);
        // Everybody gets ready while the first screen is built.
        Painter.get(this);
        SoundBox.get(this);
        model = Model.get(this);
        calm = Settings.Global.getFloat(getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1) == 0;
        Window window = getWindow();
        window.setStatusBarColor(0);
        window.setNavigationBarColor(0);
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false);
        else window.getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        if (Build.VERSION.SDK_INT >= 29) window.setNavigationBarContrastEnforced(false);
        root = new FrameLayout(this);
        home = new HomeView(this, this);
        home.setCalm(calm);
        root.addView(home, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        root.setOnApplyWindowInsetsListener((v, i) -> { fit(i); return i; });
        setContentView(root);
        model.onChange = this::update;
        follow(getIntent());
        update();
    }

    private void fit(WindowInsets i) {
        if (Build.VERSION.SDK_INT >= 30) {
            Insets s = i.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            left = s.left; top = s.top; right = s.right; bottom = s.bottom;
            if (places != null) {
                int keyboard = i.getInsets(WindowInsets.Type.ime()).bottom;
                places.insets(left, top, right, Math.max(bottom, keyboard));
            }
        } else {
            left = i.getSystemWindowInsetLeft(); top = i.getSystemWindowInsetTop(); right = i.getSystemWindowInsetRight(); bottom = i.getSystemWindowInsetBottom();
            if (places != null) places.insets(left, top, right, bottom);
        }
        home.insets(left, top, right, bottom);
        if (characters != null) characters.insets(left, top, right, bottom);
    }

    private void update() {
        home.update();
        if (places != null) places.update();
        dress(home.sky().isBright());
    }

    private Boolean wasBright;
    /** The clock and the battery of the phone have to be readable on this sky. */
    private void dress(boolean isBright) {
        if (wasBright != null && wasBright == isBright) return;
        wasBright = isBright;
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = getWindow().getInsetsController();
            int bars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            if (c != null) c.setSystemBarsAppearance(isBright ? bars : 0, bars);
        } else {
            View v = getWindow().getDecorView();
            int bars = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
            v.setSystemUiVisibility(isBright ? v.getSystemUiVisibility() | bars : v.getSystemUiVisibility() & ~bars);
        }
    }

    // Life

    private final Runnable minute = new Runnable() {
        @Override public void run() { model.tick(); main.postDelayed(this, 60_000); }
    };

    @Override protected void onResume() {
        super.onResume();
        isInFront = true;
        turned();
        Senses.get(this).wantHinge(true);
        Reading.is24Hours = DateFormat.is24HourFormat(this);
        main.post(minute);
        if (model.location != Model.Location.FOUND || Model.seconds() - model.lastFix > 600) {
            if (model.location == Model.Location.UNKNOWN || hasPermission()) askForLocation();
        }
        watch();
        if (leftAt != 0 && System.currentTimeMillis() - leftAt > 600_000) home.sayHello();
        leftAt = 0;
    }

    /** Nothing runs while the app is not in front. */
    @Override protected void onPause() {
        super.onPause();
        isInFront = false;
        main.removeCallbacks(minute);
        Senses.get(this).wantHinge(false);
        model.stop();
        watch();
    }

    @Override protected void onStop() {
        super.onStop();
        leftAt = System.currentTimeMillis();
        home.leave();
        SoundBox.get(this).hush();
    }

    @Override protected void onDestroy() {
        super.onDestroy();
        // After a restart another one may already be listening.
        if (isFinishing()) model.onChange = null;
    }

    private void watch() {
        home.setAwake(isInFront);
        home.setCovered(places != null || characters != null);
        if (characters != null) characters.setAwake(isInFront);
    }

    @Override public void onConfigurationChanged(Configuration c) { super.onConfigurationChanged(c); turned(); }

    @SuppressWarnings("deprecation")
    private void turned() { Senses.get(this).rotation = getWindowManager().getDefaultDisplay().getRotation(); }

    @Override protected void onNewIntent(Intent intent) { super.onNewIntent(intent); follow(intent); }

    /** A tap on a widget opens its place and its measure. */
    private void follow(Intent intent) {
        String place = intent == null ? null : intent.getStringExtra(PLACE);
        if (place != null) model.open(place, intent.getStringExtra(METRIC));
    }

    // Screens on top

    private final FrameLayout.LayoutParams full = new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT);

    private void rise(View v) {
        root.addView(v, full);
        v.setTranslationY(root.getHeight());
        v.animate().translationY(0).setDuration(calm ? 0 : 340).setInterpolator(new DecelerateInterpolator(2)).withEndAction(this::watch).start();
        listenForBack();
        root.requestApplyInsets();
    }

    private void sink(View v) {
        v.animate().translationY(root.getHeight()).setDuration(calm ? 0 : 260).setInterpolator(new DecelerateInterpolator()).withEndAction(() -> root.removeView(v)).start();
        listenForBack();
        watch();
    }

    @Override public void showPlaces() {
        if (places != null) return;
        // Every picture of the playing day would build the list again while it slides in.
        model.stop();
        places = new PlacesView(this, home.sky(), this);
        places.insets(left, top, right, bottom);
        rise(places);
    }

    @Override public void showCharacters() {
        if (characters != null) return;
        characters = new CharactersView(this, calm, this::close);
        characters.insets(left, top, right, bottom);
        rise(characters);
    }

    /** Closes what is on top. */
    @Override public void close() {
        if (characters != null) {
            CharactersView v = characters;
            characters = null;
            v.setAwake(false);
            SoundBox.get(this).hush();
            sink(v);
        } else if (places != null) {
            PlacesView v = places;
            places = null;
            v.putAwayKeyboard();
            sink(v);
        }
    }

    private void listenForBack() {
        if (Build.VERSION.SDK_INT < 33) return;
        boolean wants = places != null || characters != null;
        if (wants && back == null) getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, back = this::close);
        else if (!wants && back != null) { getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(back); back = null; }
    }

    @SuppressWarnings("deprecation")
    @Override public void onBackPressed() { if (places != null || characters != null) close(); else super.onBackPressed(); }

    // Location: once, and only roughly

    private boolean hasPermission() { return checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED; }

    @Override public void askForLocation() {
        if (hasPermission()) { locate(); return; }
        if (model.location == Model.Location.DENIED && !shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION)) { openSettings(); return; }
        model.location = Model.Location.SEARCHING;
        requestPermissions(new String[] {Manifest.permission.ACCESS_COARSE_LOCATION}, 1);
    }

    @Override public void onRequestPermissionsResult(int code, String[] names, int[] results) {
        super.onRequestPermissionsResult(code, names, results);
        if (hasPermission()) locate(); else model.locationFailed(true);
    }

    @Override public void openSettings() {
        startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null)));
    }

    private boolean isLocating;

    @SuppressWarnings({"deprecation", "MissingPermission"})
    private void locate() {
        if (isLocating) return;
        LocationManager m = (LocationManager) getSystemService(Context.LOCATION_SERVICE);
        String provider = m.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ? LocationManager.NETWORK_PROVIDER
                : Build.VERSION.SDK_INT >= 31 && m.isProviderEnabled(LocationManager.FUSED_PROVIDER) ? LocationManager.FUSED_PROVIDER : null;
        Location last = null;
        for (String p : m.getProviders(true)) {
            Location l = null;
            try { l = m.getLastKnownLocation(p); } catch (SecurityException ignored) { }
            if (l != null && (last == null || l.getTime() > last.getTime())) last = l;
        }
        // The phone has often just found itself for another app.
        if (last != null && System.currentTimeMillis() - last.getTime() < 900_000) { name(last); return; }
        if (provider == null) { if (last != null) name(last); else model.locationFailed(false); return; }
        isLocating = true;
        Location old = last;
        LocationListener listener = new LocationListener() {
            @Override public void onLocationChanged(Location l) { if (isLocating) { isLocating = false; name(l); } }
            @Override public void onProviderDisabled(String p) { }
            @Override public void onProviderEnabled(String p) { }
            @Override public void onStatusChanged(String p, int status, Bundle extras) { }
        };
        try { m.requestSingleUpdate(provider, listener, Looper.getMainLooper()); } catch (RuntimeException e) { isLocating = false; model.locationFailed(false); return; }
        main.postDelayed(() -> {
            if (!isLocating) return;
            isLocating = false;
            m.removeUpdates(listener);
            if (old != null) name(old); else model.locationFailed(false);
        }, 15_000);
    }

    /** Finds out what the place is called. */
    @SuppressWarnings("deprecation")
    private void name(Location l) {
        new Thread(() -> {
            String name = null, country = "";
            try {
                List<Address> found = new Geocoder(this, Locale.getDefault()).getFromLocation(l.getLatitude(), l.getLongitude(), 1);
                if (found != null && !found.isEmpty()) {
                    Address a = found.get(0);
                    name = a.getLocality() != null ? a.getLocality() : a.getSubAdminArea() != null ? a.getSubAdminArea() : a.getAdminArea();
                    if (a.getCountryName() != null) country = a.getCountryName();
                }
            } catch (IOException | RuntimeException ignored) { }
            Place p = new Place(name == null ? "Current location" : name, country, l.getLatitude(), l.getLongitude(), true);
            main.post(() -> model.located(p));
        }).start();
    }
}
