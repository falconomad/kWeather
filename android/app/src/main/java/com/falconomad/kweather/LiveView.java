package com.falconomad.kweather;

import android.content.Context;
import android.graphics.SurfaceTexture;
import android.view.TextureView;

/** A clear view that the painter draws on. It moves, scrolls and fades like every other view. */
class LiveView extends TextureView implements TextureView.SurfaceTextureListener {
    private final Painter painter;
    private Painter.Canvas3D canvas;

    LiveView(Context context) {
        super(context);
        painter = Painter.get(context);
        setOpaque(false);
        setSurfaceTextureListener(this);
        // Nothing here needs more than 60 pictures a second. Newer phones may then keep the whole screen calmer.
        if (android.os.Build.VERSION.SDK_INT >= 35) setRequestedFrameRate(60);
    }

    /** `sharpness` is pixels per point. */
    boolean paint(double sharpness, Painter.Job job, Painter.Done done) {
        if (canvas == null || getWidth() == 0) return false;
        double scale = sharpness / Ui.density(getContext());
        return canvas.paint((int) Math.round(getWidth() * scale), (int) Math.round(getHeight() * scale), job, done);
    }

    @Override public void onSurfaceTextureAvailable(SurfaceTexture texture, int width, int height) { canvas = painter.new Canvas3D(texture); }
    @Override public void onSurfaceTextureSizeChanged(SurfaceTexture texture, int width, int height) { if (canvas != null) canvas.isStale = true; }
    @Override public void onSurfaceTextureUpdated(SurfaceTexture texture) { }
    @Override public boolean onSurfaceTextureDestroyed(SurfaceTexture texture) {
        if (canvas != null) canvas.release();
        canvas = null;
        return false;       // the painter lets go of it when it has finished
    }
}
