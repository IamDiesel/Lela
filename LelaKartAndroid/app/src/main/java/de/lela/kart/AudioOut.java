package de.lela.kart;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioDeviceCallback;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;

/**
 * Tonausgabe des Spiels samt Wahl des Geraets.
 *
 * Android schickt den Ton nicht von selbst zum Fernseher: Neuere Versionen (gesehen auf dem Pixel 9 Pro, Android 17)
 * fuehren HDMI als "nicht automatisch" und bleiben bei Kopfhoerer oder Lautsprecher. Die App muss den Fernseher deshalb
 * ausdruecklich verlangen (setPreferredDevice). Das gilt nur fuer dieses Spiel, nicht fuer andere Apps.
 */
final class AudioOut extends AudioDeviceCallback {
    /** Fuellt den Puffer mit dem naechsten Stueck Ton. */
    interface Source { void fill(short[] pcm, int samples); }

    // Gleiche Werte wie game.audio_out() in LelaHostEngine.cpp und core/mp.lua
    static final int AUTO = 0, TV = 1, HEADPHONES = 2, PHONE = 3;

    /** PLAY normal, SILENT stumm weiterrechnen (WLAN-Spiel im Hintergrund), HALT ganz anhalten. */
    enum Mode { PLAY, SILENT, HALT }

    private static final int RATE = 22050, CHUNK = 256;
    private static final int CHECK_EVERY = RATE / CHUNK / 2;    // rund zweimal je Sekunde nachsehen, wo der Ton ankommt

    private final AudioManager mManager;
    private final Source mSource;
    private final Object mLock = new Object();
    private AudioTrack mTrack;             // geschuetzt durch mLock
    private int mWish = AUTO;              // geschuetzt durch mLock
    private final Object mModeLock = new Object();
    private volatile Mode mMode = Mode.PLAY;
    private Thread mThread;
    private volatile boolean mRunning;
    private volatile int mAvailable;       // Bit (1 << TV) usw. fuer jedes angeschlossene Ziel
    private volatile int mActual;          // Ziel, das gerade wirklich spielt; AUTO = unbekannt

    AudioOut(Context context, Source source) {
        mManager = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
        mSource = source;
    }

    void start() {
        mRunning = true;
        if (mManager != null) mManager.registerAudioDeviceCallback(this, null);
        mThread = new Thread(this::loop, "LelaAudio");
        mThread.start();
    }

    void stop() {
        mRunning = false;
        setMode(Mode.SILENT);                                   // weckt die Schleife, falls sie steht
        if (mManager != null) mManager.unregisterAudioDeviceCallback(this);
        try { if (mThread != null) mThread.join(1000); } catch (InterruptedException ignored) {}
    }

    /** Wunsch aus dem Spielmenue. Darf in jedem Bild gerufen werden. */
    void choose(int wish) {
        synchronized (mLock) {
            if (wish == mWish) return;
            mWish = wish;
            route();
        }
    }

    void setMode(Mode mode) {
        synchronized (mModeLock) { mMode = mode; mModeLock.notifyAll(); }
    }

    /** Vom Tonthread: Betriebsart auf die Ausgabe uebertragen, bei HALT hier warten. */
    private void follow(AudioTrack track) throws InterruptedException {
        if (mMode == Mode.HALT) {
            track.pause();
            track.flush();
            synchronized (mModeLock) { while (mMode == Mode.HALT) mModeLock.wait(); }
            track.play();
        }
        track.setVolume(mMode == Mode.PLAY ? 1.0f : 0.0f);
    }

    int available() { return mAvailable; }
    int actual() { return mActual; }

    @Override public void onAudioDevicesAdded(AudioDeviceInfo[] added) { synchronized (mLock) { route(); } }
    @Override public void onAudioDevicesRemoved(AudioDeviceInfo[] removed) { synchronized (mLock) { route(); } }

    /** Ziel aussuchen und verlangen. Nur mit mLock rufen. */
    private void route() {
        AudioDeviceInfo[] best = new AudioDeviceInfo[PHONE + 1];
        int available = 0;
        if (mManager != null) {
            for (AudioDeviceInfo d : mManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)) {
                int kind = kindOf(d);
                if (kind == AUTO) continue;
                available |= 1 << kind;
                if (best[kind] == null || rank(d) > rank(best[kind])) best[kind] = d;
            }
        }
        mAvailable = available;
        if (mTrack == null) return;
        // Automatisch: Der Fernseher hat Vorrang, ohne ihn entscheidet Android wie gewohnt (null). Ein gewaehltes
        // Geraet, das gerade fehlt, zaehlt wie "Automatisch", bis es wieder da ist.
        AudioDeviceInfo want = best[mWish];
        if (want == null) want = best[TV];
        mTrack.setPreferredDevice(want);
    }

    private static int kindOf(AudioDeviceInfo d) {
        if (d == null) return AUTO;
        switch (d.getType()) {
            case AudioDeviceInfo.TYPE_HDMI:
            case AudioDeviceInfo.TYPE_HDMI_ARC:
            case AudioDeviceInfo.TYPE_HDMI_EARC:
                return TV;
            case AudioDeviceInfo.TYPE_WIRED_HEADPHONES:
            case AudioDeviceInfo.TYPE_WIRED_HEADSET:
            case AudioDeviceInfo.TYPE_USB_HEADSET:
            case AudioDeviceInfo.TYPE_USB_DEVICE:
            case AudioDeviceInfo.TYPE_BLE_HEADSET:
            case AudioDeviceInfo.TYPE_BLE_SPEAKER:
            case AudioDeviceInfo.TYPE_BLUETOOTH_A2DP:
            case AudioDeviceInfo.TYPE_HEARING_AID:
                return HEADPHONES;
            case AudioDeviceInfo.TYPE_BUILTIN_SPEAKER:
                return PHONE;
            default:
                return AUTO;               // Hoermuschel, Telefonie und Aehnliches
        }
    }

    /** Sind mehrere Kopfhoerer da, gewinnen die mit Kabel: Die hat gerade jemand eingesteckt. */
    private static int rank(AudioDeviceInfo d) {
        switch (d.getType()) {
            case AudioDeviceInfo.TYPE_WIRED_HEADPHONES:
            case AudioDeviceInfo.TYPE_WIRED_HEADSET:
                return 3;
            case AudioDeviceInfo.TYPE_USB_HEADSET:
                return 2;
            case AudioDeviceInfo.TYPE_USB_DEVICE:
                return 0;
            default:
                return 1;
        }
    }

    private static AudioTrack open() {
        int minBuf = AudioTrack.getMinBufferSize(RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT);
        return new AudioTrack.Builder()
                .setAudioAttributes(new AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_GAME)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build())
                .setAudioFormat(new AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(RATE)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build())
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setBufferSizeInBytes(Math.max(minBuf, CHUNK * 4))
                .build();
    }

    private void loop() {
        final short[] pcm = new short[CHUNK];
        while (mRunning) {
            AudioTrack track = null;
            try {
                track = open();
                synchronized (mLock) { mTrack = track; route(); }
                track.play();
                Mode mode = Mode.PLAY;
                for (int n = 0; mRunning; n++) {
                    if (mode != mMode) {
                        follow(track);
                        mode = mMode;
                    }
                    mSource.fill(pcm, CHUNK);
                    if (track.write(pcm, 0, CHUNK) < 0) break;   // Ausgabe weggefallen: unten neu oeffnen
                    if (n % CHECK_EVERY == 0) mActual = kindOf(track.getRoutedDevice());
                }
            } catch (InterruptedException e) {
                return;
            } catch (IllegalStateException | UnsupportedOperationException e) {
                android.util.Log.w("LelaKart", "Tonausgabe: " + e);
            } finally {
                synchronized (mLock) { mTrack = null; }
                if (track != null) track.release();
            }
            if (mRunning) {
                try { Thread.sleep(200); } catch (InterruptedException e) { return; }
            }
        }
    }
}
