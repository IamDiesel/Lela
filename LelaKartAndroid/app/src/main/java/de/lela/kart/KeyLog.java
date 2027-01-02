package de.lela.kart;

import android.os.Handler;
import android.os.HandlerThread;
import android.os.Process;

import java.io.File;
import java.io.FileWriter;
import java.io.IOException;
import java.util.Locale;

/**
 * Fehlersuche: schreibt mit, welche Tasten der Controller Android wirklich meldet, nach tasten.txt neben takt.txt.
 * Anlass: Der Drift blieb am Geraet zeitweise aus, solange Gas gehalten wurde (siehe core/pad_trace.lua im Spiel).
 * Eine Zeile je Druck und Loslassen: Uhrzeit, Platz des Controllers, Taste, danach alle gehaltenen Tasten (Bits wie PAD_A
 * bis PAD_R2 in MainActivity). Ist der Fall geklaert, kann die Klasse wieder weg.
 */
final class KeyLog {
    private static final long FLUSH_MS = 5_000, MAX_LOG = 400_000;

    private final File mFile;
    private final HandlerThread mThread = new HandlerThread("LelaTasten", Process.THREAD_PRIORITY_BACKGROUND);
    private final Handler mHandler;
    private final StringBuilder mLines = new StringBuilder();
    private boolean mPending = false;

    KeyLog(File dir) {
        mFile = dir != null ? new File(dir, "tasten.txt") : null;
        mThread.start();
        mHandler = new Handler(mThread.getLooper());
    }

    /** Taste gedrueckt oder losgelassen. Geschrieben wird gesammelt und nie auf dem Thread, der die Tasten annimmt. */
    synchronized void key(int pad, String key, boolean down, int held) {
        if (mFile == null) return;
        long now = System.currentTimeMillis();
        mLines.append(String.format(Locale.ROOT, "%tT.%03d %d %s%s %02x\n", now, now % 1000, pad, down ? "+" : "-", key, held));
        if (mPending) return;
        mPending = true;
        mHandler.postDelayed(this::flush, FLUSH_MS);
    }

    void stop() {
        mHandler.post(this::flush);
        mThread.quitSafely();
    }

    private void flush() {
        String text;
        synchronized (this) {
            text = mLines.toString();
            mLines.setLength(0);
            mPending = false;
        }
        if (text.isEmpty()) return;
        try (FileWriter w = new FileWriter(mFile, mFile.length() < MAX_LOG)) {
            w.write(text);
        } catch (IOException ignored) {                          // nur ein Protokoll
        }
    }
}
