package de.lela.kart;

import android.app.Activity;
import android.app.Presentation;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.hardware.display.DisplayManager;
import android.os.Bundle;
import android.view.Display;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.Window;
import android.view.WindowManager;

/**
 * Bild am Fernseher. Statt das Handy zu spiegeln, bekommt ein angeschlossener Fernseher (HDMI) ein eigenes Bild in
 * seinem Format. Viele Fernseher schneiden den Rand ab und verraten das nicht, deshalb gibt es je Bildschirm einen
 * einstellbaren Rand.
 */
final class TvScreen implements DisplayManager.DisplayListener {
    interface Listener {
        /** Fernseher kam dazu, ging weg oder hat eine neue Groesse. */
        void onTvChanged();
        /** Dieser Fernseher ist zum ersten Mal da: Rand einstellen lassen. */
        void onNewTv();
    }

    static final int MAX_MARGIN = 12;      // Prozent je Seite

    private final Activity mActivity;
    private final Listener mListener;
    private final DisplayManager mDisplays;
    private final SharedPreferences mPrefs;
    private final Paint mPaint = new Paint();
    private final Paint mGuidePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF mDest = new RectF();
    private Output mWindow;
    // Der Zeichenthread liest, der UI-Thread schreibt.
    private volatile Stage mStage;
    private final Stage.Gpu mGpu;
    private final ShowBitmap mShowBitmap;
    private Bitmap mGuideBmp;
    private volatile float mAspect = 0.0f;  // 0 = kein Fernseher
    private volatile int mMargin = 0;
    private volatile boolean mGuide = false;

    /** Wie Stage.Gpu.show, aber mit einem Bild aus dem Speicher. */
    interface ShowBitmap { boolean show(int slot, Bitmap bmp, float left, float top, float right, float bottom, boolean smooth); }

    TvScreen(Activity activity, Listener listener, Stage.Gpu gpu, ShowBitmap showBitmap) {
        mGpu = gpu;
        mShowBitmap = showBitmap;
        mActivity = activity;
        mListener = listener;
        mDisplays = (DisplayManager) activity.getSystemService(Context.DISPLAY_SERVICE);
        mPrefs = activity.getSharedPreferences("fernseher", Context.MODE_PRIVATE);
    }

    void start() {
        if (mDisplays == null) return;
        mDisplays.registerDisplayListener(this, null);
        refresh();
    }

    void stop() {
        if (mDisplays != null) mDisplays.unregisterDisplayListener(this);
        close();
    }

    boolean active() { return mAspect > 0.0f; }
    float aspect() { return mAspect; }
    int margin() { return mMargin; }

    void setMargin(int percent) {
        mMargin = Math.max(0, Math.min(MAX_MARGIN, percent));
        if (mWindow != null) mPrefs.edit().putInt(key(mWindow.getDisplay()), mMargin).apply();
    }

    /** Zeigt Eckmarken und Anleitung auf dem Fernseher. */
    void setGuide(boolean on) { mGuide = on; }

    @Override public void onDisplayAdded(int id) { refresh(); }
    @Override public void onDisplayRemoved(int id) { refresh(); }
    @Override public void onDisplayChanged(int id) {}

    private static String key(Display d) { return "rand_" + d.getName(); }

    private void refresh() {
        Display[] all = mDisplays.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION);
        Display tv = all.length > 0 ? all[0] : null;
        if (mWindow != null) {
            if (tv != null && mWindow.getDisplay().getDisplayId() == tv.getDisplayId() && mWindow.isShowing()) return;
            close();
        }
        if (tv == null || mActivity.isFinishing()) return;
        Output w = new Output(tv);
        try {
            w.show();
        } catch (WindowManager.InvalidDisplayException e) {
            return;                          // schon wieder abgezogen: das Handy spielt allein weiter
        }
        mWindow = w;
        boolean known = mPrefs.contains(key(tv));
        mMargin = mPrefs.getInt(key(tv), 0);
        if (!known) mListener.onNewTv();
    }

    private void close() {
        Output w = mWindow;
        mWindow = null;
        mGuide = false;
        if (w != null) w.dismiss();
        setStage(null, 0, 0);
    }

    private void setStage(Stage stage, int w, int h) {
        mStage = stage;
        mAspect = (stage != null && h > 0) ? (float) w / h : 0.0f;
        mListener.onTvChanged();
    }

    /** Vom Zeichenthread: das fertige Spielbild auf den Fernseher bringen. onGpu: Es liegt bei der Grafikeinheit, nicht in bmp. */
    void draw(Bitmap bmp, Rect src, boolean smooth, boolean onGpu) {
        Stage stage = mStage;
        if (stage == null) return;
        if (!onGpu) {
            stage.draw(c -> {
                paintGame(c, bmp, src, smooth);
                if (mGuide) drawGuide(c);
            });
            return;
        }
        if (!mGuide) {
            mGuideBmp = null;
            stage.show(src, mMargin, smooth, mDest);
            return;
        }
        // Eckmarken malt Android, die Grafikeinheit zeigt nur das fertige Blatt
        if (mGuideBmp == null) mGuideBmp = Bitmap.createBitmap(Math.round(720 * mAspect), 720, Bitmap.Config.RGB_565);
        Canvas c = new Canvas(mGuideBmp);
        c.drawColor(Color.BLACK);
        drawGuide(c);
        Rect full = new Rect(0, 0, mGuideBmp.getWidth(), mGuideBmp.getHeight());
        stage.show(mGuideBmp, full, mDest, mShowBitmap);
    }

    private void paintGame(Canvas c, Bitmap bmp, Rect src, boolean smooth) {
        fit(src, c.getWidth(), c.getHeight(), mMargin, mDest);
        mPaint.setFilterBitmap(smooth);
        c.drawColor(Color.BLACK);
        c.drawBitmap(bmp, src, mDest, mPaint);
    }

    /** Groesstes Bild im richtigen Seitenverhaeltnis, mittig, mit margin Prozent Rand je Seite. */
    static void fit(Rect src, int vw, int vh, int margin, RectF out) {
        float room = 1.0f - margin * 0.02f;
        float sc = Math.min(vw * room / src.width(), vh * room / src.height());
        float dw = src.width() * sc, dh = src.height() * sc;
        out.set((vw - dw) * 0.5f, (vh - dh) * 0.5f, (vw + dw) * 0.5f, (vh + dh) * 0.5f);
    }

    /** Eckwinkel genau in den Ecken des nutzbaren Bereichs: Sieht man alle vier, passt das Bild. */
    private void drawGuide(Canvas c) {
        float w = c.getWidth(), h = c.getHeight(), u = h / 100.0f;
        float mx = w * mMargin * 0.01f, my = h * mMargin * 0.01f;
        c.drawColor(Color.argb(190, 27, 31, 68));
        mGuidePaint.setStyle(Paint.Style.FILL);
        mGuidePaint.setColor(Color.rgb(255, 205, 60));
        float len = 14 * u, th = 1.6f * u;
        for (int i = 0; i < 4; i++) {
            boolean right = (i & 1) != 0, low = (i & 2) != 0;
            float x = right ? w - mx : mx, y = low ? h - my : my;
            float x2 = right ? x - len : x + len, y2 = low ? y - len : y + len;
            float xt = right ? x - th : x + th, yt = low ? y - th : y + th;
            c.drawRect(Math.min(x, x2), Math.min(y, yt), Math.max(x, x2), Math.max(y, yt), mGuidePaint);
            c.drawRect(Math.min(x, xt), Math.min(y, y2), Math.max(x, xt), Math.max(y, y2), mGuidePaint);
        }
        mGuidePaint.setTextAlign(Paint.Align.CENTER);
        mGuidePaint.setTypeface(Typeface.DEFAULT_BOLD);
        mGuidePaint.setColor(Color.WHITE);
        mGuidePaint.setTextSize(6.5f * u);
        c.drawText("Siehst du alle vier gelben Ecken ganz?", w * 0.5f, h * 0.42f, mGuidePaint);
        mGuidePaint.setTextSize(4.6f * u);
        c.drawText("Steuerkreuz links: kleiner   ·   rechts: größer   ·   A: passt", w * 0.5f, h * 0.54f, mGuidePaint);
        c.drawText("Bildgröße " + (100 - 2 * mMargin) + " %", w * 0.5f, h * 0.64f, mGuidePaint);
    }

    /** Das Fenster auf dem Fernseher. Tasten gehen immer an das Spiel auf dem Handy. */
    private final class Output extends Presentation implements SurfaceHolder.Callback {
        private Stage mOwn;

        Output(Display display) { super(mActivity, display); }

        @Override protected void onCreate(Bundle state) {
            super.onCreate(state);
            Window win = getWindow();
            if (win != null) {
                win.addFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_FULLSCREEN
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            }
            setCancelable(false);
            SurfaceView view = new SurfaceView(getContext());
            mOwn = new Stage(mActivity, view, mGpu, 1);
            view.getHolder().addCallback(this);
            setContentView(view);
        }

        @Override public boolean dispatchKeyEvent(KeyEvent ev) { return mActivity.dispatchKeyEvent(ev); }
        @Override public boolean dispatchGenericMotionEvent(MotionEvent ev) {
            return mActivity.dispatchGenericMotionEvent(ev);
        }

        @Override public void surfaceCreated(SurfaceHolder holder) { mOwn.created(); }
        @Override public void surfaceChanged(SurfaceHolder holder, int format, int w, int h) {
            FramePacer.ask60(holder.getSurface());
            mOwn.changed(holder, w, h);
            if ((mWindow == this || mWindow == null) && mStage != mOwn) setStage(mOwn, w, h);
        }
        @Override public void surfaceDestroyed(SurfaceHolder holder) {
            mOwn.gone();
            if (mStage == mOwn && !mOwn.swapping()) setStage(null, 0, 0);
        }
    }
}
