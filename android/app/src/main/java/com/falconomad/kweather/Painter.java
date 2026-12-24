package com.falconomad.kweather;

import android.content.Context;
import android.graphics.SurfaceTexture;
import android.opengl.EGL14;
import android.opengl.EGLConfig;
import android.opengl.EGLContext;
import android.opengl.EGLDisplay;
import android.opengl.EGLSurface;
import android.opengl.GLES30;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.nio.charset.StandardCharsets;

/**
 * Draws everything that lives, on a thread of its own, so that a finger never waits for a picture.
 * There is one for the whole app. All views share it, and with it the drawing programs that take a moment to prepare.
 */
final class Painter {
    /** What a view asks for. Runs on the drawing thread. */
    interface Job { void draw(Painter p, int width, int height); }
    /** The time a picture took, in seconds. Arrives on the main thread. */
    interface Done { void after(double seconds); }

    private static final String TAG = "kWeather";
    private static Painter shared;
    static synchronized Painter get(Context context) {
        if (shared == null) shared = new Painter(context.getApplicationContext());
        return shared;
    }

    private final Context context;
    private final Handler handler, main = new Handler(Looper.getMainLooper());
    private EGLDisplay display;
    private EGLContext gl;
    private EGLConfig config;
    private EGLSurface nowhere;
    private int object, light, sky, glass, drops;
    // Where the programs keep their settings. Asking for it in every picture would cost time.
    private int objectU, lightU, skySize, skyLook, glassSize, glassTop, glassBottom;
    volatile boolean isReady;
    private final FloatBuffer dropData = ByteBuffer.allocateDirect(64 * 8 * 4).order(ByteOrder.nativeOrder()).asFloatBuffer();

    private Painter(Context context) {
        this.context = context;
        HandlerThread thread = new HandlerThread("Painter", android.os.Process.THREAD_PRIORITY_DISPLAY);
        thread.start();
        handler = new Handler(thread.getLooper());
        handler.post(this::prepare);
    }

    /** A surface on the screen that can be drawn on. */
    final class Canvas3D {
        private final SurfaceTexture texture;
        private EGLSurface surface = EGL14.EGL_NO_SURFACE;
        private int width, height;
        private boolean isGone;
        /** The system has changed the size of its pictures, so ours has to be set again. */
        volatile boolean isStale;
        /** Pictures on their way. Only touched on the main thread. */
        int waiting;

        Canvas3D(SurfaceTexture texture) { this.texture = texture; }

        /** Leaves the picture out if the last ones aren't finished, because a late picture is worse than none. */
        boolean paint(int w, int h, Job job, Done done) {
            if (!isReady || waiting > 1 || w < 2 || h < 2) return false;
            waiting++;
            handler.post(() -> {
                double seconds = isGone ? -1 : draw(this, w, h, job);
                main.post(() -> {
                    waiting--;
                    if (done != null && seconds >= 0) done.after(seconds);
                });
            });
            return true;
        }

        void release() {
            handler.post(() -> {
                isGone = true;
                forget(this);
                texture.release();
            });
        }
    }

    private void forget(Canvas3D c) {
        if (c.surface == EGL14.EGL_NO_SURFACE) return;
        EGL14.eglMakeCurrent(display, nowhere, nowhere, gl);
        EGL14.eglDestroySurface(display, c.surface);
        c.surface = EGL14.EGL_NO_SURFACE;
    }

    private double draw(Canvas3D c, int w, int h, Job job) {
        if (c.surface == EGL14.EGL_NO_SURFACE || c.width != w || c.height != h || c.isStale) {
            c.isStale = false;
            forget(c);
            c.texture.setDefaultBufferSize(w, h);
            try {
                c.surface = EGL14.eglCreateWindowSurface(display, config, c.texture, new int[] {EGL14.EGL_NONE}, 0);
            } catch (RuntimeException e) {
                c.surface = null;
            }
            if (c.surface == null || c.surface == EGL14.EGL_NO_SURFACE) { c.surface = EGL14.EGL_NO_SURFACE; return -1; }
            c.width = w;
            c.height = h;
        }
        if (!EGL14.eglMakeCurrent(display, c.surface, c.surface, gl)) {
            boolean isLost = EGL14.eglGetError() == EGL14.EGL_CONTEXT_LOST;
            forget(c);
            if (isLost) startAgain();
            return -1;
        }
        long start = System.nanoTime();
        GLES30.glViewport(0, 0, w, h);
        GLES30.glDisable(GLES30.GL_BLEND);
        GLES30.glClearColor(0, 0, 0, 0);
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT);
        job.draw(this, w, h);
        // Waiting here costs the drawing thread nothing, and tells how long the graphics chip really needs.
        GLES30.glFinish();
        double seconds = (System.nanoTime() - start) / 1e9;
        if (!EGL14.eglSwapBuffers(display, c.surface)) {
            boolean isLost = EGL14.eglGetError() == EGL14.EGL_CONTEXT_LOST;
            forget(c);
            if (isLost) startAgain();
        }
        return seconds;
    }

    /** The phone has reset its graphics chip, and everything on it is gone. */
    private void startAgain() {
        isReady = false;
        EGL14.eglDestroySurface(display, nowhere);
        EGL14.eglDestroyContext(display, gl);
        prepare();
    }

    // What can be drawn. All colours are already multiplied by their opacity.

    private void blend() {
        GLES30.glEnable(GLES30.GL_BLEND);
        GLES30.glBlendFunc(GLES30.GL_ONE, GLES30.GL_ONE_MINUS_SRC_ALPHA);
    }

    void object(float[] uniforms) { full(object, uniforms); }
    void light(float[] uniforms) { full(light, uniforms); }

    private void full(int program, float[] uniforms) {
        GLES30.glUseProgram(program);
        GLES30.glUniform4fv(program == object ? objectU : lightU, ObjectMotion.FLOATS / 4, uniforms, 0);
        GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3);
    }

    /** kind: 0 stars, 1 rain, 2 snow. */
    /** `amount` is their number. The last one is only partly visible. */
    void particles(int kind, float amount, float width, float height, float time, float lean, float wind, float stars) {
        if (amount <= 0) return;
        blend();
        GLES30.glUseProgram(sky);
        GLES30.glUniform4f(skySize, width, height, time, lean);
        GLES30.glUniform4f(skyLook, kind, wind, stars, amount);
        GLES30.glDrawArraysInstanced(GLES30.GL_TRIANGLE_STRIP, 0, 4, (int) Math.ceil(amount));
    }

    /** Eight numbers for each drop: centre, radius, stretch, opacity, seed, direction and nothing. */
    void drops(float[] data, int count, float width, float height, Sky colours) {
        if (count <= 0) return;
        blend();
        GLES30.glUseProgram(glass);
        GLES30.glUniform4f(glassSize, width, height, 0, 0);
        GLES30.glUniform4f(glassTop, colours.top[0], colours.top[1], colours.top[2], 1);
        GLES30.glUniform4f(glassBottom, colours.bottom[0], colours.bottom[1], colours.bottom[2], 1);
        dropData.clear();
        dropData.put(data, 0, count * 8);
        dropData.flip();
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, drops);
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, count * 32, dropData, GLES30.GL_STREAM_DRAW);
        for (int i = 0; i < 2; i++) {
            GLES30.glEnableVertexAttribArray(i);
            GLES30.glVertexAttribPointer(i, 4, GLES30.GL_FLOAT, false, 32, i * 16);
            GLES30.glVertexAttribDivisor(i, 1);
        }
        GLES30.glDrawArraysInstanced(GLES30.GL_TRIANGLE_STRIP, 0, 4, count);
        for (int i = 0; i < 2; i++) { GLES30.glVertexAttribDivisor(i, 0); GLES30.glDisableVertexAttribArray(i); }
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0);
    }

    // Preparation, once while the app starts

    private void prepare() {
        try {
            display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY);
            int[] version = new int[2];
            if (!EGL14.eglInitialize(display, version, 0, version, 1)) throw new IllegalStateException("No display");
            int[] wants = {EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
                    EGL14.EGL_RENDERABLE_TYPE, 0x40 /* OpenGL ES 3 */, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT | EGL14.EGL_PBUFFER_BIT, EGL14.EGL_NONE};
            EGLConfig[] found = new EGLConfig[1];
            int[] count = new int[1];
            if (!EGL14.eglChooseConfig(display, wants, 0, found, 0, 1, count, 0) || count[0] == 0) throw new IllegalStateException("No suitable colours");
            config = found[0];
            gl = EGL14.eglCreateContext(display, config, EGL14.EGL_NO_CONTEXT, new int[] {EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE}, 0);
            nowhere = EGL14.eglCreatePbufferSurface(display, config, new int[] {EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE}, 0);
            EGL14.eglMakeCurrent(display, nowhere, nowhere, gl);
            object = program("object.vert", "object.frag");
            light = program("full.vert", "light.frag");
            sky = program("sky.vert", "sky.frag");
            glass = program("glass.vert", "glass.frag");
            objectU = GLES30.glGetUniformLocation(object, "U");
            lightU = GLES30.glGetUniformLocation(light, "U");
            skySize = GLES30.glGetUniformLocation(sky, "size");
            skyLook = GLES30.glGetUniformLocation(sky, "look");
            glassSize = GLES30.glGetUniformLocation(glass, "size");
            glassTop = GLES30.glGetUniformLocation(glass, "top");
            glassBottom = GLES30.glGetUniformLocation(glass, "bottom");
            int[] buffer = new int[1];
            GLES30.glGenBuffers(1, buffer, 0);
            drops = buffer[0];
            isReady = true;
        } catch (Exception e) {
            // Then the app works without its characters. That is better than not at all.
            Log.e(TAG, "Can't draw", e);
        }
    }

    private static byte[] all(InputStream in) throws java.io.IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] part = new byte[16_384];
        for (int n; (n = in.read(part)) > 0; ) out.write(part, 0, n);
        in.close();
        return out.toByteArray();
    }

    private int program(String vertex, String fragment) throws java.io.IOException {
        String v = new String(all(context.getAssets().open("shaders/" + vertex + ".glsl")), StandardCharsets.UTF_8);
        String f = new String(all(context.getAssets().open("shaders/" + fragment + ".glsl")), StandardCharsets.UTF_8);
        int p = GLES30.glCreateProgram();
        int[] ok = new int[1];
        // Translating these programs takes a second or more on some phones. So the result is kept for the next start.
        String key = fragment + "-" + Integer.toHexString((v + f + GLES30.glGetString(GLES30.GL_RENDERER) + GLES30.glGetString(GLES30.GL_VERSION)).hashCode());
        File kept = new File(context.getCodeCacheDir(), key);
        if (kept.exists()) {
            try {
                byte[] b = all(new FileInputStream(kept));
                ByteBuffer data = ByteBuffer.allocateDirect(b.length).order(ByteOrder.nativeOrder());
                int format = data.put(b).getInt(0);
                data.position(4);
                GLES30.glProgramBinary(p, format, data.slice(), b.length - 4);
                GLES30.glGetProgramiv(p, GLES30.GL_LINK_STATUS, ok, 0);
                if (ok[0] != 0) return p;
            } catch (Exception e) {
                Log.w(TAG, "Kept program is of no use", e);
            }
            GLES30.glGetError();
            GLES30.glDeleteProgram(p);
            p = GLES30.glCreateProgram();
        }
        int a = shader(GLES30.GL_VERTEX_SHADER, v), b = shader(GLES30.GL_FRAGMENT_SHADER, f);
        GLES30.glAttachShader(p, a);
        GLES30.glAttachShader(p, b);
        GLES30.glProgramParameteri(p, GLES30.GL_PROGRAM_BINARY_RETRIEVABLE_HINT, 1);
        GLES30.glLinkProgram(p);
        GLES30.glGetProgramiv(p, GLES30.GL_LINK_STATUS, ok, 0);
        if (ok[0] == 0) throw new IllegalStateException(fragment + ": " + GLES30.glGetProgramInfoLog(p));
        GLES30.glDeleteShader(a);
        GLES30.glDeleteShader(b);
        keep(p, kept);
        return p;
    }

    private void keep(int p, File file) {
        try {
            int[] length = new int[1], format = new int[1];
            GLES30.glGetProgramiv(p, GLES30.GL_PROGRAM_BINARY_LENGTH, length, 0);
            if (length[0] <= 0) return;
            ByteBuffer data = ByteBuffer.allocateDirect(length[0]).order(ByteOrder.nativeOrder());
            GLES30.glGetProgramBinary(p, length[0], length, 0, format, 0, data);
            if (GLES30.glGetError() != GLES30.GL_NO_ERROR) return;
            byte[] b = new byte[length[0]];
            data.get(b);
            byte[] head = ByteBuffer.allocate(4).order(ByteOrder.nativeOrder()).putInt(format[0]).array();
            try (FileOutputStream out = new FileOutputStream(file)) { out.write(head); out.write(b); }
        } catch (Exception e) {
            Log.w(TAG, "Can't keep the program", e);
        }
    }

    private static int shader(int type, String source) {
        int s = GLES30.glCreateShader(type);
        GLES30.glShaderSource(s, source);
        GLES30.glCompileShader(s);
        int[] ok = new int[1];
        GLES30.glGetShaderiv(s, GLES30.GL_COMPILE_STATUS, ok, 0);
        if (ok[0] == 0) throw new IllegalStateException(GLES30.glGetShaderInfoLog(s));
        return s;
    }
}
