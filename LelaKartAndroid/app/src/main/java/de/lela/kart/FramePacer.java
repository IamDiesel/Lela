package de.lela.kart;

import android.os.Handler;
import android.os.HandlerThread;
import android.os.Process;
import android.util.Log;
import android.view.Choreographer;
import android.view.Surface;

import java.io.File;
import java.io.FileWriter;
import java.io.IOException;
import java.util.Arrays;
import java.util.Locale;

/**
 * Bildtakt des Spiels. Jedes Bild beginnt mit der Auffrischung des Bildschirms statt nach einer Schlafpause, und das
 * Spiel rechnet genau um deren Abstand weiter. So ruecken alle Karts von Bild zu Bild gleich weit vor. Braucht ein Bild
 * zu lange, beginnt das naechste sofort.
 *
 * Nebenbei schreibt die Klasse alle zehn Sekunden eine Zeile ins Protokoll (LelaTakt) und in takt.txt.
 */
final class FramePacer implements Choreographer.FrameCallback {
    private static final long FRAME_NS   = 16_666_667L;          // hoechstens rund 60 Bilder je Sekunde
    private static final long MIN_GAP_NS = FRAME_NS * 6 / 10;    // schnellere Bildschirme: Auffrischungen auslassen
    private static final long PATIENCE_MS = 25;                  // kommt kein Takt, geht es trotzdem weiter
    private static final long REPORT_NS  = 10_000_000_000L;
    private static final long MAX_LOG    = 200_000;

    private final HandlerThread mThread = new HandlerThread("LelaTakt", Process.THREAD_PRIORITY_DISPLAY);
    private final Object mLock = new Object();
    private Handler mHandler;
    private boolean mRunning = false, mResting = false;
    private long mTickNs = 0;                                    // Zeitpunkt der letzten Auffrischung, die zaehlt
    private boolean mFresh = false;                              // seit dem letzten Bild gab es eine neue
    private long mGapNs = 0;                                     // gewuenschter Abstand der Bilder, 0 = keiner
    private long mShownNs = 0;                                   // Auffrischung, zu der das laufende Bild gehoert

    private final File mLog;
    private final float[] mGameMs = new float[2048], mShowMs = new float[2048];
    private int mFrames = 0, mLate = 0, mPackets = 0;
    private final java.util.function.IntSupplier mWifiMhz;
    private long mReportNs = 0;

    FramePacer(File dir, java.util.function.IntSupplier wifiMhz) {
        mLog = dir != null ? new File(dir, "takt.txt") : null;
        mWifiMhz = wifiMhz;
    }

    /** Hoechstens so viele Bilder je Sekunde, 0 = bei jeder Auffrischung eins. Nur vom Zeichenthread rufen. */
    void cap(int fps) { mGapNs = fps > 0 ? 1_000_000_000L / fps : 0; }

    /** So viele Netzpakete kamen in diesem Bild an. */
    void received(int packets) { mPackets += packets; }

    void start() {
        mRunning = true;
        mThread.start();
        mHandler = new Handler(mThread.getLooper());
        mHandler.post(() -> Choreographer.getInstance().postFrameCallback(this));
    }

    /** Das Spiel steht still, bis resume() kommt. */
    void pause() { synchronized (mLock) { mResting = true; } }

    /** Weiter nach pause(): Die Zeit dazwischen zaehlt weder fuer das Spiel noch fuer die Messwerte. */
    void resume() {
        synchronized (mLock) { mResting = mFresh = false; mShownNs = 0; }
        mFrames = mLate = mPackets = 0;
        mReportNs = 0;
        mHandler.post(() -> {
            Choreographer.getInstance().removeFrameCallback(this);      // nie zweimal anmelden
            Choreographer.getInstance().postFrameCallback(this);
        });
    }

    void stop() {
        synchronized (mLock) { mRunning = false; mLock.notifyAll(); }
        mThread.quitSafely();
    }

    @Override public void doFrame(long ns) {
        synchronized (mLock) {
            if (!mRunning || mResting) return;
            if (ns - mTickNs >= MIN_GAP_NS) {
                mTickNs = ns;
                mFresh = true;
                mLock.notifyAll();
            }
        }
        Choreographer.getInstance().postFrameCallback(this);
    }

    /** Wartet auf den Beginn des naechsten Bildes. Liefert, um wie viele Sekunden das Spiel weiterrechnen soll. */
    double next() throws InterruptedException {
        synchronized (mLock) {
            // Mit Grenze zaehlt erst die Auffrischung, bei der das vorige Bild lange genug stand (halbes Bild Spielraum)
            final long due = mGapNs > 0 && mShownNs != 0 ? mShownNs + mGapNs - FRAME_NS / 2 : 0;
            long until = System.currentTimeMillis() + PATIENCE_MS + mGapNs / 1_000_000L, left;
            while (mRunning && (!mFresh || mTickNs < due) && (left = until - System.currentTimeMillis()) > 0) mLock.wait(left);
            long now = mFresh ? mTickNs : System.nanoTime();
            mFresh = false;
            long step = mShownNs == 0 ? FRAME_NS : Math.max(1_000_000L, now - mShownNs);
            mShownNs = now;
            if (step > Math.max(FRAME_NS, mGapNs) + FRAME_NS / 2) mLate++;
            return step * 1e-9;
        }
    }

    /** Sagt Android, dass diese Flaeche 60 Bilder je Sekunde zeigt; sonst drosselt es sparsame Bildschirme. */
    static void ask60(Surface s) {
        if (android.os.Build.VERSION.SDK_INT < 30 || s == null || !s.isValid()) return;
        try {
            s.setFrameRate(60.0f, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
        } catch (IllegalStateException ignored) {                // Flaeche ist gerade verschwunden
        }
    }

    /** Messwerte eines Bildes: Rechnen und Zeichnen im Spiel, danach Anzeigen. what beschreibt Bildgroesse und Ziel. */
    void measured(long gameNs, long showNs, String what) {
        if (mFrames < mGameMs.length) {
            mGameMs[mFrames] = gameNs * 1e-6f;
            mShowMs[mFrames++] = showNs * 1e-6f;
        }
        long now = System.nanoTime();
        if (mReportNs == 0) mReportNs = now;
        if (now - mReportNs < REPORT_NS) return;
        Arrays.sort(mGameMs, 0, mFrames);
        Arrays.sort(mShowMs, 0, mFrames);
        int mid = mFrames / 2, p95 = mFrames * 95 / 100;
        String line = String.format(Locale.ROOT, "%tT %s fps=%.1f spaet=%d spiel=%.1f/%.1f ms anzeige=%.1f/%.1f ms (Mitte/95%%) pakete=%.0f/s wlan=%d MHz",
                new java.util.Date(), what, mFrames * 1e9 / (now - mReportNs), mLate,
                mGameMs[mid], mGameMs[p95], mShowMs[mid], mShowMs[p95],
                mPackets * 1e9 / (now - mReportNs), mWifiMhz.getAsInt());
        Log.i("LelaTakt", line);
        if (mLog != null) {
            try (FileWriter w = new FileWriter(mLog, mLog.length() < MAX_LOG)) {
                w.write(line + "\n");
            } catch (IOException ignored) {                      // nur ein Protokoll
            }
        }
        mFrames = mLate = mPackets = 0;
        mReportNs = now;
    }
}
