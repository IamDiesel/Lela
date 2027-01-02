package de.lela.kart;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.res.AssetManager;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.input.InputManager;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.Bundle;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.RelativeSizeSpan;
import android.util.TypedValue;
import android.view.Display;
import android.view.Gravity;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;

public class MainActivity extends Activity implements SurfaceHolder.Callback,
        InputManager.InputDeviceListener, SensorEventListener, TvScreen.Listener {

    static {
        System.loadLibrary("lolakart");
    }

    private native boolean nativeInit(String gamesRoot, String gameId, String deviceName, int webPort);
    private native void nativeShutdown();
    private native boolean nativeReload();
    private native boolean nativeSwitchGame(String gameId);
    private native String[] nativeListGames();
    private native void nativeSetImu(boolean available, float steer, float pitchBack, boolean tapEdge);
    private native void nativeRecenterImu();
    private native void nativeSetInput(boolean left, boolean right, boolean up, boolean down,
                                       boolean jump, boolean action, boolean drift, boolean brake, boolean item,
                                       boolean confirm, boolean back, boolean start,
                                       float steerAxis, boolean hasGamepad, int padBits, int[] morePads, int[] rawPads, int source,
                                       int touchCount, int[] touchesXY);
    private native void nativeSetPadInfo(int n, String id, String name);
    // bmp = null: Das Bild bleibt, wo es entstanden ist, nativeShow zeigt es an. stats[8] = Grafikeinheit gewuenscht
    private native int[] nativeTickRender(Bitmap bmp, double stepSec);
    private native boolean nativeSetSurface(int slot, Surface surface);
    private native boolean nativeShow(int slot, Bitmap bmp, float left, float top, float right, float bottom, boolean smooth);
    private native void nativeSetScreenAspect(float aspect);
    private native boolean nativeMayRest();
    private native String nativeGetLocalIp();
    private native void nativeFillAudio(short[] pcmBuf, int numSamples);
    private native int nativeSyncAudioOut(int available, int actual);

    private static final int CANVAS_W = 640;
    private static final int CANVAS_H = 332;
    private static final int MAX_BMP_W = 2048;
    private static final int MAX_BMP_H = 1080;
    private static final int WEB_PORT = 8080;

    private static final int SRC_TOUCH    = 0;
    private static final int SRC_IMU      = 1;
    private static final int SRC_GAMEPAD  = 2;
    private static final int SRC_KEYBOARD = 3;

    private SurfaceView mSurface;
    private Stage mStage;                      // Bildflaeche des Handys
    private TextView mMenuButton;              // kleiner Knopf im Spielbild, fuer Geraete ohne Controller
    private AlertDialog mAppMenu;
    private AlertDialog mTvDialog;
    private TvScreen mTv;                      // eigenes Bild fuer einen angeschlossenen Fernseher
    private boolean mAskTv = false;            // neuer Fernseher: nach dem Rand fragen, sobald dort ein Bild steht
    private volatile float mPhoneAspect = 0.0f;
    private volatile float mFps = 0.0f;
    private volatile long mLastTouchMs = 0;
    private Bitmap mBitmap;
    private volatile boolean mRunning = false;
    // Verlaesst jemand das Spiel, nimmt Android die Flaeche weg. Wird dann noch ein Bild fertig, stuerzt die App ab.
    // Deshalb malt der Zeichenthread nur zwischen onResume und onPause und Stage haelt die Flaeche dabei fest.
    private volatile boolean mInFront = false;
    // Liegt die App ganz im Hintergrund (onStop bis onStart), steht das Spiel still, ausser andere Geraete spielen mit.
    private final Object mAwayLock = new Object();
    private volatile boolean mAway = false;
    private Thread mRenderThread;
    private KeyLog mKeyLog;                    // Fehlersuche: was die Controller wirklich melden
    private AudioOut mAudio;                   // Ton: Fernseher, Kopfhoerer oder Lautsprecher
    private WifiManager.MulticastLock mMulticastLock;
    private WifiManager.WifiLock mWifiLock;          // haelt das WLAN wach, sonst kommen Pakete der Mitspieler schubweise
    private InputManager mInputMgr;
    private SensorManager mSensorMgr;
    private Sensor mGravitySensor;

    // Gamepad + Touch state (protected via mInLock)
    private final Object mInLock = new Object();
    private boolean mDpadL, mDpadR, mDpadU, mDpadD;
    private boolean mLatL, mLatR, mLatU, mLatD, mLatConfirm, mLatBack, mLatStart, mLatJump, mLatAction;
    private boolean mBtnJump, mBtnAction, mBtnDrift, mBtnBrake, mBtnItem;
    // Einzelne Controller-Tasten fuer input.pad() im Spiel. Gleiche Werte wie PadBit in LelaHostEngine.h.
    private static final int PAD_A = 1, PAD_B = 2, PAD_X = 4, PAD_Y = 8, PAD_L1 = 16, PAD_R1 = 32, PAD_L2 = 64, PAD_R2 = 128;
    private int mPadBits;  // gerade gehalten
    private int mPadLat;   // seit dem letzten Bild kurz angetippt (geht sonst bei schnellem Druck verloren)

    // Weitere Controller (input.pad2(n) im Spiel). Der zuerst benutzte steuert alles wie bisher, jeder andere wird ein
    // eigener Fahrer. Bits: 0-7 wie PAD_*, dann links/rechts/hoch/runter, Start, Select, angemeldet, Lenkachse (8 Bit)
    private static final int P2_L = 1 << 8, P2_R = 1 << 9, P2_U = 1 << 10, P2_D = 1 << 11;
    private static final int P2_START = 1 << 12, P2_BACK = 1 << 13, P2_PRESENT = 1 << 14, P2_AXIS_SHIFT = 15;
    private static final int MORE_PADS = 5;      // wie InputState::MORE_PADS

    private static final class ExtraPad {
        int id = -1, keys, lat, stick;
        float x;

        void clear() { id = -1; keys = lat = stick = 0; x = 0.0f; }

        /** Zustand als Bits; kurz angetippte Tasten gehen dabei genau einmal mit. */
        int take() {
            if (id < 0) return 0;
            int axis = Math.round((Math.max(-1.0f, Math.min(1.0f, x)) + 1.0f) * 127.0f);
            int bits = keys | lat | stick | P2_PRESENT | (axis << P2_AXIS_SHIFT);
            lat = 0;
            return bits;
        }
    }

    private int mPad1Id = -1;
    private final ExtraPad[] mPads = new ExtraPad[MORE_PADS];
    private final int[] mPadStates = new int[MORE_PADS];
    { for (int i = 0; i < MORE_PADS; i++) mPads[i] = new ExtraPad(); }

    // Jeder Controller noch einmal einzeln und ohne Fahrer (input.pad_raw(n) im Spiel). Wem er gehoert und was seine
    // Tasten tun, entscheidet dort core/pads.lua. Ein Controller behaelt seinen Platz, auch wenn er zwischendurch weg ist.
    private static final int RAW_PADS = 6;       // wie InputState::RAW_PADS
    private static final String BUILT_IN = "eingebaut";
    private final ExtraPad[] mRaw = new ExtraPad[RAW_PADS];
    private final String[] mRawKey = new String[RAW_PADS];
    private final int[] mRawStates = new int[RAW_PADS];
    { for (int i = 0; i < RAW_PADS; i++) mRaw[i] = new ExtraPad(); }

    /** Platz des Controllers, bei neuen der erste freie. null = kein Controller oder alles belegt. */
    private ExtraPad rawPad(InputDevice dev) {
        if (!isRealGamepad(dev)) return null;
        final boolean builtIn = isBuiltIn(dev);
        // Eingebaute Tasten teilen sich einen Platz, siehe extraPad()
        final String key = builtIn || dev.getDescriptor() == null ? BUILT_IN : dev.getDescriptor();
        int free = -1;
        for (int i = 0; i < RAW_PADS; i++) {
            if (key.equals(mRawKey[i])) { mRaw[i].id = dev.getId(); return mRaw[i]; }
            if (free < 0 && mRawKey[i] == null) free = i;
        }
        for (int i = 0; i < RAW_PADS && free < 0; i++) if (mRaw[i].id < 0) free = i;   // einer, der nicht mehr da ist
        if (free < 0) return null;
        mRaw[free].clear();
        mRaw[free].id = dev.getId();
        mRawKey[free] = key;
        // Hersteller voran: Daran erkennt das Spiel Nintendo, dort sitzen A und B andersherum
        String id = builtIn ? key : String.format("%04x-%s", dev.getVendorId(), key.substring(0, Math.min(12, key.length())));
        nativeSetPadInfo(free, id, builtIn ? "Eingebaute Tasten" : dev.getName().replaceAll("[^\\x20-\\x7e]", ""));
        return mRaw[free];
    }

    private static void readSticks(ExtraPad pad, MotionEvent ev, float menuY) {
        pad.x = ev.getAxisValue(MotionEvent.AXIS_X);
        float y = ev.getAxisValue(MotionEvent.AXIS_Y);
        float hx = ev.getAxisValue(MotionEvent.AXIS_HAT_X), hy = ev.getAxisValue(MotionEvent.AXIS_HAT_Y);
        boolean r2 = Math.max(ev.getAxisValue(MotionEvent.AXIS_RTRIGGER), ev.getAxisValue(MotionEvent.AXIS_GAS)) > 0.35f;
        boolean l2 = Math.max(ev.getAxisValue(MotionEvent.AXIS_LTRIGGER), ev.getAxisValue(MotionEvent.AXIS_BRAKE)) > 0.35f;
        pad.stick = (hx < -0.5f ? P2_L : 0) | (hx > 0.5f ? P2_R : 0)
                | (hy < -0.5f || y < -menuY ? P2_U : 0) | (hy > 0.5f || y > menuY ? P2_D : 0)
                | (r2 ? PAD_R2 : 0) | (l2 ? PAD_L2 : 0);
    }

    private static void readKey(ExtraPad pad, int bit, KeyEvent ev) {
        boolean down = ev.getAction() == KeyEvent.ACTION_DOWN;
        if (down) pad.keys |= bit; else pad.keys &= ~bit;
        if (down && ev.getRepeatCount() == 0) pad.lat |= bit;
    }

    private void logKey(ExtraPad pad, int code, boolean down) {
        int no = 0;
        while (no < RAW_PADS && mRaw[no] != pad) no++;
        mKeyLog.key(no + 1, KeyEvent.keyCodeToString(code).replace("KEYCODE_", ""), down, pad.keys);
    }

    /** Welcher weitere Controller schickt das Ereignis? null = Fahrer 1. Neue bekommen den naechsten freien Platz. */
    private ExtraPad extraPad(InputDevice dev) {
        if (!isRealGamepad(dev)) return null;
        int id = dev.getId();
        if (id == mPad1Id) return null;
        for (ExtraPad p : mPads) if (p.id == id) return p;
        // Eingebaute Tasten sind immer Fahrer 1. Ein Handheld wie der RG meldet sie als zwei Geraete.
        if (isBuiltIn(dev)) {
            if (mPad1Id < 0) { mPad1Id = id; logPad(dev, 1); }
            return null;
        }
        if (mPad1Id < 0) { mPad1Id = id; logPad(dev, 1); return null; }
        for (int i = 0; i < MORE_PADS; i++) {
            if (mPads[i].id < 0) { mPads[i].id = id; logPad(dev, i + 2); return mPads[i]; }
        }
        return null;
    }

    private static boolean isBuiltIn(InputDevice dev) { return Build.VERSION.SDK_INT >= 29 && !dev.isExternal(); }

    /** Ins Log (Marke LelaPad), wer welcher Fahrer wurde: hilft, wenn ein Controller nicht erkannt wird. */
    private static void logPad(InputDevice dev, int driver) {
        android.util.Log.i("LelaPad", String.format("Fahrer %d: %s, Kennung %04x:%04x, extern %b, Quellen %x", driver,
                dev.getName(), dev.getVendorId(), dev.getProductId(),
                Build.VERSION.SDK_INT < 29 || dev.isExternal(), dev.getSources()));
    }

    private static int extraBit(int keyCode) {
        switch (keyCode) {
            case KeyEvent.KEYCODE_DPAD_LEFT:     return P2_L;
            case KeyEvent.KEYCODE_DPAD_RIGHT:    return P2_R;
            case KeyEvent.KEYCODE_DPAD_UP:       return P2_U;
            case KeyEvent.KEYCODE_DPAD_DOWN:     return P2_D;
            case KeyEvent.KEYCODE_BUTTON_START:  return P2_START;
            case KeyEvent.KEYCODE_BUTTON_SELECT: return P2_BACK;
            default: return padBit(keyCode);
        }
    }

    private static int padBit(int keyCode) {
        switch (keyCode) {
            case KeyEvent.KEYCODE_BUTTON_A:  return PAD_A;
            case KeyEvent.KEYCODE_BUTTON_B:  return PAD_B;
            case KeyEvent.KEYCODE_BUTTON_X:  return PAD_X;
            case KeyEvent.KEYCODE_BUTTON_Y:  return PAD_Y;
            case KeyEvent.KEYCODE_BUTTON_L1: return PAD_L1;
            case KeyEvent.KEYCODE_BUTTON_R1: return PAD_R1;
            case KeyEvent.KEYCODE_BUTTON_L2: return PAD_L2;
            case KeyEvent.KEYCODE_BUTTON_R2: return PAD_R2;
            default: return 0;
        }
    }
    private boolean mBtnConfirm, mBtnBack, mBtnStart, mUiStartPulse, mTrigL2, mTrigR2;
    private float mAxisX = 0.0f;
    private float mAxisY = 0.0f;
    private float mHatX  = 0.0f;
    private float mHatY  = 0.0f;
    private boolean mHasGamepad = false;
    private int mInputSource = SRC_TOUCH;
    private final int[] mTouchXY = new int[8];
    private int mTouchCount = 0;
    private final RectF mDestRect = new RectF();

    // Mobile IMU smoothing & tap-to-item state
    private float mImuSteerLp = 0.0f;
    private float mImuPitchLp = 0.0f;
    private float mPrevGx = 0.0f, mPrevGy = 0.0f, mPrevGz = 0.0f;
    private boolean mHavePrevG = false;
    private long mLastTapMs = 0;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (Build.VERSION.SDK_INT >= 28) {
            WindowManager.LayoutParams lp = getWindow().getAttributes();
            lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
            getWindow().setAttributes(lp);
        }
        hideSystemUi();

        mSensorMgr = (SensorManager) getSystemService(Context.SENSOR_SERVICE);
        if (mSensorMgr != null) {
            mGravitySensor = mSensorMgr.getDefaultSensor(Sensor.TYPE_GRAVITY);
            if (mGravitySensor == null) mGravitySensor = mSensorMgr.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
        }

        // Das Spiel fuellt den ganzen Schirm; darueber liegt nur der kleine Menueknopf.
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        mSurface = new SurfaceView(this);
        mSurface.getHolder().addCallback(this);
        final Stage.Gpu gpu = new Stage.Gpu() {
            @Override public boolean take(int slot, Surface s) { return nativeSetSurface(slot, s); }
            @Override public boolean show(int slot, float l, float t, float r, float b, boolean smooth) { return nativeShow(slot, null, l, t, r, b, smooth); }
        };
        mStage = new Stage(this, mSurface, gpu, 0);
        mSurface.setFocusable(true);
        mSurface.setFocusableInTouchMode(true);
        mSurface.requestFocus();
        mSurface.setOnTouchListener((v, ev) -> handleSurfaceTouch(ev));
        root.addView(mSurface, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        addMenuButton(root);
        setContentView(root);

        mBitmap = Bitmap.createBitmap(MAX_BMP_W, MAX_BMP_H, Bitmap.Config.RGB_565);

        File baseExt = getExternalFilesDir(null);
        if (baseExt == null) baseExt = getFilesDir();
        File gamesRoot = new File(baseExt, "games");
        long pkgUpdateMs = 0;
        try {
            pkgUpdateMs = getPackageManager().getPackageInfo(getPackageName(), 0).lastUpdateTime;
        } catch (Exception ignored) {}
        copyAssetsIfNewer("games/_shared_sprites", new File(gamesRoot, "_shared_sprites"), pkgUpdateMs);
        copyAssetsIfNewer("games/lola_kart",        new File(gamesRoot, "lola_kart"),        pkgUpdateMs);
        copyAssetsIfNewer("games/flappy_lola",      new File(gamesRoot, "flappy_lola"),      pkgUpdateMs);
        copyAssetsIfNewer("games/lola_snack_catch", new File(gamesRoot, "lola_snack_catch"), pkgUpdateMs);

        String dev = (Build.MODEL != null && !Build.MODEL.isEmpty()) ? Build.MODEL : "Android";
        dev = dev.replaceAll("[^A-Za-z0-9_-]", "");
        if (dev.isEmpty()) dev = "RG353V";

        mInputMgr = (InputManager) getSystemService(Context.INPUT_SERVICE);

        detectGamepads();
        mTv = new TvScreen(this, this, gpu, this::nativeShow);
        mAudio = new AudioOut(this, this::nativeFillAudio);
        mKeyLog = new KeyLog(getExternalFilesDir(null));
        startLoops(gamesRoot.getAbsolutePath(), dev);
    }

    /** Tippen = Start-Taste (Pause, Optionen), lange druecken = App-Menue. */
    private void addMenuButton(FrameLayout root) {
        final float dp = getResources().getDisplayMetrics().density;
        final int size = Math.round(46f * dp);   // passt auf breiten Handys neben die Karte
        GradientDrawable shape = new GradientDrawable();
        shape.setCornerRadius(12f * dp);
        shape.setColor(Color.argb(215, 27, 31, 68));
        shape.setStroke(Math.round(1.5f * dp), Color.argb(230, 255, 255, 255));
        mMenuButton = new TextView(this);
        SpannableString label = new SpannableString("\u2261\nMenü");
        label.setSpan(new RelativeSizeSpan(2.0f), 0, 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        mMenuButton.setText(label);
        mMenuButton.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 11f);      // feste Groesse, sonst sprengt grosse Systemschrift den Knopf
        mMenuButton.setTypeface(Typeface.DEFAULT_BOLD);
        mMenuButton.setLineSpacing(0f, 0.8f);
        mMenuButton.setTextColor(Color.WHITE);
        mMenuButton.setGravity(Gravity.CENTER);
        mMenuButton.setIncludeFontPadding(false);
        mMenuButton.setBackground(shape);
        mMenuButton.setFocusable(false);
        mMenuButton.setContentDescription("Menü");
        mMenuButton.setOnClickListener(v -> { synchronized (mInLock) { mUiStartPulse = true; } });
        mMenuButton.setOnLongClickListener(v -> { showAppMenu(); return true; });
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(size, size, Gravity.TOP | Gravity.RIGHT);
        lp.topMargin = Math.round(30f * dp);     // unter der runden Bildschirmecke
        lp.rightMargin = Math.round(4f * dp);
        root.addView(mMenuButton, lp);
    }

    /** Wer mit Controller spielt, hat die Start-Taste; dann stoert der Knopf nur. */
    private void updateMenuButton() {
        boolean show = !mHasGamepad || System.currentTimeMillis() - mLastTouchMs < 6000;
        mMenuButton.setVisibility(show ? View.VISIBLE : View.GONE);
    }

    /** Spiel wechseln, neu laden, Neigung: auch mit Steuerkreuz und A bedienbar. */
    private void showAppMenu() {
        if (mAppMenu != null && mAppMenu.isShowing()) return;
        final boolean imu = mGravitySensor != null;
        final List<String> labels = new ArrayList<>();
        final List<Runnable> actions = new ArrayList<>();
        labels.add("Anderes Spiel");      actions.add(this::showGameSwitcherDialog);
        labels.add("Spiel neu laden");    actions.add(() -> new Thread(this::nativeReload).start());
        if (imu) { labels.add("Neigung zentrieren"); actions.add(this::nativeRecenterImu); }
        if (mTv.active()) { labels.add("Bild am Fernseher anpassen"); actions.add(this::showTvDialog); }
        String ip = nativeGetLocalIp();
        String info = ((ip != null && !ip.isEmpty()) ? "WLAN " + ip + ":" + WEB_PORT + " · " : "")
                + String.format("%.0f FPS", mFps);
        mAppMenu = new AlertDialog.Builder(this)
                .setTitle(info)
                .setItems(labels.toArray(new String[0]), (d, which) -> actions.get(which).run())
                .setNegativeButton("Zurück", null)
                .create();
        mAppMenu.setOnDismissListener(d -> hideSystemUi());
        showForPad(mAppMenu);
    }

    /** Rand am Fernseher einstellen: Eckmarken stehen auf dem Fernseher, Knoepfe auf dem Handy, Controller geht auch. */
    private void showTvDialog() {
        if (!mTv.active() || (mTvDialog != null && mTvDialog.isShowing())) return;
        final AlertDialog dlg = new AlertDialog.Builder(this)
                .setTitle("Bild am Fernseher")
                .setMessage("Siehst du am Fernseher alle vier gelben Ecken ganz? Sonst das Bild kleiner machen.")
                .setNegativeButton("Kleiner", null)
                .setNeutralButton("Größer", null)
                .setPositiveButton("Passt", null)
                .create();
        final boolean[] pressed = { false };  // eine schon vorher gehaltene Taste darf nicht bestaetigen
        dlg.setOnKeyListener((d, code, ev) -> {
            int step = code == KeyEvent.KEYCODE_DPAD_LEFT ? 1 : code == KeyEvent.KEYCODE_DPAD_RIGHT ? -1 : 0;
            boolean done = code == KeyEvent.KEYCODE_BUTTON_A || code == KeyEvent.KEYCODE_BUTTON_B
                    || code == KeyEvent.KEYCODE_BUTTON_START || code == KeyEvent.KEYCODE_DPAD_CENTER;
            if (step == 0 && !done) return false;
            if (step != 0 && ev.getAction() == KeyEvent.ACTION_DOWN) mTv.setMargin(mTv.margin() + step);
            // Erst beim Loslassen schliessen, sonst landet das Loslassen als Taste im Spiel.
            if (done && ev.getAction() == KeyEvent.ACTION_DOWN) pressed[0] = true;
            else if (done && pressed[0]) d.dismiss();
            return true;
        });
        dlg.setOnDismissListener(d -> {
            mTv.setMargin(mTv.margin());     // merkt sich auch "passt schon", dann wird nicht wieder gefragt
            mTv.setGuide(false);
            hideSystemUi();
        });
        mTvDialog = dlg;
        releaseAllKeys();
        mTv.setGuide(true);
        dlg.show();
        dlg.getButton(AlertDialog.BUTTON_NEGATIVE).setOnClickListener(v -> mTv.setMargin(mTv.margin() + 1));
        dlg.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener(v -> mTv.setMargin(mTv.margin() - 1));
    }

    /** Das Spiel rechnet sein Bild fuer den Fernseher, sobald einer da ist, sonst fuers Handy. */
    @Override public void onTvChanged() {
        float aspect = mTv.active() ? mTv.aspect() : mPhoneAspect;
        if (aspect > 0.0f) nativeSetScreenAspect(aspect);
        if (!mTv.active() && mTvDialog != null) mTvDialog.dismiss();
        else if (mTv.active() && mAskTv) { mAskTv = false; showTvDialog(); }
    }

    @Override public void onNewTv() { mAskTv = true; if (mTv.active()) onTvChanged(); }

    /** Zeigt eine Auswahlliste, in der sofort der erste Eintrag markiert ist (Controller). */
    private void showForPad(AlertDialog dlg) {
        releaseAllKeys();
        dlg.show();
        if (mHasGamepad && dlg.getListView() != null) {
            dlg.getListView().requestFocusFromTouch();
            dlg.getListView().setSelection(0);
        }
    }

    /** Der Dialog bekommt ab jetzt alle Tasten: im Spiel darf keine haengen bleiben. */
    private void releaseAllKeys() {
        synchronized (mInLock) {
            mDpadL = mDpadR = mDpadU = mDpadD = false;
            mBtnJump = mBtnAction = mBtnDrift = mBtnBrake = mBtnItem = mBtnConfirm = mBtnBack = mBtnStart = false;
            mTrigL2 = mTrigR2 = false;
            mAxisX = mAxisY = mHatX = mHatY = 0.0f;
            mPadBits = mPadLat = 0;
            for (ExtraPad p : mPads) { p.keys = p.lat = p.stick = 0; p.x = 0.0f; }
            for (ExtraPad p : mRaw) { p.keys = p.lat = p.stick = 0; p.x = 0.0f; }
            mTouchCount = 0;
        }
    }

    private void showGameSwitcherDialog() {
        final String[] raw = nativeListGames();
        if (raw == null || raw.length == 0) return;
        final String[] ids = new String[raw.length];
        final String[] labels = new String[raw.length];
        for (int i = 0; i < raw.length; i++) {
            int sep = raw[i].indexOf('|');
            if (sep > 0) {
                ids[i] = raw[i].substring(0, sep);
                labels[i] = raw[i].substring(sep + 1);
            } else {
                ids[i] = raw[i];
                labels[i] = raw[i];
            }
        }
        showForPad(new AlertDialog.Builder(this)
                .setTitle("Welches Spiel?")
                .setItems(labels, (d, which) -> new Thread(() -> nativeSwitchGame(ids[which])).start())
                .setNegativeButton("Zurück", null)
                .create());
    }

    private void hideSystemUi() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
    }

    private boolean isRealGamepad(InputDevice d) {
        if (d == null || d.isVirtual()) return false;
        int src = d.getSources();
        return (src & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD;
    }

    private void detectGamepads() {
        boolean found = false;
        int[] ids = InputDevice.getDeviceIds();
        for (int id : ids) {
            if (isRealGamepad(InputDevice.getDevice(id))) {
                found = true;
                break;
            }
        }
        synchronized (mInLock) {
            if (mPad1Id >= 0 && InputDevice.getDevice(mPad1Id) == null) mPad1Id = -1;
            for (ExtraPad p : mPads) if (p.id >= 0 && InputDevice.getDevice(p.id) == null) p.clear();
            for (ExtraPad p : mRaw) if (p.id >= 0 && InputDevice.getDevice(p.id) == null) p.clear();
            for (int id : ids) rawPad(InputDevice.getDevice(id));      // schon vor dem ersten Druck in der Liste
            mHasGamepad = found;
            if (!found) mPadBits = mPadLat = 0;   // abgezogen: keine Taste darf haengen bleiben
            if (found) mInputSource = SRC_GAMEPAD;
            else if (mInputSource == SRC_GAMEPAD) mInputSource = SRC_TOUCH;
        }
    }

    @Override public void onInputDeviceAdded(int deviceId) { detectGamepads(); }
    @Override public void onInputDeviceRemoved(int deviceId) { detectGamepads(); }
    @Override public void onInputDeviceChanged(int deviceId) { detectGamepads(); }

    @Override
    public void onSensorChanged(SensorEvent ev) {
        if (ev == null || ev.values == null || ev.values.length < 3) return;
        float gx = ev.values[0] / 9.81f;
        float gy = ev.values[1] / 9.81f;
        float gz = ev.values[2] / 9.81f;
        int rot = Surface.ROTATION_90;
        try {
            Display disp = getWindowManager().getDefaultDisplay();
            if (disp != null) rot = disp.getRotation();
        } catch (Exception ignored) {}
        float steerRaw = (rot == Surface.ROTATION_270) ? gy : -gy;
        float pitchRad = (float) Math.atan2((rot == Surface.ROTATION_270) ? -gx : gx, Math.max(0.15f, gz));
        // Nach vorne kippen (vom Nutzer weg) verkleinert gx -> pitchRad sinkt -> negatives pitchBack = DRIFT!
        // Nach hinten kippen (zum Nutzer hin) vergroessert gx -> positives pitchBack = BREMSE!
        float pitchRaw = pitchRad - 0.62f;
        mImuSteerLp += 0.28f * (steerRaw - mImuSteerLp);
        mImuPitchLp += 0.25f * (pitchRaw - mImuPitchLp);

        boolean tapEdge = false;
        if (mHavePrevG) {
            float dx = gx - mPrevGx, dy = gy - mPrevGy, dz = gz - mPrevGz;
            float jerk = (float) Math.sqrt(dx * dx + dy * dy + dz * dz);
            long nowMs = System.currentTimeMillis();
            if (jerk > 1.05f && jerk < 3.0f && (nowMs - mLastTapMs) > 340L) {
                mLastTapMs = nowMs;
                tapEdge = true;
            }
        }
        mPrevGx = gx; mPrevGy = gy; mPrevGz = gz; mHavePrevG = true;
        nativeSetImu(true, mImuSteerLp, mImuPitchLp, tapEdge);
    }

    @Override public void onAccuracyChanged(Sensor sensor, int accuracy) {}

    private void copyAssetsIfNewer(String assetPath, File outDir, long pkgUpdateMs) {
        if (!outDir.exists() && !outDir.mkdirs()) return;
        AssetManager am = getAssets();
        try {
            String[] list = am.list(assetPath);
            if (list == null || list.length == 0) {
                if (!outDir.exists() || (pkgUpdateMs > 0 && outDir.lastModified() < pkgUpdateMs)) {
                    try (InputStream in = am.open(assetPath);
                         FileOutputStream out = new FileOutputStream(outDir)) {
                        byte[] buf = new byte[16384];
                        int n;
                        while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                    }
                }
                return;
            }
            for (String child : list) {
                String childAsset = assetPath + "/" + child;
                String[] sub = am.list(childAsset);
                if (sub != null && sub.length > 0) {
                    copyAssetsIfNewer(childAsset, new File(outDir, child), pkgUpdateMs);
                } else {
                    File dstFile = new File(outDir, child);
                    if (!dstFile.exists() || (pkgUpdateMs > 0 && dstFile.lastModified() < pkgUpdateMs)) {
                        try (InputStream in = am.open(childAsset);
                             FileOutputStream out = new FileOutputStream(dstFile)) {
                            byte[] buf = new byte[16384];
                            int n;
                            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                        }
                    }
                }
            }
        } catch (IOException ignored) {
        }
    }

    private void startLoops(final String gamesRoot, final String devName) {
        mRunning = true;
        mRenderThread = new Thread(() -> {
            nativeInit(gamesRoot, "lola_kart", devName, WEB_PORT);
            final Paint paint = new Paint();
            paint.setFilterBitmap(false);
            final Rect srcRect = new Rect(0, 0, CANVAS_W, CANVAS_H);
            long lastUiMs = 0;
            int frame = 0;
            final FramePacer pacer = new FramePacer(getExternalFilesDir(null), this::wifiBand);
            pacer.start();

            boolean onGpu = false;
            while (mRunning) {
                if (mAway && nativeMayRest()) {
                    pacer.pause();
                    if (!restWhileAway()) break;
                    pacer.resume();
                }
                final double step;
                try {
                    step = pacer.next();
                } catch (InterruptedException e) {
                    break;
                }
                long t0 = System.nanoTime();
                synchronized (mInLock) {
                    boolean effL = mDpadL || mLatL || mHatX < -0.5f;
                    boolean effR = mDpadR || mLatR || mHatX >  0.5f;
                    boolean effU = mDpadU || mLatU || mHatY < -0.5f || mAxisY < -0.5f;
                    boolean effD = mDpadD || mLatD || mHatY >  0.5f || mAxisY >  0.5f;
                    float steer = Math.abs(mAxisX) > 0.12f ? mAxisX : 0.0f;
                    boolean effStart = mBtnStart || mLatStart || mUiStartPulse;
                    boolean effJump  = mBtnJump || mLatJump || mBtnDrift || mTrigR2;
                    boolean effDrift = effJump;
                    boolean effItem  = mBtnItem  || mBtnAction || mLatAction || mTrigL2;
                    boolean effBrake = mBtnBrake || effD;
                    boolean effConf  = mBtnConfirm || mLatConfirm;
                    boolean effBack  = mBtnBack || mLatBack;
                    int padBits = mPadBits | mPadLat | (mTrigL2 ? PAD_L2 : 0) | (mTrigR2 ? PAD_R2 : 0);
                    for (int i = 0; i < MORE_PADS; i++) mPadStates[i] = mPads[i].take();
                    for (int i = 0; i < RAW_PADS; i++) mRawStates[i] = mRaw[i].take();
                    mPadLat = 0;
                    mUiStartPulse = false;
                    mLatL = mLatR = mLatU = mLatD = false;
                    mLatConfirm = mLatBack = mLatStart = mLatJump = mLatAction = false;
                    nativeSetInput(effL, effR, effU, effD,
                            effJump, effItem, effDrift, effBrake, effItem,
                            effConf, effBack, effStart, steer, mHasGamepad, padBits, mPadStates, mRawStates, mInputSource,
                            mTouchCount, mTouchXY);
                }

                int[] stats = nativeTickRender(onGpu ? null : mBitmap, step);
                long t1 = System.nanoTime();
                mAudio.choose(nativeSyncAudioOut(mAudio.available(), mAudio.actual()));
                if (stats != null && stats.length >= 4 && stats[3] != 0) {
                    runOnUiThread(this::finish);
                    break;
                }

                if (stats != null && stats.length >= 6 && stats[5] != 0) runOnUiThread(this::showAppMenu);

                final int srcW = (stats != null && stats.length >= 2 && stats[0] > 0) ? stats[0] : CANVAS_W;
                final int srcH = (stats != null && stats.length >= 2 && stats[1] > 0) ? stats[1] : CANVAS_H;
                final boolean scaled = stats != null && stats.length >= 5 && stats[4] != 0;
                srcRect.set(0, 0, srcW, srcH);
                onGpu = stats != null && stats.length >= 9 && stats[8] != 0;      // das Bild dazu kommt ab der naechsten Runde
                if (mInFront) mTv.draw(mBitmap, srcRect, true, onGpu);

                // Am Fernseher schaut kaum jemand aufs Handy: Dort reicht jedes vierte Bild, ausser jemand tippt.
                boolean onPhone = !mTv.active() || System.currentTimeMillis() - mLastTouchMs < 5000 || frame++ % 4 == 0;
                if (onPhone && mInFront) {
                    if (onGpu) mStage.show(srcRect, 0, scaled, mDestRect);
                    else drawOnPhone(paint, srcRect, scaled);
                }

                long nowMs = System.currentTimeMillis();
                if (nowMs - lastUiMs > 350 && stats != null && stats.length >= 3) {
                    lastUiMs = nowMs;
                    mFps = stats[2] * 0.1f;
                    runOnUiThread(this::updateMenuButton);
                }

                if (stats != null && stats.length >= 7) pacer.received(stats[6]);
                pacer.cap(stats != null && stats.length >= 8 ? stats[7] : 0);
                pacer.measured(t1 - t0, System.nanoTime() - t1, srcW + "x" + srcH + (onGpu ? " GPU" : "") + (mTv.active() ? " Fernseher" : ""));
            }
            pacer.stop();
        }, "LelaRender");
        mRenderThread.start();

        mAudio.start();
    }

    /** Vom Zeichenthread: Spiel und Ton stehen still, bis die App wieder zu sehen ist. false = die App wird beendet. */
    private boolean restWhileAway() {
        synchronized (mAwayLock) {
            if (mAway) mAudio.setMode(AudioOut.Mode.HALT);
            try {
                while (mAway && mRunning) mAwayLock.wait();
            } catch (InterruptedException e) {
                return false;
            }
        }
        return mRunning;
    }

    /** Im Hintergrund ist das Spiel stumm, auch wenn es wegen der Mitspieler weiterlaeuft. */
    private void setAway(boolean away) {
        synchronized (mAwayLock) {
            mAway = away;
            mAudio.setMode(away ? AudioOut.Mode.SILENT : AudioOut.Mode.PLAY);
            mAwayLock.notifyAll();
        }
    }

    /** Vom Zeichenthread: das fertige Spielbild auf den Bildschirm des Geraets bringen. */
    /** Funkkanal in MHz, 0 = kein WLAN. Unter 3000 teilt sich das WLAN das Band mit Bluetooth-Controllern. */
    @SuppressWarnings("deprecation")
    private int wifiBand() {
        WifiManager wm = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        android.net.wifi.WifiInfo info = wm != null ? wm.getConnectionInfo() : null;
        return info != null ? Math.max(0, info.getFrequency()) : 0;
    }

    private void drawOnPhone(Paint paint, Rect src, boolean scaled) {
        mStage.draw(c -> {
            int vw = c.getWidth();
            TvScreen.fit(src, vw, c.getHeight(), 0, mDestRect);
            paint.setFilterBitmap(scaled || src.width() > vw);
            c.drawColor(Color.BLACK);
            c.drawBitmap(mBitmap, src, mDestRect, paint);
        });
    }

    private boolean handleSurfaceTouch(MotionEvent ev) {
        int action = ev.getActionMasked();
        int skipIdx = (action == MotionEvent.ACTION_POINTER_UP || action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL)
                ? ev.getActionIndex() : -1;
        int cnt = 0;
        int[] tmp = new int[8];
        // Gezeichnet wird auf 640 x 332 Punkten, die immer mittig liegen und so hoch sind wie das Bild. Wer auf den
        // Rand daneben tippt, trifft das Naechstliegende.
        float unit = (mDestRect.height() > 1 ? mDestRect.height() : mSurface.getHeight()) / CANVAS_H;
        float midX = mSurface.getWidth() * 0.5f, midY = mSurface.getHeight() * 0.5f;

        for (int i = 0; i < ev.getPointerCount() && cnt < 4; i++) {
            if (i == skipIdx) continue;
            int lx = Math.round((ev.getX(i) - midX) / Math.max(0.01f, unit) + CANVAS_W * 0.5f);
            int ly = Math.round((ev.getY(i) - midY) / Math.max(0.01f, unit) + CANVAS_H * 0.5f);
            tmp[cnt * 2] = Math.max(0, Math.min(CANVAS_W - 1, lx));
            tmp[cnt * 2 + 1] = Math.max(0, Math.min(CANVAS_H - 1, ly));
            cnt++;
        }
        mLastTouchMs = System.currentTimeMillis();
        synchronized (mInLock) {
            mTouchCount = cnt;
            System.arraycopy(tmp, 0, mTouchXY, 0, 8);
            if (cnt > 0) mInputSource = SRC_TOUCH;
        }
        return true;
    }

    @Override
    public boolean dispatchGenericMotionEvent(MotionEvent ev) {
        if ((ev.getSource() & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
                && ev.getAction() == MotionEvent.ACTION_MOVE) {
            synchronized (mInLock) {
                ExtraPad raw = rawPad(ev.getDevice());
                if (raw != null) readSticks(raw, ev, 0.5f);
                ExtraPad pad = extraPad(ev.getDevice());
                if (pad != null) {
                    readSticks(pad, ev, 0.6f);
                    return true;
                }
                mHasGamepad = true;
                mInputSource = SRC_GAMEPAD;
                mAxisX = ev.getAxisValue(MotionEvent.AXIS_X);
                mAxisY = ev.getAxisValue(MotionEvent.AXIS_Y);
                mHatX  = ev.getAxisValue(MotionEvent.AXIS_HAT_X);
                mHatY  = ev.getAxisValue(MotionEvent.AXIS_HAT_Y);
                mTrigR2 = ev.getAxisValue(MotionEvent.AXIS_RTRIGGER) > 0.35f;
                mTrigL2 = ev.getAxisValue(MotionEvent.AXIS_LTRIGGER) > 0.35f;
            }
            return true;
        }
        return super.dispatchGenericMotionEvent(ev);
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent ev) {
        int code = ev.getKeyCode();
        boolean down = (ev.getAction() == KeyEvent.ACTION_DOWN);
        boolean isPad = (ev.getSource() & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
                || (ev.getSource() & InputDevice.SOURCE_DPAD) == InputDevice.SOURCE_DPAD
                || (ev.getSource() & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK;
        boolean handled = true;
        synchronized (mInLock) {
            ExtraPad raw = isPad ? rawPad(ev.getDevice()) : null;
            if (raw != null) {
                readKey(raw, extraBit(code), ev);
                if (ev.getRepeatCount() == 0) logKey(raw, code, down);
            }
            ExtraPad pad = isPad ? extraPad(ev.getDevice()) : null;
            if (pad != null) {
                int bit2 = extraBit(code);
                if (bit2 == 0) return super.dispatchKeyEvent(ev);
                readKey(pad, bit2, ev);
                return true;
            }
            if (isPad) {
                mHasGamepad = true;
                mInputSource = SRC_GAMEPAD;
            } else {
                mInputSource = SRC_KEYBOARD;
            }
            boolean edgeDown = down && (ev.getRepeatCount() == 0);
            int bit = padBit(code);
            if (down) mPadBits |= bit; else mPadBits &= ~bit;
            if (edgeDown) mPadLat |= bit;
            switch (code) {
                case KeyEvent.KEYCODE_DPAD_LEFT:  mDpadL = down; if (edgeDown) mLatL = true; break;
                case KeyEvent.KEYCODE_DPAD_RIGHT: mDpadR = down; if (edgeDown) mLatR = true; break;
                case KeyEvent.KEYCODE_DPAD_UP:    mDpadU = down; if (edgeDown) mLatU = true; break;
                case KeyEvent.KEYCODE_DPAD_DOWN:  mDpadD = down; if (edgeDown) mLatD = true; break;
                case KeyEvent.KEYCODE_BUTTON_R1:
                case KeyEvent.KEYCODE_BUTTON_R2:
                    mBtnDrift = down;
                    if (edgeDown) mLatJump = true;
                    break;
                case KeyEvent.KEYCODE_BUTTON_A:
                case KeyEvent.KEYCODE_DPAD_CENTER:
                case KeyEvent.KEYCODE_SPACE:
                    mBtnJump  = down;
                    mBtnDrift = down;
                    if (edgeDown) mLatJump = true;
                    if (code == KeyEvent.KEYCODE_BUTTON_A || code == KeyEvent.KEYCODE_DPAD_CENTER) {
                        mBtnConfirm = down;
                        if (edgeDown) mLatConfirm = true;
                    }
                    break;
                case KeyEvent.KEYCODE_BUTTON_L1:
                case KeyEvent.KEYCODE_BUTTON_L2:
                case KeyEvent.KEYCODE_BUTTON_X:
                case KeyEvent.KEYCODE_BUTTON_Y:
                    mBtnAction = down;
                    mBtnItem   = down;
                    if (edgeDown) mLatAction = true;
                    break;
                case KeyEvent.KEYCODE_BUTTON_B:
                    mBtnBrake = down;
                    mBtnBack  = down;
                    if (edgeDown) mLatBack = true;
                    break;
                case KeyEvent.KEYCODE_ENTER:
                    mBtnConfirm = down;
                    if (edgeDown) mLatConfirm = true;
                    break;
                case KeyEvent.KEYCODE_BUTTON_START:
                case KeyEvent.KEYCODE_ESCAPE:
                case KeyEvent.KEYCODE_MENU:
                    mBtnStart = down;
                    if (edgeDown) mLatStart = true;
                    break;
                case KeyEvent.KEYCODE_BUTTON_SELECT:
                case KeyEvent.KEYCODE_BACK:              // auch die Zurueck-Geste: im Spiel einen Schritt zurueck
                    mBtnBack = down;
                    if (edgeDown) mLatBack = true;
                    break;
                default:
                    handled = false;
                    break;
            }
        }
        return handled || super.dispatchKeyEvent(ev);
    }

    @Override
    protected void onResume() {
        super.onResume();
        mInFront = true;
        hideSystemUi();
        if (mInputMgr != null) mInputMgr.registerInputDeviceListener(this, null);
        if (mSensorMgr != null && mGravitySensor != null) {
            mSensorMgr.registerListener(this, mGravitySensor, SensorManager.SENSOR_DELAY_GAME);
        }
        detectGamepads();
        WifiManager wm = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        if (wm != null && mMulticastLock == null) {
            mMulticastLock = wm.createMulticastLock("LelaKart");
            mMulticastLock.setReferenceCounted(false);
            mMulticastLock.acquire();
        }
        if (wm != null && mWifiLock == null) {
            mWifiLock = wm.createWifiLock(Build.VERSION.SDK_INT >= 29
                    ? WifiManager.WIFI_MODE_FULL_LOW_LATENCY : WifiManager.WIFI_MODE_FULL_HIGH_PERF, "LelaKart");
            mWifiLock.setReferenceCounted(false);
            mWifiLock.acquire();
        }
    }

    @Override
    protected void onPause() {
        mInFront = false;
        if (mInputMgr != null) mInputMgr.unregisterInputDeviceListener(this);
        if (mSensorMgr != null) mSensorMgr.unregisterListener(this);
        if (mMulticastLock != null && mMulticastLock.isHeld()) {
            mMulticastLock.release();
            mMulticastLock = null;
        }
        if (mWifiLock != null && mWifiLock.isHeld()) {
            mWifiLock.release();
            mWifiLock = null;
        }
        super.onPause();
    }

    @Override
    protected void onStart() {
        super.onStart();
        setAway(false);
        mTv.start();
    }

    @Override
    protected void onStop() {
        mTv.stop();
        setAway(true);
        super.onStop();
    }

    @Override
    protected void onDestroy() {
        mRunning = false;
        synchronized (mAwayLock) { mAwayLock.notifyAll(); }
        try { if (mRenderThread != null) mRenderThread.join(1000); } catch (InterruptedException ignored) {}
        mAudio.stop();
        mKeyLog.stop();
        nativeShutdown();
        super.onDestroy();
    }

    @Override public void surfaceCreated(SurfaceHolder holder) { mStage.created(); }
    @Override public void surfaceChanged(SurfaceHolder holder, int f, int w, int h) {
        mStage.changed(holder, w, h);
        FramePacer.ask60(holder.getSurface());
        if (h > 0) mPhoneAspect = (float) w / h;
        onTvChanged();
    }
    @Override public void surfaceDestroyed(SurfaceHolder holder) {
        mStage.gone();
    }
}
