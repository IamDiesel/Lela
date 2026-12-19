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
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.input.InputManager;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.Bundle;
import android.text.TextUtils;
import android.util.DisplayMetrics;
import android.view.Display;
import android.view.DisplayCutout;
import android.view.Gravity;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.RoundedCorner;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;

public class MainActivity extends Activity implements SurfaceHolder.Callback,
        InputManager.InputDeviceListener, SensorEventListener {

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
                                       float steerAxis, boolean hasGamepad, int source,
                                       int touchCount, int[] touchesXY);
    private native int[] nativeTickRender(Bitmap bmp);
    private native String nativeGetHud();
    private native String nativeGetLocalIp();
    private native void nativeFillAudio(short[] pcmBuf, int numSamples);

    private static final int CANVAS_W = 640;
    private static final int CANVAS_H = 332;
    private static final int MAX_BMP_W = 1920;
    private static final int MAX_BMP_H = 996;
    private static final int WEB_PORT = 8080;

    private static final int SRC_TOUCH    = 0;
    private static final int SRC_IMU      = 1;
    private static final int SRC_GAMEPAD  = 2;
    private static final int SRC_KEYBOARD = 3;

    private SurfaceView mSurface;
    private SurfaceHolder mHolder;
    private TextView mTvHud;
    private TextView mTvNet;
    private Bitmap mBitmap;
    private volatile boolean mRunning = false;
    private volatile boolean mSurfaceReady = false;
    private Thread mRenderThread;
    private Thread mAudioThread;
    private WifiManager.MulticastLock mMulticastLock;
    private InputManager mInputMgr;
    private SensorManager mSensorMgr;
    private Sensor mGravitySensor;

    // Gamepad + Touch state (protected via mInLock)
    private final Object mInLock = new Object();
    private boolean mDpadL, mDpadR, mDpadU, mDpadD;
    private boolean mLatL, mLatR, mLatU, mLatD, mLatConfirm, mLatBack, mLatStart, mLatJump, mLatAction;
    private boolean mBtnJump, mBtnAction, mBtnDrift, mBtnBrake, mBtnItem;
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

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.parseColor("#0F172A"));

        LinearLayout topBar = new LinearLayout(this);
        topBar.setOrientation(LinearLayout.HORIZONTAL);
        topBar.setGravity(Gravity.CENTER_VERTICAL);
        topBar.setBackgroundColor(Color.parseColor("#0F172A"));
        topBar.setPadding(12, 2, 12, 2);

        final DisplayMetrics dm = getResources().getDisplayMetrics();
        final float aspect = (float) Math.max(dm.widthPixels, dm.heightPixels) / Math.max(1f, Math.min(dm.widthPixels, dm.heightPixels));
        final boolean isWidePhone = (aspect > 1.75f);
        final int btnPadV   = isWidePhone ? Math.round(8f * dm.density) : 4;
        final int btnPadH   = isWidePhone ? Math.round(11f * dm.density) : 10;
        final int btnMinH   = isWidePhone ? Math.round(34f * dm.density) : 0;
        final int btnMargin = isWidePhone ? Math.round(6f * dm.density) : 4;
        final float btnTxt  = isWidePhone ? 12f : 10f;
        final int barPadV   = isWidePhone ? Math.round(4f * dm.density) : 2;
        final int minEdgePad = isWidePhone ? Math.round(30f * dm.density) : 12;

        mTvHud = new TextView(this);
        mTvHud.setTextColor(Color.parseColor("#FACC15"));
        mTvHud.setTextSize(isWidePhone ? 13f : 12f);
        mTvHud.setSingleLine(true);
        mTvHud.setEllipsize(TextUtils.TruncateAt.END);
        mTvHud.setText("Lola-Kart 3D wird geladen...");
        LinearLayout.LayoutParams lpHud = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.0f);
        topBar.addView(mTvHud, lpHud);

        mTvNet = new TextView(this);
        mTvNet.setTextColor(Color.parseColor("#38BDF8"));
        mTvNet.setTextSize(isWidePhone ? 11.5f : 11f);
        mTvNet.setPadding(6, 0, isWidePhone ? 8 : 6, 0);
        mTvNet.setSingleLine(true);
        topBar.addView(mTvNet);

        mSensorMgr = (SensorManager) getSystemService(Context.SENSOR_SERVICE);
        if (mSensorMgr != null) {
            mGravitySensor = mSensorMgr.getDefaultSensor(Sensor.TYPE_GRAVITY);
            if (mGravitySensor == null) {
                mGravitySensor = mSensorMgr.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
            }
        }

        if (mGravitySensor != null) {
            Button btnImu0 = new Button(this);
            btnImu0.setText("IMU 0");
            btnImu0.setTextSize(btnTxt);
            btnImu0.setMinimumHeight(btnMinH);
            btnImu0.setMinHeight(btnMinH);
            btnImu0.setMinimumWidth(0);
            btnImu0.setMinWidth(0);
            btnImu0.setTextColor(Color.parseColor("#38BDF8"));
            btnImu0.setBackgroundColor(Color.parseColor("#1E293B"));
            btnImu0.setPadding(btnPadH, btnPadV, btnPadH, btnPadV);
            btnImu0.setFocusable(false);
            btnImu0.setOnClickListener(v -> {
                nativeRecenterImu();
                mTvHud.setText("IMU zentriert!");
            });
            LinearLayout.LayoutParams lpImu = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lpImu.rightMargin = btnMargin;
            topBar.addView(btnImu0, lpImu);
        }

        Button btnGames = new Button(this);
        btnGames.setText("Spiele");
        btnGames.setTextSize(btnTxt);
        btnGames.setMinimumHeight(btnMinH);
        btnGames.setMinHeight(btnMinH);
        btnGames.setMinimumWidth(0);
        btnGames.setMinWidth(0);
        btnGames.setTextColor(Color.parseColor("#4ADE80"));
        btnGames.setBackgroundColor(Color.parseColor("#1E293B"));
        btnGames.setPadding(btnPadH, btnPadV, btnPadH, btnPadV);
        btnGames.setFocusable(false);
        btnGames.setOnClickListener(v -> showGameSwitcherDialog());
        LinearLayout.LayoutParams lpGames = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpGames.rightMargin = btnMargin;
        topBar.addView(btnGames, lpGames);

        Button btnMenu = new Button(this);
        btnMenu.setText("Menue");
        btnMenu.setTextSize(btnTxt);
        btnMenu.setMinimumHeight(btnMinH);
        btnMenu.setMinHeight(btnMinH);
        btnMenu.setMinimumWidth(0);
        btnMenu.setMinWidth(0);
        btnMenu.setTextColor(Color.parseColor("#FACC15"));
        btnMenu.setBackgroundColor(Color.parseColor("#1E293B"));
        btnMenu.setPadding(btnPadH, btnPadV, btnPadH, btnPadV);
        btnMenu.setFocusable(false);
        btnMenu.setOnClickListener(v -> {
            synchronized (mInLock) {
                mUiStartPulse = true;
            }
        });
        LinearLayout.LayoutParams lpMenu = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpMenu.rightMargin = btnMargin;
        topBar.addView(btnMenu, lpMenu);

        Button btnReload = new Button(this);
        btnReload.setText("Reload");
        btnReload.setTextSize(btnTxt);
        btnReload.setMinimumHeight(btnMinH);
        btnReload.setMinHeight(btnMinH);
        btnReload.setMinimumWidth(0);
        btnReload.setMinWidth(0);
        btnReload.setTextColor(Color.WHITE);
        btnReload.setBackgroundColor(Color.parseColor("#1E293B"));
        btnReload.setPadding(btnPadH, btnPadV, btnPadH, btnPadV);
        btnReload.setFocusable(false);
        btnReload.setOnClickListener(v -> new Thread(this::nativeReload).start());
        topBar.addView(btnReload);

        topBar.setPadding(minEdgePad, barPadV, minEdgePad, barPadV);
        if (Build.VERSION.SDK_INT >= 28) {
            root.setOnApplyWindowInsetsListener((v, insets) -> {
                int cutMax = 0;
                int padT = barPadV;
                DisplayCutout dc = insets.getDisplayCutout();
                if (dc != null) {
                    cutMax = Math.max(dc.getSafeInsetLeft(), dc.getSafeInsetRight());
                    padT = Math.max(padT, dc.getSafeInsetTop());
                }
                int rcPad = 0;
                if (Build.VERSION.SDK_INT >= 31) {
                    RoundedCorner rcTL = insets.getRoundedCorner(RoundedCorner.POSITION_TOP_LEFT);
                    RoundedCorner rcTR = insets.getRoundedCorner(RoundedCorner.POSITION_TOP_RIGHT);
                    int rL = (rcTL != null) ? rcTL.getRadius() : 0;
                    int rR = (rcTR != null) ? rcTR.getRadius() : 0;
                    rcPad = Math.max(rL, rR);
                }
                // Symmetrisches Padding verhindert Abschneiden an runden Pixel-Ecken rechts!
                int padH = Math.max(minEdgePad, Math.max(cutMax + 8, rcPad));
                topBar.setPadding(padH, padT, padH, barPadV);
                return insets;
            });
        }

        root.addView(topBar, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        mSurface = new SurfaceView(this);
        mSurface.getHolder().addCallback(this);
        mSurface.setFocusable(true);
        mSurface.setFocusableInTouchMode(true);
        mSurface.requestFocus();
        mSurface.setOnTouchListener((v, ev) -> handleSurfaceTouch(ev));
        root.addView(mSurface, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1.0f));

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
        startLoops(gamesRoot.getAbsolutePath(), dev);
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
        new AlertDialog.Builder(this)
                .setTitle("Lela Spiele waehlen")
                .setItems(labels, (d, which) -> new Thread(() -> nativeSwitchGame(ids[which])).start())
                .setNegativeButton("Zurueck", null)
                .show();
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
            mHasGamepad = found;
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

            while (mRunning) {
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
                    mUiStartPulse = false;
                    mLatL = mLatR = mLatU = mLatD = false;
                    mLatConfirm = mLatBack = mLatStart = mLatJump = mLatAction = false;
                    nativeSetInput(effL, effR, effU, effD,
                            effJump, effItem, effDrift, effBrake, effItem,
                            effConf, effBack, effStart, steer, mHasGamepad, mInputSource,
                            mTouchCount, mTouchXY);
                }

                int[] stats = nativeTickRender(mBitmap);
                if (stats != null && stats.length >= 4 && stats[3] != 0) {
                    runOnUiThread(this::finish);
                    break;
                }

                if (mSurfaceReady && mHolder != null) {
                    Canvas c = null;
                    try {
                        c = (Build.VERSION.SDK_INT >= 26) ? mHolder.lockHardwareCanvas() : mHolder.lockCanvas();
                        if (c != null) {
                            int srcW = (stats != null && stats.length >= 2 && stats[0] > 0) ? stats[0] : CANVAS_W;
                            int srcH = (stats != null && stats.length >= 2 && stats[1] > 0) ? stats[1] : CANVAS_H;
                            srcRect.set(0, 0, srcW, srcH);
                            int vw = c.getWidth();
                            int vh = c.getHeight();
                            float sx = (float) vw / (float) CANVAS_W;
                            float sy = (float) vh / (float) CANVAS_H;
                            float sc = Math.min(sx, sy);
                            float dw = CANVAS_W * sc;
                            float dh = CANVAS_H * sc;
                            float ox = (vw - dw) * 0.5f;
                            float oy = (vh - dh) * 0.5f;
                            mDestRect.set(ox, oy, ox + dw, oy + dh);
                            boolean smooth = (stats != null && stats.length >= 5 && stats[4] != 0)
                                    || (srcW > vw && (srcW % vw) != 0);
                            paint.setFilterBitmap(smooth);
                            c.drawColor(Color.BLACK);
                            c.drawBitmap(mBitmap, srcRect, mDestRect, paint);
                        }
                    } finally {
                        if (c != null) mHolder.unlockCanvasAndPost(c);
                    }
                }

                long nowMs = System.currentTimeMillis();
                if (nowMs - lastUiMs > 350 && stats != null && stats.length >= 3) {
                    lastUiMs = nowMs;
                    final String hud = nativeGetHud();
                    final String ip = nativeGetLocalIp();
                    final float fps = stats[2] * 0.1f;
                    runOnUiThread(() -> {
                        if (mTvHud != null && hud != null) mTvHud.setText(hud);
                        if (mTvNet != null) {
                            String netStr = (ip != null && !ip.isEmpty())
                                    ? String.format("WLAN %s:%d · %.0f FPS", ip, WEB_PORT, fps)
                                    : String.format("%.0f FPS", fps);
                            mTvNet.setText(netStr);
                        }
                    });
                }

                long elapsedNs = System.nanoTime() - t0;
                long targetNs = 16666667L; // 60 FPS cap
                if (elapsedNs < targetNs) {
                    try {
                        Thread.sleep((targetNs - elapsedNs) / 1000000L);
                    } catch (InterruptedException ignored) {
                        break;
                    }
                }
            }
        }, "LelaRender");
        mRenderThread.start();

        mAudioThread = new Thread(() -> {
            final int rate = 22050;
            final int chunk = 256;
            int minBuf = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT);
            int bufBytes = Math.max(minBuf, chunk * 4);
            AudioTrack track = new AudioTrack.Builder()
                    .setAudioAttributes(new AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_GAME)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build())
                    .setAudioFormat(new AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(rate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build())
                    .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .setBufferSizeInBytes(bufBytes)
                    .build();
            short[] pcm = new short[chunk];
            try {
                track.play();
                while (mRunning) {
                    nativeFillAudio(pcm, chunk);
                    track.write(pcm, 0, chunk);
                }
            } finally {
                track.stop();
                track.release();
            }
        }, "LelaAudio");
        mAudioThread.start();
    }

    private boolean handleSurfaceTouch(MotionEvent ev) {
        int action = ev.getActionMasked();
        int skipIdx = (action == MotionEvent.ACTION_POINTER_UP || action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL)
                ? ev.getActionIndex() : -1;
        int cnt = 0;
        int[] tmp = new int[8];
        float dw = mDestRect.width() > 1 ? mDestRect.width() : mSurface.getWidth();
        float dh = mDestRect.height() > 1 ? mDestRect.height() : mSurface.getHeight();
        float ox = mDestRect.left;
        float oy = mDestRect.top;

        for (int i = 0; i < ev.getPointerCount() && cnt < 4; i++) {
            if (i == skipIdx) continue;
            float sx = ev.getX(i);
            float sy = ev.getY(i);
            int lx = Math.round(((sx - ox) / Math.max(1f, dw)) * CANVAS_W);
            int ly = Math.round(((sy - oy) / Math.max(1f, dh)) * CANVAS_H);
            if (lx >= 0 && lx < CANVAS_W && ly >= 0 && ly < CANVAS_H) {
                tmp[cnt * 2] = lx;
                tmp[cnt * 2 + 1] = ly;
                cnt++;
            }
        }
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
            if (isPad) {
                mHasGamepad = true;
                mInputSource = SRC_GAMEPAD;
            } else {
                mInputSource = SRC_KEYBOARD;
            }
            boolean edgeDown = down && (ev.getRepeatCount() == 0);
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
    }

    @Override
    protected void onPause() {
        if (mInputMgr != null) mInputMgr.unregisterInputDeviceListener(this);
        if (mSensorMgr != null) mSensorMgr.unregisterListener(this);
        if (mMulticastLock != null && mMulticastLock.isHeld()) {
            mMulticastLock.release();
            mMulticastLock = null;
        }
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        mRunning = false;
        try { if (mRenderThread != null) mRenderThread.join(1000); } catch (InterruptedException ignored) {}
        try { if (mAudioThread != null)  mAudioThread.join(1000);  } catch (InterruptedException ignored) {}
        nativeShutdown();
        super.onDestroy();
    }

    @Override public void surfaceCreated(SurfaceHolder holder) { mHolder = holder; mSurfaceReady = true; }
    @Override public void surfaceChanged(SurfaceHolder holder, int f, int w, int h) { mHolder = holder; mSurfaceReady = true; }
    @Override public void surfaceDestroyed(SurfaceHolder holder) { mSurfaceReady = false; }
}
