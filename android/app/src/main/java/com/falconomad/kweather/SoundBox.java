package com.falconomad.kweather;

import android.content.Context;
import android.content.res.AssetFileDescriptor;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.SoundPool;
import android.os.Handler;
import android.os.HandlerThread;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;

/**
 * Every sound of the app. They answer a touch or an event, and nothing ever plays in a loop.
 * A character that appears brings its weather along: a scene of four or five seconds that fades away by itself.
 */
final class SoundBox {
    enum Sound { NOTE, TAB, NEXT, BACK, UNFOLD, FOLD, THUNDER, PLINK, SUN, HOT, CLOUD, RAIN, SNOW, WIND, FOG, MOON, DROP, DIAL }

    private static SoundBox shared;
    static SoundBox get(Context context) {
        if (shared == null) shared = new SoundBox(context.getApplicationContext());
        return shared;
    }

    private static final String[] NAMES = {"note", "tab", "next", "back", "unfold", "fold", "thunder", "plink", "sun", "hot", "cloud", "rain", "snow", "wind", "fog", "moon", "drop", "dial"};
    private final Context context;
    private final Store store;
    private final AudioManager audio;
    private final Random random = new Random();
    private final Map<Sound, List<Integer>> library = new HashMap<>();
    private final Map<Sound, Integer> lastPick = new HashMap<>();
    // Everything below happens on this thread, so that no touch ever waits for a sound.
    private final Handler queue;
    private SoundPool pool;
    private MediaPlayer scene;
    private float sceneVolume;
    private int ticket;

    private SoundBox(Context context) {
        this.context = context;
        store = new Store(context);
        audio = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
        HandlerThread thread = new HandlerThread("Sounds");
        thread.start();
        queue = new Handler(thread.getLooper());
        queue.post(this::prepare);
    }

    /** The silent switch counts, unless the person has chosen otherwise. */
    private boolean isWelcome() {
        if (!store.flag(Store.SOUND, true)) return false;
        return store.flag(Store.SOUND_IN_SILENCE, false) || audio.getRingerMode() == AudioManager.RINGER_MODE_NORMAL;
    }

    private static AudioAttributes attributes() {
        return new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build();
    }

    private void prepare() {
        pool = new SoundPool.Builder().setMaxStreams(8).setAudioAttributes(attributes()).build();
        for (Sound s : Sound.values()) {
            List<Integer> takes = new ArrayList<>();
            for (int i = 0; i < 16; i++) {
                String name = NAMES[s.ordinal()] + "-" + (s == Sound.NOTE && i < 10 ? "0" : "") + i;
                try (AssetFileDescriptor file = context.getAssets().openFd("sounds/" + name + ".ogg")) {
                    takes.add(pool.load(file, 1));
                } catch (java.io.IOException e) {
                    break;
                }
            }
            library.put(s, takes);
        }
    }

    void play(Sound sound, float volume) { play(sound, volume, 0, -1); }

    /** `pitch` in semitones. `number` is the recording to take, or -1 for one that differs from the last. */
    void play(Sound sound, float volume, double pitch, int number) {
        if (!isWelcome()) return;
        queue.post(() -> {
            List<Integer> takes = library.get(sound);
            if (takes == null || takes.isEmpty()) return;
            int pick = number >= 0 ? Math.min(number, takes.size() - 1) : random.nextInt(takes.size());
            Integer last = lastPick.get(sound);
            if (number < 0 && takes.size() > 1 && last != null && last == pick) pick = (pick + 1) % takes.size();
            lastPick.put(sound, pick);
            // A melody must stay in tune. Everything else may drift by a hair.
            double drift = number < 0 ? random.nextDouble() * 0.7 - 0.35 : 0;
            float rate = (float) Math.pow(2, (pitch + drift) / 12), loud = volume * (number < 0 ? 0.88f + random.nextFloat() * 0.12f : 1);
            pool.play(takes.get(pick), loud, loud, 1, 0, Math.max(0.5f, Math.min(2, rate)));
        });
    }

    /** The temperature as a note: 0 is the coldest hour of the day, 1 the warmest. */
    void playNote(double level) { play(Sound.NOTE, 0.55f, 0, (int) Math.min(12, Math.max(0, Math.round(level * 12)))); }

    /** The voice of a character when you touch it. */
    void voice(Form form, boolean isHot, float factor) {
        switch (form) {
            case SUN: play(isHot ? Sound.HOT : Sound.SUN, (isHot ? 0.9f : 0.75f) * factor); break;
            case SUN_CLOUD: play(isHot ? Sound.HOT : Sound.SUN, (isHot ? 0.8f : 0.6f) * factor); break;
            case CLOUD: play(Sound.CLOUD, 0.9f * factor); break;
            case RAIN: play(Sound.RAIN, 0.8f * factor); break;
            case STORM: play(Sound.THUNDER, 0.9f * factor); break;
            case SNOWFLAKE: play(Sound.SNOW, 0.8f * factor); break;
            case PINWHEEL: play(Sound.WIND, 0.9f * factor); break;
            case FOG: play(Sound.FOG, 0.7f * factor); break;
            case MOON: case MOON_CLOUD: play(Sound.MOON, 0.7f * factor); break;
            case DROP: play(Sound.DROP, 0.8f * factor); break;
            default: play(Sound.DIAL, 0.7f * factor);
        }
    }

    /** The weather itself. A new scene gently replaces the last one. */
    void playScene(String name, long delay) {
        if (!isWelcome()) return;
        queue.post(() -> {
            int mine = ++ticket;
            fadeOut();
            // Somebody was quicker: only the latest scene is played.
            queue.postDelayed(() -> { if (mine == ticket) startScene(name); }, delay);
        });
    }

    /** Ends a scene early, for example when the app is left. */
    void hush() { queue.post(() -> { ticket++; fadeOut(); }); }

    private void startScene(String name) {
        MediaPlayer p = new MediaPlayer();
        try (AssetFileDescriptor file = context.getAssets().openFd("sounds/scene-" + name + ".m4a")) {
            p.setAudioAttributes(attributes());
            p.setDataSource(file.getFileDescriptor(), file.getStartOffset(), file.getLength());
            p.setOnCompletionListener(done -> queue.post(() -> { if (scene == done) scene = null; done.release(); }));
            p.prepare();
            scene = p;
            sceneVolume = 1;
            p.start();
        } catch (java.io.IOException | IllegalStateException e) {
            p.release();
        }
    }

    private void fadeOut() {
        MediaPlayer p = scene;
        if (p == null) return;
        scene = null;
        // It is released here, so it must not release itself any more.
        p.setOnCompletionListener(null);
        fade(p, sceneVolume);
    }

    private void fade(MediaPlayer p, float volume) {
        if (volume <= 0.05f) { p.release(); return; }
        p.setVolume(volume, volume);
        queue.postDelayed(() -> fade(p, volume - 0.085f), 25);
    }
}
