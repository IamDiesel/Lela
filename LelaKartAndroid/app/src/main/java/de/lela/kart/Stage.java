package de.lela.kart;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Rect;
import android.graphics.RectF;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;

/**
 * Eine Bildflaeche, das Handy oder der Fernseher. Entweder malt Android ein fertiges Bild darauf (Canvas) oder die
 * Grafikeinheit zeigt ihr Bild direkt (show). Beides zugleich geht nicht: Android bindet eine Flaeche an den Ersten, der sie
 * benutzt. Beim Wechsel wird sie deshalb einmal neu angelegt, das dauert ein paar Bilder.
 */
final class Stage {
    interface Painter { void paint(Canvas c); }
    /** Fuer die Engine: Flaeche uebernehmen (null = abgeben) und Bild anzeigen. */
    interface Gpu {
        boolean take(int slot, Surface surface);
        boolean show(int slot, float left, float top, float right, float bottom, boolean smooth);
    }

    private static final int FREE = 0, CANVAS = 1, GPU = 2;

    private final Activity mActivity;
    private final SurfaceView mView;
    private final Gpu mGpu;
    private final int mSlot;
    private final Object mLock = new Object();       // haelt die Flaeche fest, solange gezeichnet wird
    private SurfaceHolder mHolder;
    private int mWidth, mHeight, mUse = FREE;
    private boolean mSwapping = false;

    Stage(Activity activity, SurfaceView view, Gpu gpu, int slot) {
        mActivity = activity;
        mView = view;
        mGpu = gpu;
        mSlot = slot;
    }

    /** Aus surfaceCreated: eine neue, unbenutzte Flaeche. */
    void created() {
        synchronized (mLock) { mUse = FREE; mSwapping = false; }
    }

    /** Aus surfaceChanged. */
    void changed(SurfaceHolder holder, int w, int h) {
        synchronized (mLock) { mHolder = holder; mWidth = w; mHeight = h; }
    }

    /** Aus surfaceDestroyed: wartet, bis das laufende Bild fertig ist. */
    void gone() {
        synchronized (mLock) { mHolder = null; }
    }

    /** Vom Zeichenthread: mit Canvas malen. */
    void draw(Painter p) {
        synchronized (mLock) {
            if (!prepare(CANVAS)) return;
            Canvas c = null;
            try {
                c = mHolder.lockHardwareCanvas();
                if (c != null) p.paint(c);
            } catch (IllegalStateException e) {
                c = null;                            // Flaeche ist gerade verschwunden
            } finally {
                if (c != null) mHolder.unlockCanvasAndPost(c);
            }
        }
    }

    /** Vom Zeichenthread: das letzte Bild der Engine anzeigen, src = seine Groesse, out = wo es auf der Flaeche liegt. */
    void show(Rect src, int margin, boolean smooth, RectF out) {
        synchronized (mLock) {
            if (!prepare(GPU)) return;
            TvScreen.fit(src, mWidth, mHeight, margin, out);
            mGpu.show(mSlot, out.left, out.top, out.right, out.bottom, smooth || src.width() > mWidth);
        }
    }

    /** Ein Bild aus dem Speicher ueber die Grafikeinheit zeigen. */
    void show(Bitmap bmp, Rect src, RectF out, TvScreen.ShowBitmap how) {
        synchronized (mLock) {
            if (!prepare(GPU)) return;
            TvScreen.fit(src, mWidth, mHeight, 0, out);
            how.show(mSlot, bmp, out.left, out.top, out.right, out.bottom, true);
        }
    }

    /** Die Flaeche wird gerade neu angelegt und kommt gleich wieder. */
    boolean swapping() {
        synchronized (mLock) { return mSwapping; }
    }

    private boolean prepare(int use) {
        if (mHolder == null || mSwapping) return false;
        Surface s = mHolder.getSurface();
        if (s == null || !s.isValid()) return false;
        if (mUse == use) return true;
        if (mUse != FREE) {
            if (mUse == GPU) mGpu.take(mSlot, null);
            mSwapping = true;
            mActivity.runOnUiThread(() -> {
                mView.setVisibility(View.GONE);
                mView.post(() -> mView.setVisibility(View.VISIBLE));
            });
            return false;
        }
        if (use == GPU && !mGpu.take(mSlot, s)) return false;
        mUse = use;
        return true;
    }
}
