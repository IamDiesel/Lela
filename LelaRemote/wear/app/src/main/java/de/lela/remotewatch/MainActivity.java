package de.lela.remotewatch;

import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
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
import android.widget.TextView;
import android.widget.Toast;
import java.io.BufferedWriter;
import java.io.File;
import java.io.FileWriter;
import java.util.Locale;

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
    private Button optBtn;

    // Einstellungs-Buttons
    private Button setWristBtn;
    private Button setPinchBtn;
    private Button setStrBtn;
    private Button setSensBtn;
    private Button setClutchBtn;
    private Button setArmBtn;
    private Button setInvYBtn;
    private Button setResetCalBtn;
    private Button setRecImuBtn;

    private final Runnable discoverLoop = new Runnable() {
        @Override
        public void run() {
            if (!userPaused) {
                if (client.getSelectedPeer() == null) client.discover();
                else client.ping();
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

        buildUi();
        setContentView(root);
        refreshTargetPill();
        refreshStatusUi(false);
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
        if (keyCode == KeyEvent.KEYCODE_STEM_1 || keyCode == KeyEvent.KEYCODE_STEM_2) {
            togglePause();
            return true;
        }
        return super.onKeyDown(keyCode, event);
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
        root.setOnGenericMotionListener((v, ev) -> {
            if (ev.getAction() == MotionEvent.ACTION_SCROLL &&
                ev.isFromSource(InputDevice.SOURCE_ROTARY_ENCODER)) {
                float delta = -ev.getAxisValue(MotionEvent.AXIS_SCROLL)
                            * ViewConfiguration.get(this).getScaledVerticalScrollFactor();
                rotaryAcc += (delta / dp(18));
                int steps = (int) rotaryAcc;
                if (steps != 0) {
                    rotaryAcc -= steps;
                    client.sendScroll(0, -steps);
                }
                return true;
            }
            return false;
        });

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
        leftBtn.setFocusable(true);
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

        optBtn = makePillButton("Optionen", Color.parseColor("#1E293B"), Color.parseColor("#CBD5E1"), 11);
        optBtn.setOnClickListener(v -> showSettings(true));
        LinearLayout.LayoutParams lpOpt = new LinearLayout.LayoutParams(dp(96), dp(28));
        mainPane.addView(optBtn, lpOpt);

        root.addView(mainPane, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        // 2) Einstellungen (scrollbar fuer runde Uhr)
        settingsPane = new ScrollView(this);
        settingsPane.setVisibility(View.GONE);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setPadding(dp(28), dp(26), dp(28), dp(42));

        Button backBtn = makePillButton("Zurück", Color.parseColor("#0284C7"), Color.WHITE, 12);
        backBtn.setOnClickListener(v -> showSettings(false));
        addSetItem(col, backBtn);

        setWristBtn = makeSettingBtn(v -> { engine.setRightWrist(!engine.getRightWrist()); refreshSettingsButtons(); });
        addSetItem(col, setWristBtn);

        setPinchBtn = makeSettingBtn(v -> { engine.setPinchMode((engine.getPinchMode() + 1) % 3); refreshSettingsButtons(); });
        addSetItem(col, setPinchBtn);

        setStrBtn = makeSettingBtn(v -> { engine.setPinchStrength((engine.getPinchStrength() + 1) % 3); refreshSettingsButtons(); });
        addSetItem(col, setStrBtn);

        setSensBtn = makeSettingBtn(v -> { engine.setSensLevel((engine.getSensLevel() + 1) % 3); refreshSettingsButtons(); });
        addSetItem(col, setSensBtn);

        setClutchBtn = makeSettingBtn(v -> { engine.setAutoWristClutch(!engine.getAutoWristClutch()); refreshSettingsButtons(); });
        addSetItem(col, setClutchBtn);

        setArmBtn = makeSettingBtn(v -> { engine.setAutoPauseArm(!engine.getAutoPauseArm()); refreshSettingsButtons(); });
        addSetItem(col, setArmBtn);

        setInvYBtn = makeSettingBtn(v -> { engine.setInvertY(!engine.getInvertY()); refreshSettingsButtons(); });
        addSetItem(col, setInvYBtn);

        setResetCalBtn = makeSettingBtn(v -> {
            engine.resetCalibration();
            refreshSettingsButtons();
            Toast.makeText(this, "Pinch-Kalibrierung zurückgesetzt", Toast.LENGTH_SHORT).show();
        });
        addSetItem(col, setResetCalBtn);

        setRecImuBtn = makeSettingBtn(v -> startImuRecording());
        addSetItem(col, setRecImuBtn);

        settingsPane.addView(col, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT));
        root.addView(settingsPane, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        refreshSettingsButtons();
    }

    private Button makeSettingBtn(View.OnClickListener click) {
        Button b = makePillButton("", Color.parseColor("#1E293B"), Color.WHITE, 12);
        b.setOnClickListener(click);
        return b;
    }

    private void addSetItem(LinearLayout col, View v) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(36));
        lp.bottomMargin = dp(6);
        col.addView(v, lp);
    }

    private void showSettings(boolean show) {
        settingsPane.setVisibility(show ? View.VISIBLE : View.GONE);
        mainPane.setVisibility(show ? View.GONE : View.VISIBLE);
        if (show) refreshSettingsButtons();
        updateSensorSubscription();
    }

    private void refreshSettingsButtons() {
        String[] pinchNames = { "Aus", "1x Pinch", "2x Pinch" };
        String[] strNames   = { "Leicht", "Mittel", "Stark" };
        String[] sensNames  = { "Langsam", "Mittel", "Schnell" };
        setWristBtn.setText("Hand: " + (engine.getRightWrist() ? "Rechts" : "Links"));
        setPinchBtn.setText("Pinch: " + pinchNames[engine.getPinchMode()]);
        setStrBtn.setText("Stärke: " + strNames[engine.getPinchStrength()]);
        setSensBtn.setText("Tempo: " + sensNames[engine.getSensLevel()]);
        setClutchBtn.setText("Dreh-Clutch: " + (engine.getAutoWristClutch() ? "An" : "Aus"));
        setArmBtn.setText("Arm runter Pause: " + (engine.getAutoPauseArm() ? "An" : "Aus"));
        setInvYBtn.setText("Y-Achse: " + (engine.getInvertY() ? "Umgekehrt" : "Normal"));
        setResetCalBtn.setText(engine.isTapCalibrated()
            ? String.format(Locale.GERMAN, "Kalibriert (%.2fg) · Reset", engine.getTapEffectiveThresh())
            : "Standard-Schwelle");
        setRecImuBtn.setText(imuRecActive ? "Aufnahme läuft..." : "5s IMU-Rec (watch_imu.csv)");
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
                client.sendTapDiag(d, engine.getTapEffectiveThresh(), engine.isTapCalibrated());
            }
            uiHandler.post(() -> {
                diagLabel.setText(String.format(Locale.GERMAN, "%.2fg · %s", d.peakSh, d.reason));
                diagLabel.setTextColor(d.passed ? Color.parseColor("#4ADE80") : Color.parseColor("#FBBF24"));
                crosshairPad.flash(d.passed ? Color.parseColor("#4ADE80") : Color.parseColor("#FBBF24"), 260);
            });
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
                        : ((out.armDropped || out.wristClutched) ? Color.parseColor("#F59E0B") : Color.parseColor("#16A34A"));
            crosshairPad.setState(out.normX, out.normY, ringCol);
            if (out.wristClutched) {
                diagLabel.setText(String.format(Locale.GERMAN, "Roll %+.0f° · Arm umsetzen", out.rollDeg));
                diagLabel.setTextColor(Color.parseColor("#FBBF24"));
            }
        }
        int statusMode = userPaused ? 0 : (out.armDropped ? 1 : (out.wristClutched ? 2 : 3));
        if (statusMode != lastStatusMode) {
            if ((lastStatusMode == 3 && statusMode == 2) || (lastStatusMode == 2 && statusMode == 3)) {
                hapticTick(12, 120);
            }
            lastStatusMode = statusMode;
            refreshStatusUi(out.armDropped, out.wristClutched);
        }
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) {}

    private void refreshTargetPill() {
        WatchRemoteClient.Peer p = client.getSelectedPeer();
        if (p == null) {
            targetPill.setText(client.isWifiReady() ? "Suche PC / TV..." : "Starte WLAN...");
            targetPill.setTextColor(Color.parseColor("#FBBF24"));
        } else {
            int cnt = client.getPeerCount();
            targetPill.setText("● " + p.name + (cnt > 1 ? " (" + cnt + ")" : ""));
            targetPill.setTextColor(Color.parseColor("#4ADE80"));
        }
    }

    private void refreshStatusUi(boolean armDropped) {
        refreshStatusUi(armDropped, false);
    }

    private void refreshStatusUi(boolean armDropped, boolean wristClutched) {
        lastStatusMode = userPaused ? 0 : (armDropped ? 1 : (wristClutched ? 2 : 3));
        if (userPaused) {
            statusLabel.setText("PAUSIERT (Tippen)");
            statusLabel.setTextColor(Color.parseColor("#94A3B8"));
        } else if (armDropped) {
            statusLabel.setText("ARM UNTEN (Auto-Pause)");
            statusLabel.setTextColor(Color.parseColor("#FBBF24"));
        } else if (wristClutched) {
            statusLabel.setText("AUSGEKUPPELT (Dreh-Clutch)");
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

    @Override
    public void onPeersChanged() {
        uiHandler.post(this::refreshTargetPill);
    }

    @Override
    public void onCalReceived(boolean reset, float med, float th, float ax, float ay, float az) {
        if (reset) engine.resetCalibration();
        else engine.applyCalibration(med, th, ax, ay, az);
        uiHandler.post(() -> {
            hapticTick(25, 200);
            refreshSettingsButtons();
            Toast.makeText(this, reset ? "Kalibrierung zurückgesetzt" : "Kalibrierung übernommen!", Toast.LENGTH_SHORT).show();
        });
    }

    @Override
    public void onWifiState(boolean ready) {
        uiHandler.post(this::refreshTargetPill);
    }
}
