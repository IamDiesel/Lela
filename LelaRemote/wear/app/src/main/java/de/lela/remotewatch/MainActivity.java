package de.lela.remotewatch;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;
import android.widget.Toast;
import java.io.BufferedWriter;
import java.io.File;
import java.io.FileWriter;
import java.util.Locale;
import org.json.JSONObject;

/**
 * Hauptoberflaeche fuer LelaRemote auf Pixel Watch / Wear OS.
 * Rundes UI mit Zielwahl, Live-Fadenkreuz, Pinch-Klick, Kronen-Scroll und Einstellungen.
 */
public final class MainActivity extends Activity implements SensorEventListener, WatchRemoteClient.Listener {
    private static final float RAD_TO_DEG = 57.2957795f;
    private static final float G_MPS2     = 9.80665f;

    private SensorManager sensorManager;
    private Sensor accelSensor;
    private Sensor gyroSensor;
    private Vibrator vibrator;

    private WatchAirMouseEngine engine;
    private WatchRemoteClient client;
    private final Handler uiHandler = new Handler(Looper.getMainLooper());

    private boolean userPaused = false;
    private boolean sensorsActive = false;
    private boolean hasAccel = false;
    private boolean hasGyro = false;
    private final float[] lastAcc = new float[3];
    private final float[] lastGyr = new float[3];

    private int accSendX = 0;
    private int accSendY = 0;
    private long lastSendMs = 0;
    private long lastUiDrawNs = 0;
    private int lastStatusMode = -1;
    private long lastDiagSeq = 0;
    private float rotaryAcc = 0f;
    private long lastActionUiMs = 0;
    private volatile long calModeUntilMs = 0;
    private long lastCalTelMs = 0;
    private long lastCfgPushMs = 0;

    // 5-Sekunden Raw-IMU Aufnahme fuer Offline-Analyse
    private boolean imuRecActive = false;
    private long imuRecStartNs = 0;
    private final StringBuilder imuRecBuf = new StringBuilder();

    // UI
    private FrameLayout root;
    private LinearLayout mainPane;
    private ScrollView settingsPane;
    private TextView targetPill;
    private CrosshairPad crosshairPad;
    private TextView statusLabel;
    private TextView diagLabel;
    private Button leftBtn;
    private Button rightBtn;
    private Button homeBtn;
    private Button optBtn;

    // Einstellungs-Seiten & Regler
    private static final int PAGE_MAIN        = 0;
    private static final int PAGE_OPT_HOME    = 1;
    private static final int PAGE_CAT_POINTER = 2;
    private static final int PAGE_CAT_CLUTCH  = 3;
    private static final int PAGE_CAT_PALM_UP = 4;
    private static final int PAGE_CAT_WATCH   = 5;
    private static final int PAGE_PICK_ACTION = 6;
    private static final int PAGE_PICK_CROWN  = 7;

    private LinearLayout settingsCol;
    private int currentPage = PAGE_MAIN;
    private int pickerSlot = 0;
    private int pickerReturnPage = PAGE_OPT_HOME;
    private TextView setSpeedLabel;
    private SeekBar setSpeedBar;

    private final Runnable discoverLoop = new Runnable() {
        @Override
        public void run() {
            if (!userPaused) {
                WatchRemoteClient.Peer p = client.getSelectedPeer();
                if (p == null) {
                    client.discover();
                } else {
                    client.ping();
                    if (!p.live) client.discover();
                }
            }
            uiHandler.postDelayed(this, 4000L);
        }
    };

    private static final class CrosshairPad extends View {
        private final Paint ringPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dotPaint  = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float nx = 0f;
        private float ny = 0f;
        private int ringColor = Color.parseColor("#16A34A");
        private int flashColor = 0;
        private long flashUntilMs = 0;

        CrosshairPad(Context ctx) {
            super(ctx);
            ringPaint.setStyle(Paint.Style.STROKE);
            ringPaint.setStrokeWidth(ctx.getResources().getDisplayMetrics().density * 3.5f);
            fillPaint.setStyle(Paint.Style.FILL);
            fillPaint.setColor(Color.parseColor("#1E293B"));
            dotPaint.setStyle(Paint.Style.FILL);
            dotPaint.setColor(Color.WHITE);
        }

        void setState(float nx, float ny, int color) {
            this.nx = nx;
            this.ny = ny;
            this.ringColor = color;
            invalidate();
        }

        void flash(int color, long ms) {
            this.flashColor = color;
            this.flashUntilMs = System.currentTimeMillis() + ms;
            invalidate();
        }

        @Override
        protected void onDraw(Canvas c) {
            float cx = getWidth() * 0.5f;
            float cy = getHeight() * 0.5f;
            float r = Math.min(cx, cy) - ringPaint.getStrokeWidth();
            c.drawCircle(cx, cy, r, fillPaint);

            boolean flashing = (System.currentTimeMillis() < flashUntilMs);
            ringPaint.setColor(flashing ? flashColor : ringColor);
            c.drawCircle(cx, cy, r, ringPaint);

            dotPaint.setColor(flashing ? flashColor : Color.parseColor("#38BDF8"));
            float dx = nx * (r * 0.55f);
            float dy = ny * (r * 0.55f);
            c.drawCircle(cx + dx, cy + dy, getResources().getDisplayMetrics().density * 5f, dotPaint);
        }
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        sensorManager = (SensorManager) getSystemService(Context.SENSOR_SERVICE);
        accelSensor = sensorManager != null ? sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) : null;
        gyroSensor = sensorManager != null ? sensorManager.getDefaultSensor(Sensor.TYPE_GYROSCOPE) : null;
        vibrator = (Vibrator) getSystemService(Context.VIBRATOR_SERVICE);

        engine = new WatchAirMouseEngine(this);
        client = new WatchRemoteClient(this, this);
        applyLaunchIntent(getIntent());

        buildUi();
        setContentView(root);
        refreshTargetPill();
        refreshStatusUi(false);
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        applyLaunchIntent(intent);
        refreshTargetPill();
        updateSensorSubscription();
        refreshStatusUi(false);
    }

    private void applyLaunchIntent(Intent intent) {
        if (intent == null) return;
        String prefOs = intent.getStringExtra(WatchRemoteClient.EXTRA_PREFER_OS);
        if (prefOs != null && !prefOs.isEmpty()) {
            userPaused = false;
            client.setPreferredOs(prefOs);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        client.start();
        updateSensorSubscription();
        uiHandler.postDelayed(discoverLoop, 1500L);
        root.requestFocus();
    }

    @Override
    protected void onPause() {
        uiHandler.removeCallbacks(discoverLoop);
        stopSensors();
        client.stop();
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        client.destroy();
        super.onDestroy();
    }

    @Override
    public boolean onKeyDown(int keyCode, KeyEvent event) {
        if (keyCode == KeyEvent.KEYCODE_BACK && currentPage != PAGE_MAIN) {
            navigateSettingsBack();
            return true;
        }
        if (keyCode == KeyEvent.KEYCODE_STEM_1 || keyCode == KeyEvent.KEYCODE_STEM_2) {
            togglePause();
            return true;
        }
        return super.onKeyDown(keyCode, event);
    }

    @Override
    public void onBackPressed() {
        if (currentPage != PAGE_MAIN) {
            navigateSettingsBack();
            return;
        }
        super.onBackPressed();
    }

    @Override
    public boolean dispatchGenericMotionEvent(MotionEvent ev) {
        if (ev.getAction() == MotionEvent.ACTION_SCROLL &&
            ev.isFromSource(InputDevice.SOURCE_ROTARY_ENCODER)) {
            if (settingsPane != null && settingsPane.getVisibility() == View.VISIBLE) {
                return super.dispatchGenericMotionEvent(ev);
            }
            float delta = -ev.getAxisValue(MotionEvent.AXIS_SCROLL)
                        * ViewConfiguration.get(this).getScaledVerticalScrollFactor();
            rotaryAcc += (delta / dp(14));
            int steps = (int) rotaryAcc;
            if (steps != 0) {
                rotaryAcc -= steps;
                int cm = engine.getCrownMode();
                if (cm == WatchAirMouseEngine.CROWN_OFF) return true;
                engine.freezeCursorMs(70);
                hapticTick(8, 80);
                lastActionUiMs = System.currentTimeMillis();
                String lbl = null;
                int rep = Math.min(Math.abs(steps), 3);
                switch (cm) {
                    case WatchAirMouseEngine.CROWN_VOLUME:
                        for (int i = 0; i < rep; i++) client.sendKey(steps < 0 ? "vol_up" : "vol_down");
                        lbl = steps < 0 ? "Lautstärke + (Krone)" : "Lautstärke − (Krone)";
                        break;
                    case WatchAirMouseEngine.CROWN_DPAD_V:
                        for (int i = 0; i < rep; i++) client.sendKey(steps < 0 ? "up" : "down");
                        lbl = steps < 0 ? "D-Pad ↑ (Krone)" : "D-Pad ↓ (Krone)";
                        break;
                    case WatchAirMouseEngine.CROWN_DPAD_H:
                        for (int i = 0; i < rep; i++) client.sendKey(steps < 0 ? "left" : "right");
                        lbl = steps < 0 ? "D-Pad ← (Krone)" : "D-Pad → (Krone)";
                        break;
                    case WatchAirMouseEngine.CROWN_SCROLL_H:
                        client.sendScroll(-steps, 0);
                        lbl = steps > 0 ? "Scroll → (Krone)" : "Scroll ← (Krone)";
                        break;
                    case WatchAirMouseEngine.CROWN_SPEED: {
                        int pct = engine.adjustSpeedPct(-steps * 5);
                        updateSpeedCardUi();
                        lbl = String.format(Locale.GERMAN, "Tempo: %d%% (Krone)", pct);
                        break;
                    }
                    default: // CROWN_SCROLL_V
                        client.sendScroll(0, -steps);
                        lbl = steps > 0 ? "Scroll ↓ (Krone)" : "Scroll ↑ (Krone)";
                        break;
                }
                diagLabel.setText(lbl);
                diagLabel.setTextColor(Color.parseColor("#38BDF8"));
                crosshairPad.flash(Color.parseColor("#38BDF8"), 150);
            }
            return true;
        }
        return super.dispatchGenericMotionEvent(ev);
    }

    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private GradientDrawable pillBg(int color, int radiusDp) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(color);
        d.setCornerRadius(dp(radiusDp));
        return d;
    }

    private Button makePillButton(String text, int bgColor, int fgColor, int textSp) {
        Button b = new Button(this);
        b.setText(text);
        b.setAllCaps(false);
        b.setTextColor(fgColor);
        b.setTextSize(textSp);
        b.setBackground(pillBg(bgColor, 20));
        b.setPadding(dp(8), dp(2), dp(8), dp(2));
        b.setMinHeight(0);
        b.setMinimumHeight(0);
        b.setMinWidth(0);
        b.setMinimumWidth(0);
        return b;
    }

    private void buildUi() {
        root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        root.setFocusable(true);
        root.setFocusableInTouchMode(true);

        // 1) Hauptansicht fuer runde Uhr
        mainPane = new LinearLayout(this);
        mainPane.setOrientation(LinearLayout.VERTICAL);
        mainPane.setGravity(Gravity.CENTER_HORIZONTAL);
        mainPane.setPadding(dp(20), dp(14), dp(20), dp(10));

        targetPill = new TextView(this);
        targetPill.setTextSize(12f);
        targetPill.setTextColor(Color.WHITE);
        targetPill.setGravity(Gravity.CENTER);
        targetPill.setSingleLine(true);
        targetPill.setBackground(pillBg(Color.parseColor("#1E293B"), 16));
        targetPill.setPadding(dp(12), dp(4), dp(12), dp(4));
        targetPill.setOnClickListener(v -> {
            hapticTick(12, 110);
            client.cyclePeer();
        });
        LinearLayout.LayoutParams lpTarget = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpTarget.bottomMargin = dp(4);
        mainPane.addView(targetPill, lpTarget);

        crosshairPad = new CrosshairPad(this);
        crosshairPad.setOnClickListener(v -> togglePause());
        LinearLayout.LayoutParams lpPad = new LinearLayout.LayoutParams(dp(64), dp(64));
        mainPane.addView(crosshairPad, lpPad);

        statusLabel = new TextView(this);
        statusLabel.setTextSize(13f);
        statusLabel.setTextColor(Color.parseColor("#4ADE80"));
        statusLabel.setGravity(Gravity.CENTER);
        mainPane.addView(statusLabel);

        diagLabel = new TextView(this);
        diagLabel.setTextSize(10f);
        diagLabel.setTextColor(Color.parseColor("#94A3B8"));
        diagLabel.setGravity(Gravity.CENTER);
        diagLabel.setSingleLine(true);
        LinearLayout.LayoutParams lpDiag = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpDiag.bottomMargin = dp(4);
        mainPane.addView(diagLabel, lpDiag);

        LinearLayout btnRow = new LinearLayout(this);
        btnRow.setOrientation(LinearLayout.HORIZONTAL);
        btnRow.setGravity(Gravity.CENTER);

        leftBtn = makePillButton("L-Klick", Color.parseColor("#0284C7"), Color.WHITE, 12);
        leftBtn.setOnClickListener(v -> {
            engine.freezeCursorMs(140);
            hapticTick(18, 180);
            client.sendClick(0, 0);
            crosshairPad.flash(Color.parseColor("#38BDF8"), 220);
        });
        LinearLayout.LayoutParams lpBtn = new LinearLayout.LayoutParams(0, dp(34), 1f);
        lpBtn.rightMargin = dp(4);
        btnRow.addView(leftBtn, lpBtn);

        rightBtn = makePillButton("R-Klick", Color.parseColor("#334155"), Color.WHITE, 12);
        rightBtn.setOnClickListener(v -> {
            engine.freezeCursorMs(140);
            hapticTick(18, 180);
            client.sendClick(1, 0);
            crosshairPad.flash(Color.parseColor("#A78BFA"), 220);
        });
        LinearLayout.LayoutParams lpBtnR = new LinearLayout.LayoutParams(0, dp(34), 1f);
        lpBtnR.leftMargin = dp(4);
        btnRow.addView(rightBtn, lpBtnR);

        LinearLayout.LayoutParams lpRow = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpRow.bottomMargin = dp(4);
        mainPane.addView(btnRow, lpRow);

        LinearLayout bottomRow = new LinearLayout(this);
        bottomRow.setOrientation(LinearLayout.HORIZONTAL);
        bottomRow.setGravity(Gravity.CENTER);

        homeBtn = makePillButton("Home", Color.parseColor("#0F766E"), Color.WHITE, 11);
        homeBtn.setOnClickListener(v -> {
            engine.freezeCursorMs(140);
            hapticTick(18, 180);
            client.sendKey("home");
            crosshairPad.flash(Color.parseColor("#22C55E"), 220);
        });
        LinearLayout.LayoutParams lpHome = new LinearLayout.LayoutParams(dp(64), dp(28));
        lpHome.rightMargin = dp(6);
        bottomRow.addView(homeBtn, lpHome);

        optBtn = makePillButton("Opt", Color.parseColor("#1E293B"), Color.parseColor("#CBD5E1"), 11);
        optBtn.setOnClickListener(v -> showSettings(true));
        LinearLayout.LayoutParams lpOpt = new LinearLayout.LayoutParams(dp(64), dp(28));
        bottomRow.addView(optBtn, lpOpt);

        mainPane.addView(bottomRow, new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        root.addView(mainPane, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        // 2) Kategorisiertes Einstellungsmenue (scrollbar fuer runde Uhr)
        settingsPane = new ScrollView(this);
        settingsPane.setVisibility(View.GONE);
        settingsCol = new LinearLayout(this);
        settingsCol.setOrientation(LinearLayout.VERTICAL);
        settingsCol.setGravity(Gravity.CENTER_HORIZONTAL);
        settingsCol.setPadding(dp(28), dp(32), dp(28), dp(48));

        settingsPane.addView(settingsCol, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT));
        root.addView(settingsPane, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
    }

    private void addSectionHeader(String title, int color) {
        TextView tv = new TextView(this);
        tv.setText(title);
        tv.setTextColor(color);
        tv.setTextSize(12.5f);
        tv.setTypeface(null, Typeface.BOLD);
        tv.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.bottomMargin = dp(6);
        settingsCol.addView(tv, lp);
    }

    private void addSetBtn(String text, int bgColor, int fgColor, float textSp, View.OnClickListener click) {
        Button b = makePillButton(text, bgColor, fgColor, Math.round(textSp));
        b.setSingleLine(true);
        b.setOnClickListener(click);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(36));
        lp.bottomMargin = dp(6);
        settingsCol.addView(b, lp);
    }

    private void addSpeedCard() {
        LinearLayout speedCard = new LinearLayout(this);
        speedCard.setOrientation(LinearLayout.VERTICAL);
        speedCard.setBackground(pillBg(Color.parseColor("#1E293B"), 14));
        speedCard.setPadding(dp(10), dp(6), dp(10), dp(6));

        LinearLayout speedTop = new LinearLayout(this);
        speedTop.setOrientation(LinearLayout.HORIZONTAL);
        speedTop.setGravity(Gravity.CENTER_VERTICAL);

        Button spdMinus = makePillButton("-", Color.parseColor("#334155"), Color.WHITE, 14);
        spdMinus.setOnClickListener(v -> {
            engine.adjustSpeedPct(-10);
            hapticTick(12, 110);
            updateSpeedCardUi();
        });
        speedTop.addView(spdMinus, new LinearLayout.LayoutParams(dp(34), dp(28)));

        setSpeedLabel = new TextView(this);
        setSpeedLabel.setTextColor(Color.parseColor("#38BDF8"));
        setSpeedLabel.setTextSize(12f);
        setSpeedLabel.setGravity(Gravity.CENTER);
        speedTop.addView(setSpeedLabel, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        Button spdPlus = makePillButton("+", Color.parseColor("#334155"), Color.WHITE, 14);
        spdPlus.setOnClickListener(v -> {
            engine.adjustSpeedPct(10);
            hapticTick(12, 110);
            updateSpeedCardUi();
        });
        speedTop.addView(spdPlus, new LinearLayout.LayoutParams(dp(34), dp(28)));
        speedCard.addView(speedTop, new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        setSpeedBar = new SeekBar(this);
        setSpeedBar.setMax(45);
        setSpeedBar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar sb, int progress, boolean fromUser) {
                if (!fromUser) return;
                int pct = 25 + progress * 5;
                engine.setSpeedPct(pct);
                if (setSpeedLabel != null) setSpeedLabel.setText("Tempo: " + pct + "%");
            }
            @Override public void onStartTrackingTouch(SeekBar sb) {}
            @Override public void onStopTrackingTouch(SeekBar sb) {
                pushConfigToPeer();
            }
        });
        LinearLayout.LayoutParams lpSb = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpSb.topMargin = dp(2);
        speedCard.addView(setSpeedBar, lpSb);

        LinearLayout.LayoutParams lpSpdCard = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpSpdCard.bottomMargin = dp(6);
        settingsCol.addView(speedCard, lpSpdCard);
        updateSpeedCardUi();
    }

    private void updateSpeedCardUi() {
        int pct = engine.getSpeedPct();
        if (setSpeedLabel != null) setSpeedLabel.setText("Tempo: " + pct + "%");
        if (setSpeedBar != null) setSpeedBar.setProgress((pct - 25) / 5);
    }

    private void openPage(int page) {
        currentPage = page;
        if (page == PAGE_MAIN) {
            settingsPane.setVisibility(View.GONE);
            mainPane.setVisibility(View.VISIBLE);
            root.requestFocus();
        } else {
            mainPane.setVisibility(View.GONE);
            settingsPane.setVisibility(View.VISIBLE);
            renderSettingsPage();
            settingsPane.post(() -> settingsPane.scrollTo(0, 0));
            settingsPane.requestFocus();
        }
        updateSensorSubscription();
    }

    private void openActionPicker(int slot, int returnPage) {
        pickerSlot = slot;
        pickerReturnPage = returnPage;
        openPage(PAGE_PICK_ACTION);
    }

    private void navigateSettingsBack() {
        if (currentPage == PAGE_PICK_ACTION) {
            openPage(pickerReturnPage);
        } else if (currentPage == PAGE_PICK_CROWN
                || currentPage == PAGE_CAT_POINTER
                || currentPage == PAGE_CAT_CLUTCH
                || currentPage == PAGE_CAT_PALM_UP
                || currentPage == PAGE_CAT_WATCH) {
            openPage(PAGE_OPT_HOME);
        } else {
            openPage(PAGE_MAIN);
        }
    }

    private void renderSettingsPage() {
        if (settingsCol == null) return;
        settingsCol.removeAllViews();
        setSpeedLabel = null;
        setSpeedBar = null;

        int bgCard = Color.parseColor("#1E293B");
        int bgNav  = Color.parseColor("#0284C7");
        int bgCancel = Color.parseColor("#334155");

        switch (currentPage) {
            case PAGE_OPT_HOME: {
                addSetBtn("Zurück", bgNav, Color.WHITE, 12, v -> openPage(PAGE_MAIN));
                addSpeedCard();
                addSetBtn("● Handfläche unten  ›", bgCard, Color.parseColor("#4ADE80"), 12,
                    v -> openPage(PAGE_CAT_POINTER));
                addSetBtn("● Handkante (Pause)  ›", bgCard, Color.parseColor("#FBBF24"), 12,
                    v -> openPage(PAGE_CAT_CLUTCH));
                addSetBtn("● Handfläche oben  ›", bgCard, Color.parseColor("#C084FC"), 12,
                    v -> openPage(PAGE_CAT_PALM_UP));
                addSetBtn("● Krone: " + WatchAirMouseEngine.getCrownModeLabel(engine.getCrownMode()) + "  ›",
                    bgCard, Color.parseColor("#38BDF8"), 11, v -> openPage(PAGE_PICK_CROWN));
                addSetBtn("Uhr & Kalibrierung  ›", bgCard, Color.parseColor("#CBD5E1"), 12,
                    v -> openPage(PAGE_CAT_WATCH));
                break;
            }
            case PAGE_CAT_POINTER: {
                String[] pinchNames = { "Aus", "1x Pinch", "2x Pinch" };
                String[] strNames   = { "Leicht", "Mittel", "Stark" };
                addSectionHeader("Handfläche unten", Color.parseColor("#4ADE80"));
                addSetBtn("‹ Optionen", bgNav, Color.WHITE, 12, v -> openPage(PAGE_OPT_HOME));
                addSetBtn("Pinch: " + pinchNames[engine.getPinchMode()], bgCard, Color.WHITE, 12, v -> {
                    engine.setPinchMode((engine.getPinchMode() + 1) % 3);
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });
                addSetBtn("Stärke: " + strNames[engine.getPinchStrength()], bgCard, Color.WHITE, 12, v -> {
                    engine.setPinchStrength((engine.getPinchStrength() + 1) % 3);
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });
                addSetBtn("Y-Achse: " + (engine.getInvertY() ? "Umgekehrt" : "Normal"), bgCard, Color.WHITE, 12, v -> {
                    engine.setInvertY(!engine.getInvertY());
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });
                addSetBtn("Arm runter Pause: " + (engine.getAutoPauseArm() ? "An" : "Aus"), bgCard, Color.WHITE, 11, v -> {
                    engine.setAutoPauseArm(!engine.getAutoPauseArm());
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });
                break;
            }
            case PAGE_CAT_CLUTCH: {
                addSectionHeader("Handkante (Pause)", Color.parseColor("#FBBF24"));
                addSetBtn("‹ Optionen", bgNav, Color.WHITE, 12, v -> openPage(PAGE_OPT_HOME));
                addSetBtn("Dreh-Clutch: " + (engine.getAutoWristClutch() ? "An" : "Aus"), bgCard, Color.WHITE, 12, v -> {
                    engine.setAutoWristClutch(!engine.getAutoWristClutch());
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });
                String actLbl = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_CLUTCH_PINCH));
                addSetBtn("Pinch: " + actLbl + "  ›", bgCard, Color.parseColor("#FBBF24"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_CLUTCH_PINCH, PAGE_CAT_CLUTCH));
                break;
            }
            case PAGE_CAT_PALM_UP: {
                addSectionHeader("Handfläche oben", Color.parseColor("#C084FC"));
                addSetBtn("‹ Optionen", bgNav, Color.WHITE, 12, v -> openPage(PAGE_OPT_HOME));
                addSetBtn("Gesten-Modus: " + (engine.getPalmGesturesEnabled() ? "An" : "Aus"), bgCard, Color.WHITE, 12, v -> {
                    engine.setPalmGesturesEnabled(!engine.getPalmGesturesEnabled());
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });

                String p1 = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_PALM_PINCH));
                addSetBtn("1× Pinch: " + p1 + "  ›", bgCard, Color.parseColor("#E9D5FF"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_PALM_PINCH, PAGE_CAT_PALM_UP));

                String p2 = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_PALM_DOUBLE_PINCH));
                addSetBtn("2× Pinch: " + p2 + "  ›", bgCard, Color.parseColor("#E9D5FF"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_PALM_DOUBLE_PINCH, PAGE_CAT_PALM_UP));

                addSetBtn("Hoch/Runter: " + WatchAirMouseEngine.getGestModeLabel(engine.getPalmPitchMode()),
                    bgCard, Color.parseColor("#38BDF8"), 11, v -> {
                        engine.setPalmPitchMode(1 - engine.getPalmPitchMode());
                        hapticTick(10, 90);
                        refreshSettingsButtons();
                    });
                String upLbl = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_PALM_UP));
                addSetBtn("Arm hoch: " + upLbl + "  ›", bgCard, Color.parseColor("#E9D5FF"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_PALM_UP, PAGE_CAT_PALM_UP));
                String dnLbl = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_PALM_DOWN));
                addSetBtn("Arm runter: " + dnLbl + "  ›", bgCard, Color.parseColor("#E9D5FF"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_PALM_DOWN, PAGE_CAT_PALM_UP));

                addSetBtn("Links/Rechts: " + WatchAirMouseEngine.getGestModeLabel(engine.getPalmYawMode()),
                    bgCard, Color.parseColor("#38BDF8"), 11, v -> {
                        engine.setPalmYawMode(1 - engine.getPalmYawMode());
                        hapticTick(10, 90);
                        refreshSettingsButtons();
                    });
                String ltLbl = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_PALM_LEFT));
                addSetBtn("Arm links: " + ltLbl + "  ›", bgCard, Color.parseColor("#E9D5FF"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_PALM_LEFT, PAGE_CAT_PALM_UP));
                String rtLbl = WatchAirMouseEngine.getActionLabel(engine.getSlotAction(WatchAirMouseEngine.SLOT_PALM_RIGHT));
                addSetBtn("Arm rechts: " + rtLbl + "  ›", bgCard, Color.parseColor("#E9D5FF"), 11,
                    v -> openActionPicker(WatchAirMouseEngine.SLOT_PALM_RIGHT, PAGE_CAT_PALM_UP));
                break;
            }
            case PAGE_CAT_WATCH: {
                addSectionHeader("Uhr & Kalibrierung", Color.parseColor("#CBD5E1"));
                addSetBtn("‹ Optionen", bgNav, Color.WHITE, 12, v -> openPage(PAGE_OPT_HOME));
                addSetBtn("Hand: " + (engine.getRightWrist() ? "Rechts" : "Links"), bgCard, Color.WHITE, 12, v -> {
                    engine.setRightWrist(!engine.getRightWrist());
                    hapticTick(10, 90);
                    refreshSettingsButtons();
                });
                String calTxt = engine.isTapCalibrated()
                    ? String.format(Locale.GERMAN, "Kalibriert (%.2fg) · Reset", engine.getTapEffectiveThresh())
                    : "Standard-Schwelle";
                addSetBtn(calTxt, bgCard, Color.WHITE, 11, v -> {
                    engine.resetCalibration();
                    refreshSettingsButtons();
                    Toast.makeText(this, "Pinch-Kalibrierung zurückgesetzt", Toast.LENGTH_SHORT).show();
                });
                addSetBtn(imuRecActive ? "Aufnahme läuft..." : "5s IMU-Rec (watch_imu.csv)", bgCard, Color.WHITE, 11,
                    v -> startImuRecording());
                break;
            }
            case PAGE_PICK_ACTION: {
                addSectionHeader(WatchAirMouseEngine.getSlotShortName(pickerSlot) + " wählen", Color.parseColor("#C084FC"));
                addSetBtn("‹ Abbrechen", bgCancel, Color.WHITE, 12, v -> openPage(pickerReturnPage));
                int cur = engine.getSlotAction(pickerSlot);
                for (int a = 0; a < WatchAirMouseEngine.ACT_COUNT; a++) {
                    final int actId = a;
                    boolean sel = (cur == actId);
                    addSetBtn((sel ? "✓ " : "") + WatchAirMouseEngine.getActionLabel(actId),
                        sel ? bgNav : bgCard, Color.WHITE, 12, v -> {
                            engine.setSlotAction(pickerSlot, actId);
                            hapticTick(12, 110);
                            openPage(pickerReturnPage);
                        });
                }
                break;
            }
            case PAGE_PICK_CROWN: {
                addSectionHeader("Krone belegen", Color.parseColor("#38BDF8"));
                addSetBtn("‹ Abbrechen", bgCancel, Color.WHITE, 12, v -> openPage(PAGE_OPT_HOME));
                int cur = engine.getCrownMode();
                for (int m = 0; m < WatchAirMouseEngine.CROWN_COUNT; m++) {
                    final int modeId = m;
                    boolean sel = (cur == modeId);
                    addSetBtn((sel ? "✓ " : "") + WatchAirMouseEngine.getCrownModeLabel(modeId),
                        sel ? bgNav : bgCard, Color.WHITE, 11, v -> {
                            engine.setCrownMode(modeId);
                            hapticTick(12, 110);
                            openPage(PAGE_OPT_HOME);
                        });
                }
                break;
            }
        }
    }

    private void showSettings(boolean show) {
        openPage(show ? PAGE_OPT_HOME : PAGE_MAIN);
    }

    private void refreshSettingsButtons() {
        if (currentPage == PAGE_MAIN) return;
        int sy = (settingsPane != null) ? settingsPane.getScrollY() : 0;
        renderSettingsPage();
        if (settingsPane != null) settingsPane.post(() -> settingsPane.scrollTo(0, sy));
        pushConfigToPeer();
    }

    private void pushConfigToPeer() {
        if (client != null && engine != null) {
            client.sendWatchConfig(engine.exportConfigJson());
        }
    }

    private void togglePause() {
        userPaused = !userPaused;
        hapticTick(15, 140);
        if (!userPaused) engine.beginHold();
        updateSensorSubscription();
        refreshStatusUi(false);
    }

    private void updateSensorSubscription() {
        boolean need = !userPaused || imuRecActive;
        if (need && !sensorsActive) startSensors();
        else if (!need && sensorsActive) stopSensors();

        if (!userPaused) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    private void startSensors() {
        if (sensorsActive || sensorManager == null) return;
        hasAccel = false; hasGyro = false;
        if (accelSensor != null) sensorManager.registerListener(this, accelSensor, 10_000);
        if (gyroSensor != null)  sensorManager.registerListener(this, gyroSensor, 10_000);
        sensorsActive = true;
        engine.beginHold();
    }

    private void stopSensors() {
        if (!sensorsActive || sensorManager == null) return;
        sensorManager.unregisterListener(this);
        sensorsActive = false;
        accSendX = 0; accSendY = 0;
    }

    private void startImuRecording() {
        imuRecBuf.setLength(0);
        imuRecBuf.append("t_us,ax,ay,az,gx,gy,gz\n");
        imuRecStartNs = System.nanoTime();
        imuRecActive = true;
        updateSensorSubscription();
        refreshSettingsButtons();
        Toast.makeText(this, "5s Aufnahme gestartet – jetzt zeig & pinche!", Toast.LENGTH_SHORT).show();
    }

    private void finishImuRecording() {
        imuRecActive = false;
        updateSensorSubscription();
        try {
            File dir = getExternalFilesDir(null);
            if (dir != null) {
                File out = new File(dir, "watch_imu.csv");
                try (BufferedWriter bw = new BufferedWriter(new FileWriter(out, false))) {
                    bw.write(imuRecBuf.toString());
                }
                Toast.makeText(this, "Gespeichert: " + out.getName(), Toast.LENGTH_LONG).show();
            }
        } catch (Exception e) {
            Toast.makeText(this, "Fehler: " + e.getMessage(), Toast.LENGTH_SHORT).show();
        }
        refreshSettingsButtons();
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        if (event.sensor.getType() == Sensor.TYPE_ACCELEROMETER) {
            lastAcc[0] = event.values[0];
            lastAcc[1] = event.values[1];
            lastAcc[2] = event.values[2];
            hasAccel = true;
            return;
        }
        if (event.sensor.getType() != Sensor.TYPE_GYROSCOPE) return;

        lastGyr[0] = event.values[0];
        lastGyr[1] = event.values[1];
        lastGyr[2] = event.values[2];
        hasGyro = true;
        if (!hasAccel) return;

        long nowNs = System.nanoTime();
        if (imuRecActive) {
            long elapsedUs = (nowNs - imuRecStartNs) / 1000L;
            if (elapsedUs >= 5_000_000L) {
                imuRecActive = false;
                uiHandler.post(this::finishImuRecording);
            } else {
                imuRecBuf.append(String.format(Locale.US, "%d,%.4f,%.4f,%.4f,%.2f,%.2f,%.2f\n",
                    elapsedUs,
                    lastAcc[0] / G_MPS2, lastAcc[1] / G_MPS2, lastAcc[2] / G_MPS2,
                    lastGyr[0] * RAD_TO_DEG, lastGyr[1] * RAD_TO_DEG, lastGyr[2] * RAD_TO_DEG));
            }
        }

        boolean active = !userPaused && settingsPane.getVisibility() != View.VISIBLE;
        WatchAirMouseEngine.Out out = engine.update(
            lastGyr[0], lastGyr[1], lastGyr[2],
            lastAcc[0], lastAcc[1], lastAcc[2],
            active, nowNs);

        WatchAirMouseEngine.PinchDiag d = engine.getLastDiagCopy();
        if (d.seq != lastDiagSeq) {
            lastDiagSeq = d.seq;
            if (active) {
                float thUsed = (d.posture == WatchAirMouseEngine.POSTURE_POINTER)
                    ? engine.getTapEffectiveThresh()
                    : engine.getPalmTapEffectiveThresh();
                boolean isCal = (d.posture == WatchAirMouseEngine.POSTURE_POINTER)
                    ? engine.isTapCalibrated()
                    : engine.isPalmTapCalibrated();
                client.sendTapDiag(d, thUsed, isCal);
            }
            uiHandler.post(() -> {
                if ("clutch_ok".equals(d.reason) || "palm_ok".equals(d.reason)) {
                    lastActionUiMs = System.currentTimeMillis();
                } else {
                    diagLabel.setText(String.format(Locale.GERMAN, "%.2fg · %s", d.peakSh, d.reason));
                    diagLabel.setTextColor(d.passed ? Color.parseColor("#4ADE80") : Color.parseColor("#FBBF24"));
                    crosshairPad.flash(d.passed ? Color.parseColor("#4ADE80") : Color.parseColor("#FBBF24"), 260);
                }
            });
        }

        if (active && System.currentTimeMillis() < calModeUntilMs) {
            long ms = System.currentTimeMillis();
            if (ms - lastCalTelMs >= 65L) {
                lastCalTelMs = ms;
                client.sendCalTel(out, engine.getTapEffectiveThresh(), engine.getPalmTapEffectiveThresh());
            }
        }

        if (active) {
            accSendX += out.dx;
            accSendY += out.dy;

            if (out.pinchClick) {
                if (accSendX != 0 || accSendY != 0) {
                    client.sendMove(accSendX, accSendY);
                    accSendX = 0;
                    accSendY = 0;
                    lastSendMs = System.currentTimeMillis();
                }
                hapticTick(18, 190);
                client.sendClick(0, 0);
            }

            if (out.pinchArmedTick) {
                hapticTick(6, 70);
            }

            if (out.gestureAction != WatchAirMouseEngine.ACT_NONE) {
                int flashCol = out.gestureFromPinch
                    ? Color.parseColor("#A78BFA")
                    : Color.parseColor("#C084FC");
                executeAction(
                    out.gestureAction,
                    WatchAirMouseEngine.getSlotShortName(out.gestureSource),
                    out.gestureFromPinch,
                    flashCol);
            }

            long nowMs = System.currentTimeMillis();
            if (nowMs - lastSendMs >= 16L || (out.wristClutched && (accSendX != 0 || accSendY != 0))) {
                if (accSendX != 0 || accSendY != 0) {
                    client.sendMove(accSendX, accSendY);
                    accSendX = 0;
                    accSendY = 0;
                }
                lastSendMs = nowMs;
            }
        } else {
            accSendX = 0; accSendY = 0;
        }

        if (nowNs - lastUiDrawNs >= 33_000_000L) {
            lastUiDrawNs = nowNs;
            int ringCol = userPaused ? Color.parseColor("#64748B")
                        : (out.armDropped ? Color.parseColor("#F59E0B")
                        : (out.posture == WatchAirMouseEngine.POSTURE_PALM_UP ? Color.parseColor("#A855F7")
                        : (out.posture == WatchAirMouseEngine.POSTURE_CLUTCH ? Color.parseColor("#F59E0B")
                        : Color.parseColor("#16A34A"))));
            crosshairPad.setState(out.normX, out.normY, ringCol);
            if ((System.currentTimeMillis() - lastActionUiMs) >= 850L) {
                if (out.posture == WatchAirMouseEngine.POSTURE_PALM_UP) {
                    diagLabel.setText("Hand oben · Arm neigen / Pinch");
                    diagLabel.setTextColor(Color.parseColor("#C084FC"));
                } else if (out.posture == WatchAirMouseEngine.POSTURE_CLUTCH) {
                    diagLabel.setText(String.format(Locale.GERMAN, "Roll %+.0f° · Arm umsetzen", out.rollDeg));
                    diagLabel.setTextColor(Color.parseColor("#FBBF24"));
                }
            }
        }
        int statusMode = userPaused ? 0
                       : (out.armDropped ? 1
                       : (out.posture == WatchAirMouseEngine.POSTURE_CLUTCH ? 2
                       : (out.posture == WatchAirMouseEngine.POSTURE_PALM_UP ? 3 : 4)));
        if (statusMode != lastStatusMode) {
            if (statusMode == 3 && (lastStatusMode == 2 || lastStatusMode == 4)) {
                hapticDoubleTick();
            } else if ((lastStatusMode == 4 && statusMode == 2)
                    || (lastStatusMode == 2 && statusMode == 4)
                    || (lastStatusMode == 3 && (statusMode == 2 || statusMode == 4))) {
                hapticTick(12, 120);
            }
            lastStatusMode = statusMode;
            refreshStatusUi(out.armDropped, out.posture);
        }
    }

    private void executeAction(int act, String sourceTag, boolean strongHaptic, int flashColor) {
        switch (act) {
            case WatchAirMouseEngine.ACT_SCROLL_DN:  client.sendScroll(0, -1); break;
            case WatchAirMouseEngine.ACT_SCROLL_UP:  client.sendScroll(0, 1); break;
            case WatchAirMouseEngine.ACT_VOL_UP:     client.sendKey("vol_up"); break;
            case WatchAirMouseEngine.ACT_VOL_DN:     client.sendKey("vol_down"); break;
            case WatchAirMouseEngine.ACT_BACK:       client.sendKey("back"); break;
            case WatchAirMouseEngine.ACT_HOME:       client.sendKey("home"); break;
            case WatchAirMouseEngine.ACT_LEFT:       client.sendKey("left"); break;
            case WatchAirMouseEngine.ACT_RIGHT:      client.sendKey("right"); break;
            case WatchAirMouseEngine.ACT_UP:         client.sendKey("up"); break;
            case WatchAirMouseEngine.ACT_DOWN:       client.sendKey("down"); break;
            case WatchAirMouseEngine.ACT_PLAY_PAUSE: client.sendKey("play_pause"); break;
            case WatchAirMouseEngine.ACT_MUTE:       client.sendKey("mute"); break;
            case WatchAirMouseEngine.ACT_OK:         client.sendKey("ok"); break;
            case WatchAirMouseEngine.ACT_RCLICK:     client.sendClick(1, 0); break;
            default: return;
        }
        if (strongHaptic) hapticDoubleTick();
        else hapticTick(10, 120);
        lastActionUiMs = System.currentTimeMillis();
        String txt = WatchAirMouseEngine.getActionLabel(act) + " (" + sourceTag + ")";
        uiHandler.post(() -> {
            diagLabel.setText(txt);
            diagLabel.setTextColor(flashColor);
            crosshairPad.flash(flashColor, strongHaptic ? 320 : 220);
        });
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) {}

    private void refreshTargetPill() {
        WatchRemoteClient.Peer p = client.getSelectedPeer();
        if (p == null) {
            targetPill.setText(client.isWifiReady() ? "Suche PC / TV..." : "Starte WLAN...");
            targetPill.setTextColor(Color.parseColor("#FBBF24"));
            rightBtn.setText("R-Klick");
        } else {
            int cnt = client.getPeerCount();
            targetPill.setText((p.live ? "● " : "○ ") + p.name + (cnt > 1 ? " (" + cnt + ")" : ""));
            targetPill.setTextColor(Color.parseColor(p.live ? "#4ADE80" : "#38BDF8"));
            rightBtn.setText("atv".equals(p.os) ? "Zurück" : "R-Klick");
        }
    }

    private void refreshStatusUi(boolean armDropped) {
        refreshStatusUi(armDropped, WatchAirMouseEngine.POSTURE_POINTER);
    }

    private void refreshStatusUi(boolean armDropped, int posture) {
        lastStatusMode = userPaused ? 0
                       : (armDropped ? 1
                       : (posture == WatchAirMouseEngine.POSTURE_CLUTCH ? 2
                       : (posture == WatchAirMouseEngine.POSTURE_PALM_UP ? 3 : 4)));
        if (userPaused) {
            statusLabel.setText("PAUSIERT · Tippen = Start");
            statusLabel.setTextColor(Color.parseColor("#94A3B8"));
        } else if (armDropped) {
            statusLabel.setText("ARM UNTEN (Auto-Pause)");
            statusLabel.setTextColor(Color.parseColor("#FBBF24"));
        } else if (posture == WatchAirMouseEngine.POSTURE_PALM_UP) {
            statusLabel.setText("GESTEN · Handfläche oben");
            statusLabel.setTextColor(Color.parseColor("#C084FC"));
        } else if (posture == WatchAirMouseEngine.POSTURE_CLUTCH) {
            statusLabel.setText("PAUSE · Handkante");
            statusLabel.setTextColor(Color.parseColor("#FBBF24"));
        } else {
            statusLabel.setText("AKTIV · Zeigen & Pinchen");
            statusLabel.setTextColor(Color.parseColor("#4ADE80"));
        }
    }

    private void hapticTick(long ms, int amp) {
        if (vibrator == null || !vibrator.hasVibrator()) return;
        vibrator.vibrate(VibrationEffect.createOneShot(ms, amp));
    }

    private void hapticDoubleTick() {
        if (vibrator == null || !vibrator.hasVibrator()) return;
        vibrator.vibrate(VibrationEffect.createWaveform(
            new long[] { 0, 18, 55, 22 }, new int[] { 0, 180, 0, 210 }, -1));
    }

    @Override
    public void onPeersChanged() {
        uiHandler.post(() -> {
            refreshTargetPill();
            WatchRemoteClient.Peer p = client.getSelectedPeer();
            long now = System.currentTimeMillis();
            if (p != null && p.live && (now - lastCfgPushMs) >= 3000L) {
                lastCfgPushMs = now;
                pushConfigToPeer();
            }
        });
    }

    @Override
    public void onCalExtendedReceived(JSONObject cal) {
        boolean reset = engine.applyExtendedCalibration(cal);
        uiHandler.post(() -> {
            hapticTick(25, 200);
            refreshSettingsButtons();
            pushConfigToPeer();
            Toast.makeText(this, reset ? "Kalibrierung zurückgesetzt" : "Kalibrierung übernommen!", Toast.LENGTH_SHORT).show();
        });
    }

    @Override
    public void onRemoteConfigReceived(JSONObject cfg) {
        engine.applyConfigJson(cfg);
        uiHandler.post(() -> {
            hapticTick(18, 160);
            refreshSettingsButtons();
            pushConfigToPeer();
            Toast.makeText(this, "Einstellungen übernommen!", Toast.LENGTH_SHORT).show();
        });
    }

    @Override
    public void onConfigRequested() {
        pushConfigToPeer();
    }

    @Override
    public void onCalModeChanged(boolean on) {
        calModeUntilMs = on ? (System.currentTimeMillis() + 12_000L) : 0L;
    }

    @Override
    public void onWifiState(boolean ready) {
        uiHandler.post(this::refreshTargetPill);
    }
}
