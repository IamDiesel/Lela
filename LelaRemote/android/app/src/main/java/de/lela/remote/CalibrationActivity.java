package de.lela.remote;

import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/**
 * 4-Schritt Kalibrierungs-Assistent fuer Android TV:
 * 1) Zielscheiben-Test (Handflaeche unten, Maus-Tempo, Neutral-Roll)
 * 2) Handkante & Handflaeche oben (eigene Pinch-Schwelle)
 * 3) Arm-Gesten-Radar (Hoch/Runter & Links/Rechts Schwellen + Einzel->Auto/Stufenlos)
 * 4) Live-Sandkasten & Speichern auf die Uhr
 */
public class CalibrationActivity extends Activity implements LelaRemoteService.LiveDiagListener {
    private static final int STEP_TARGET = 0;
    private static final int STEP_PALM_PINCH = 1;
    private static final int STEP_ARM_GESTURES = 2;
    private static final int STEP_SANDBOX = 3;

    private final Handler ui = new Handler(Looper.getMainLooper());
    private int currentStep = STEP_TARGET;

    // Gesammelte Pinch-Daten
    private static final class DiagEntry {
        float sh;
        float hx, hy, hz;
        boolean passed;
        int pos;
        float roll;
    }

    private final List<DiagEntry> pointerDiags = new ArrayList<>();
    private final List<DiagEntry> palmDiags = new ArrayList<>();
    private final List<String> sandboxLog = new ArrayList<>();

    // Aktuelle Watch-Kalibrierungs-/Einstellungswerte
    private int speedPct = 100;
    private double curThP = 0.13;
    private double curThU = 0.10;
    private double curRollOff = 0.0;
    private double pEnt = 18.0, pAuto = 33.0;
    private double yEnt = 11.0, yAuto = 23.0;
    private int ppm = 0, pym = 0;
    private double manualThU = -1.0;

    // Live-Telemetrie
    private int livePos = 0;
    private float liveRoll = 0f;
    private float liveDP = 0f, liveDY = 0f;
    private int liveDir = 0;
    private boolean liveAuto = false;
    private float peakUp = 0f, peakDn = 0f, peakLt = 0f, peakRt = 0f;

    // UI
    private final Button[] stepTabs = new Button[4];
    private FrameLayout stageContainer;
    private View[] stepViews = new View[4];
    private TextView headerWatchTxt;

    // Schritt 1 UI
    private TargetView targetView;
    private TextView step1Info;
    private Button step1SpdLbl;

    // Schritt 2 UI
    private TextView step2Posture;
    private RollBarView rollBarView;
    private TextView step2Info;
    private TextView step2ThreshLbl;

    // Schritt 3 UI
    private GestureRadarView radarView;
    private TextView step3Info;
    private Button btnPitchMode, btnYawMode;

    // Schritt 4 UI
    private TextView step4BigEvent;
    private TextView step4LogTxt;

    private final Runnable calKeepAlive = new Runnable() {
        @Override
        public void run() {
            LelaRemoteService svc = LelaRemoteService.getInstance();
            if (svc != null) svc.sendCalMode(true);
            ui.postDelayed(this, 3500L);
        }
    };

    private static final class TargetView extends View {
        private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint ringPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint corePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float[][] pts = {
            {0.50f, 0.50f}, {0.20f, 0.25f}, {0.80f, 0.25f}, {0.80f, 0.75f}, {0.20f, 0.75f}
        };
        private int idx = 0;
        private int hits = 0;
        private long flashUntil = 0;
        private int flashColor = Color.parseColor("#4ADE80");
        private Runnable onHitCb;

        TargetView(Context ctx, Runnable onHit) {
            super(ctx);
            this.onHitCb = onHit;
            setFocusable(true);
            setClickable(true);
            bgPaint.setColor(Color.parseColor("#0F172A"));
            ringPaint.setStyle(Paint.Style.STROKE);
            ringPaint.setStrokeWidth(6f);
            corePaint.setStyle(Paint.Style.FILL);
            textPaint.setColor(Color.WHITE);
            textPaint.setTextAlign(Paint.Align.CENTER);
            textPaint.setTextSize(26f);
        }

        void nextTarget() {
            idx = (idx + 1) % pts.length;
            invalidate();
        }

        void flashHit(boolean ok) {
            flashColor = Color.parseColor(ok ? "#4ADE80" : "#FBBF24");
            flashUntil = System.currentTimeMillis() + 350L;
            if (ok) {
                hits++;
                idx = (idx + 1) % pts.length;
            }
            invalidate();
        }

        @Override
        public boolean performClick() {
            super.performClick();
            flashHit(true);
            if (onHitCb != null) onHitCb.run();
            return true;
        }

        @Override
        protected void onDraw(Canvas c) {
            int w = getWidth(), h = getHeight();
            c.drawRect(0, 0, w, h, bgPaint);

            float cx = w * pts[idx][0];
            float cy = h * pts[idx][1];
            boolean flashing = System.currentTimeMillis() < flashUntil;
            int col = flashing ? flashColor : Color.parseColor("#38BDF8");

            ringPaint.setColor(col);
            c.drawCircle(cx, cy, 74f, ringPaint);
            ringPaint.setAlpha(150);
            c.drawCircle(cx, cy, 46f, ringPaint);
            ringPaint.setAlpha(255);

            corePaint.setColor(col);
            c.drawCircle(cx, cy, 18f, corePaint);
            c.drawText("Ziel " + (idx + 1) + "/5 · Treffer: " + hits, w * 0.5f, 40f, textPaint);
        }
    }

    private static final class RollBarView extends View {
        private final Paint barBg = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint zonePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint needlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint txtPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float roll = 0f;

        RollBarView(Context ctx) {
            super(ctx);
            barBg.setColor(Color.parseColor("#1E293B"));
            needlePaint.setColor(Color.WHITE);
            needlePaint.setStrokeWidth(8f);
            txtPaint.setColor(Color.parseColor("#CBD5E1"));
            txtPaint.setTextSize(22f);
            txtPaint.setTextAlign(Paint.Align.CENTER);
        }

        void setRoll(float r) {
            this.roll = r;
            invalidate();
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight();
            float top = 28f, bot = h - 34f;
            c.drawRoundRect(20f, top, w - 20f, bot, 14f, 14f, barBg);

            // Zonen: Links PalmUp (-180..-135), Clutch (-135..-48), Pointer (-48..38), Clutch (38..135), Rechts PalmUp (135..180)
            drawZone(c, w, top, bot, -180f, -135f, "#7E22CE");
            drawZone(c, w, top, bot, -135f, -48f, "#B45309");
            drawZone(c, w, top, bot, -48f, 38f, "#15803D");
            drawZone(c, w, top, bot, 38f, 135f, "#B45309");
            drawZone(c, w, top, bot, 135f, 180f, "#7E22CE");

            float nx = mapX(w, Math.max(-180f, Math.min(180f, roll)));
            c.drawLine(nx, top - 8f, nx, bot + 8f, needlePaint);
            c.drawText(String.format(Locale.GERMAN, "Roll: %+.0f°", roll), w * 0.5f, h - 6f, txtPaint);
        }

        private void drawZone(Canvas c, float w, float top, float bot, float d0, float d1, String hex) {
            zonePaint.setColor(Color.parseColor(hex));
            zonePaint.setAlpha(180);
            c.drawRect(mapX(w, d0), top, mapX(w, d1), bot, zonePaint);
        }

        private static float mapX(float w, float deg) {
            return 20f + ((deg + 180f) / 360f) * (w - 40f);
        }
    }

    private static final class GestureRadarView extends View {
        private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint gridPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint z1Paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint z2Paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dotPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint lblPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

        float dp = 0f, dy = 0f;
        float pEnt = 18f, pAuto = 33f, yEnt = 11f, yAuto = 23f;
        int dir = 0;
        boolean auto = false;
        int posture = 0;

        GestureRadarView(Context ctx) {
            super(ctx);
            bgPaint.setColor(Color.parseColor("#0F172A"));
            gridPaint.setColor(Color.parseColor("#334155"));
            gridPaint.setStrokeWidth(2f);
            z1Paint.setStyle(Paint.Style.STROKE);
            z1Paint.setStrokeWidth(4f);
            z1Paint.setColor(Color.parseColor("#38BDF8"));
            z2Paint.setStyle(Paint.Style.STROKE);
            z2Paint.setStrokeWidth(4f);
            z2Paint.setColor(Color.parseColor("#C084FC"));
            dotPaint.setStyle(Paint.Style.FILL);
            lblPaint.setColor(Color.parseColor("#CBD5E1"));
            lblPaint.setTextSize(20f);
            lblPaint.setTextAlign(Paint.Align.CENTER);
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight();
            c.drawRect(0, 0, w, h, bgPaint);
            float cx = w * 0.5f, cy = h * 0.5f;
            float maxDeg = 55f;
            float sx = (w * 0.44f) / maxDeg;
            float sy = (h * 0.42f) / maxDeg;

            c.drawLine(cx, 16f, cx, h - 16f, gridPaint);
            c.drawLine(16f, cy, w - 16f, cy, gridPaint);

            // Zone 1 (Einzelschritt) & Zone 2 (Automatik)
            c.drawRect(cx - yEnt * sx, cy - pEnt * sy, cx + yEnt * sx, cy + pEnt * sy, z1Paint);
            c.drawRect(cx - yAuto * sx, cy - pAuto * sy, cx + yAuto * sx, cy + pAuto * sy, z2Paint);

            c.drawText("HOCH", cx, 26f, lblPaint);
            c.drawText("RUNTER", cx, h - 10f, lblPaint);
            c.drawText("LINKS", 52f, cy - 8f, lblPaint);
            c.drawText("RECHTS", w - 58f, cy - 8f, lblPaint);

            if (posture == 2) {
                float px = cx + Math.max(-maxDeg, Math.min(maxDeg, dy)) * sx;
                float py = cy - Math.max(-maxDeg, Math.min(maxDeg, dp)) * sy;
                dotPaint.setColor(auto ? Color.parseColor("#F59E0B")
                    : (dir != 0 ? Color.parseColor("#4ADE80") : Color.parseColor("#38BDF8")));
                c.drawCircle(px, py, 16f, dotPaint);
            } else {
                lblPaint.setColor(Color.parseColor("#FBBF24"));
                c.drawText("Bitte Uhr auf HANDFLÄCHE OBEN drehen", cx, cy + 40f, lblPaint);
                lblPaint.setColor(Color.parseColor("#CBD5E1"));
            }
        }
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.parseColor("#0B1220"));
        root.setPadding(24, 18, 24, 18);

        // Top Bar
        LinearLayout top = new LinearLayout(this);
        top.setOrientation(LinearLayout.HORIZONTAL);
        top.setGravity(Gravity.CENTER_VERTICAL);

        String[] tabNames = { "1. Zielscheiben", "2. Handkante/Oben", "3. Arm-Gesten", "4. Live-Test" };
        for (int i = 0; i < 4; i++) {
            final int step = i;
            Button b = makeTvBtn(tabNames[i], "#1E293B", 15);
            b.setOnClickListener(v -> showStep(step));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            lp.rightMargin = 8;
            top.addView(b, lp);
            stepTabs[i] = b;
        }

        Button btnSave = makeTvBtn("Auf Watch speichern", "#16A34A", 15);
        btnSave.setOnClickListener(v -> pushCalibrationToWatch());
        LinearLayout.LayoutParams lpSave = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpSave.rightMargin = 8;
        top.addView(btnSave, lpSave);

        Button btnReset = makeTvBtn("Reset", "#B45309", 15);
        btnReset.setOnClickListener(v -> resetAll());
        LinearLayout.LayoutParams lpRst = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpRst.rightMargin = 8;
        top.addView(btnReset, lpRst);

        Button btnClose = makeTvBtn("Schließen", "#334155", 15);
        btnClose.setOnClickListener(v -> finish());
        top.addView(btnClose);

        root.addView(top);

        headerWatchTxt = new TextView(this);
        headerWatchTxt.setTextColor(Color.parseColor("#94A3B8"));
        headerWatchTxt.setTextSize(15f);
        headerWatchTxt.setPadding(4, 8, 4, 8);
        root.addView(headerWatchTxt);

        stageContainer = new FrameLayout(this);
        LinearLayout.LayoutParams lpStage = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f);
        root.addView(stageContainer, lpStage);

        stepViews[0] = buildStep1();
        stepViews[1] = buildStep2();
        stepViews[2] = buildStep3();
        stepViews[3] = buildStep4();
        for (View sv : stepViews) stageContainer.addView(sv, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        setContentView(root);
        loadFromServiceCfg();
        showStep(STEP_TARGET);
    }

    @Override
    protected void onResume() {
        super.onResume();
        LelaRemoteService.setLiveDiagListener(this);
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc != null) svc.requestWatchConfig();
        ui.post(calKeepAlive);
        refreshHeader();
    }

    @Override
    protected void onPause() {
        ui.removeCallbacks(calKeepAlive);
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc != null) svc.sendCalMode(false);
        LelaRemoteService.setLiveDiagListener(null);
        super.onPause();
    }

    private void loadFromServiceCfg() {
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc == null) return;
        JSONObject c = svc.getLastWatchCfg();
        if (c == null) return;
        speedPct = c.optInt("spd", speedPct);
        curThP = c.optDouble("th", curThP);
        curThU = c.optDouble("thU", curThU);
        curRollOff = c.optDouble("rOff", curRollOff);
        pEnt = c.optDouble("pEnt", pEnt);
        pAuto = c.optDouble("pAuto", pAuto);
        yEnt = c.optDouble("yEnt", yEnt);
        yAuto = c.optDouble("yAuto", yAuto);
        ppm = c.optInt("ppm", ppm);
        pym = c.optInt("pym", pym);
    }

    private View buildStep1() {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);

        TextView desc = new TextView(this);
        desc.setText("Schritt 1 (Handfläche unten): Ziele mit der Uhr anvisieren & locker pinchen (mind. 3–5×).");
        desc.setTextColor(Color.WHITE);
        desc.setTextSize(17f);
        desc.setPadding(0, 0, 0, 8);
        col.addView(desc);

        targetView = new TargetView(this, () -> updateStepUi());
        col.addView(targetView, new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));

        LinearLayout bot = new LinearLayout(this);
        bot.setOrientation(LinearLayout.HORIZONTAL);
        bot.setGravity(Gravity.CENTER_VERTICAL);
        bot.setPadding(0, 10, 0, 0);

        step1Info = new TextView(this);
        step1Info.setTextColor(Color.parseColor("#CBD5E1"));
        step1Info.setTextSize(16f);
        bot.addView(step1Info, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        Button bSpdM = makeTvBtn("Tempo −", "#334155", 15);
        bSpdM.setOnClickListener(v -> adjustWatchSpeed(-15));
        bot.addView(bSpdM, margRight(8));

        step1SpdLbl = makeTvBtn("Tempo: 100%", "#1E293B", 15);
        bot.addView(step1SpdLbl, margRight(8));

        Button bSpdP = makeTvBtn("Tempo +", "#334155", 15);
        bSpdP.setOnClickListener(v -> adjustWatchSpeed(15));
        bot.addView(bSpdP, margRight(12));

        Button bNext = makeTvBtn("Nächstes Ziel", "#0284C7", 15);
        bNext.setOnClickListener(v -> targetView.nextTarget());
        bot.addView(bNext);

        col.addView(bot);
        return col;
    }

    private View buildStep2() {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);

        TextView desc = new TextView(this);
        desc.setText("Schritt 2: Hand auf HANDKANTE (Zurück) oder HANDFLÄCHE OBEN (OK/Home) drehen & 3–5× locker pinchen.");
        desc.setTextColor(Color.WHITE);
        desc.setTextSize(18f);
        desc.setPadding(0, 6, 0, 14);
        col.addView(desc);

        step2Posture = new TextView(this);
        step2Posture.setTextSize(26f);
        step2Posture.setGravity(Gravity.CENTER);
        step2Posture.setPadding(16, 18, 16, 18);
        step2Posture.setBackgroundColor(Color.parseColor("#1E293B"));
        col.addView(step2Posture, new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        rollBarView = new RollBarView(this);
        LinearLayout.LayoutParams lpRoll = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 130);
        lpRoll.topMargin = 16;
        lpRoll.bottomMargin = 16;
        col.addView(rollBarView, lpRoll);

        step2Info = new TextView(this);
        step2Info.setTextColor(Color.parseColor("#CBD5E1"));
        step2Info.setTextSize(18f);
        step2Info.setPadding(8, 8, 8, 16);
        col.addView(step2Info);

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);

        Button bM = makeTvBtn("Schwelle feiner (−0.01g)", "#334155", 16);
        bM.setOnClickListener(v -> {
            double base = (manualThU > 0) ? manualThU : getRecommendedThU();
            manualThU = Math.max(0.065, Math.min(0.40, base - 0.01));
            curThU = manualThU;
            updateStepUi();
        });
        row.addView(bM, margRight(10));

        step2ThreshLbl = new TextView(this);
        step2ThreshLbl.setTextColor(Color.parseColor("#C084FC"));
        step2ThreshLbl.setTextSize(20f);
        step2ThreshLbl.setPadding(14, 0, 14, 0);
        row.addView(step2ThreshLbl);

        Button bP = makeTvBtn("Schwelle fester (+0.01g)", "#334155", 16);
        bP.setOnClickListener(v -> {
            double base = (manualThU > 0) ? manualThU : getRecommendedThU();
            manualThU = Math.max(0.065, Math.min(0.40, base + 0.01));
            curThU = manualThU;
            updateStepUi();
        });
        row.addView(bP);
        col.addView(row);

        return col;
    }

    private View buildStep3() {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);

        radarView = new GestureRadarView(this);
        LinearLayout.LayoutParams lpRad = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1.15f);
        lpRad.rightMargin = 18;
        row.addView(radarView, lpRad);

        LinearLayout right = new LinearLayout(this);
        right.setOrientation(LinearLayout.VERTICAL);

        TextView desc = new TextView(this);
        desc.setText("Schritt 3 (Handfläche oben): Blau = Zone 1 (Einzelschritt), Violett = Zone 2 (Automatik).");
        desc.setTextColor(Color.WHITE);
        desc.setTextSize(17f);
        desc.setPadding(0, 0, 0, 10);
        right.addView(desc);

        step3Info = new TextView(this);
        step3Info.setTextColor(Color.parseColor("#CBD5E1"));
        step3Info.setTextSize(16f);
        step3Info.setPadding(0, 0, 0, 12);
        right.addView(step3Info);

        // Hoch / Runter Presets
        LinearLayout pRow = new LinearLayout(this);
        pRow.setOrientation(LinearLayout.HORIZONTAL);
        btnPitchMode = makeTvBtn("Hoch/Runter: Einzel→Auto", "#0284C7", 14);
        btnPitchMode.setOnClickListener(v -> { ppm = 1 - ppm; updateStepUi(); });
        pRow.addView(btnPitchMode, margRight(8));
        Button pFein = makeTvBtn("Fein (14°/26°)", "#1E293B", 14);
        pFein.setOnClickListener(v -> { pEnt = 14; pAuto = 26; updateStepUi(); });
        pRow.addView(pFein, margRight(6));
        Button pStd = makeTvBtn("Std (18°/33°)", "#1E293B", 14);
        pStd.setOnClickListener(v -> { pEnt = 18; pAuto = 33; updateStepUi(); });
        pRow.addView(pStd, margRight(6));
        Button pWeit = makeTvBtn("Weit (23°/40°)", "#1E293B", 14);
        pWeit.setOnClickListener(v -> { pEnt = 23; pAuto = 40; updateStepUi(); });
        pRow.addView(pWeit);
        right.addView(pRow, margBot(12));

        // Links / Rechts Presets
        LinearLayout yRow = new LinearLayout(this);
        yRow.setOrientation(LinearLayout.HORIZONTAL);
        btnYawMode = makeTvBtn("Links/Rechts: Einzel→Auto", "#0284C7", 14);
        btnYawMode.setOnClickListener(v -> { pym = 1 - pym; updateStepUi(); });
        yRow.addView(btnYawMode, margRight(8));
        Button yFein = makeTvBtn("Fein (9°/18°)", "#1E293B", 14);
        yFein.setOnClickListener(v -> { yEnt = 9; yAuto = 18; updateStepUi(); });
        yRow.addView(yFein, margRight(6));
        Button yStd = makeTvBtn("Std (11°/23°)", "#1E293B", 14);
        yStd.setOnClickListener(v -> { yEnt = 11; yAuto = 23; updateStepUi(); });
        yRow.addView(yStd, margRight(6));
        Button yWeit = makeTvBtn("Weit (15°/29°)", "#1E293B", 14);
        yWeit.setOnClickListener(v -> { yEnt = 15; yAuto = 29; updateStepUi(); });
        yRow.addView(yWeit);
        right.addView(yRow, margBot(14));

        Button bApply = makeTvBtn("Werte sofort testen (an Watch senden)", "#16A34A", 16);
        bApply.setOnClickListener(v -> pushCalibrationToWatch());
        right.addView(bApply);

        row.addView(right, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f));
        return row;
    }

    private View buildStep4() {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);

        TextView desc = new TextView(this);
        desc.setText("Schritt 4 (Live-Sandkasten): Teste Klicks, 1×/2× Pinch, Handkante & Steuerkreuz-Gesten in Echtzeit.");
        desc.setTextColor(Color.WHITE);
        desc.setTextSize(18f);
        desc.setPadding(0, 8, 0, 14);
        col.addView(desc);

        step4BigEvent = new TextView(this);
        step4BigEvent.setText("Bereit — warte auf Watch-Eingabe...");
        step4BigEvent.setTextColor(Color.parseColor("#38BDF8"));
        step4BigEvent.setTextSize(34f);
        step4BigEvent.setGravity(Gravity.CENTER);
        step4BigEvent.setBackgroundColor(Color.parseColor("#1E293B"));
        step4BigEvent.setPadding(24, 34, 24, 34);
        col.addView(step4BigEvent, new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        step4LogTxt = new TextView(this);
        step4LogTxt.setTextColor(Color.parseColor("#CBD5E1"));
        step4LogTxt.setTextSize(17f);
        step4LogTxt.setPadding(12, 18, 12, 18);
        col.addView(step4LogTxt, new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));

        Button bSave = makeTvBtn("Kalibrierung dauerhaft auf Watch speichern", "#16A34A", 18);
        bSave.setOnClickListener(v -> pushCalibrationToWatch());
        col.addView(bSave);
        return col;
    }

    private void showStep(int step) {
        currentStep = step;
        for (int i = 0; i < 4; i++) {
            stepViews[i].setVisibility(i == step ? View.VISIBLE : View.GONE);
            if (stepTabs[i] != null) {
                stepTabs[i].setBackground(tvPillBg(Color.parseColor(i == step ? "#0284C7" : "#1E293B")));
            }
        }
        updateStepUi();
    }

    private void adjustWatchSpeed(int delta) {
        speedPct = Math.max(25, Math.min(250, speedPct + delta));
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc != null) {
            try {
                JSONObject cfg = new JSONObject();
                cfg.put("c", "setcfg");
                cfg.put("spd", speedPct);
                svc.sendConfigToWatch(cfg);
            } catch (Throwable ignored) {}
        }
        updateStepUi();
    }

    private void resetAll() {
        pointerDiags.clear();
        palmDiags.clear();
        sandboxLog.clear();
        manualThU = -1.0;
        peakUp = peakDn = peakLt = peakRt = 0f;
        pEnt = 18; pAuto = 33; yEnt = 11; yAuto = 23;
        curThP = 0.13; curThU = 0.10; curRollOff = 0.0;
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc != null) {
            try {
                svc.sendCalibrationToWatch(new JSONObject("{\"c\":\"settapcal\",\"reset\":1}"));
                Toast.makeText(this, "Watch-Kalibrierung zurückgesetzt", Toast.LENGTH_SHORT).show();
            } catch (Throwable ignored) {}
        }
        updateStepUi();
    }

    private void pushCalibrationToWatch() {
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc == null || svc.getLastWatchIp().isEmpty()) {
            Toast.makeText(this, "Noch keine Watch verbunden!", Toast.LENGTH_SHORT).show();
            return;
        }
        try {
            JSONObject cal = new JSONObject();
            cal.put("c", "settapcal");
            if (pointerDiags.size() >= 2) {
                double[] ptr = computePointerStats();
                cal.put("med", ptr[0]);
                cal.put("th", ptr[1]);
                cal.put("ax", ptr[2]);
                cal.put("ay", ptr[3]);
                cal.put("az", ptr[4]);
                cal.put("rOff", ptr[5]);
                curThP = ptr[1];
                curRollOff = ptr[5];
            } else {
                cal.put("th", curThP);
                cal.put("rOff", curRollOff);
            }
            double thU = getRecommendedThU();
            cal.put("thU", thU);
            curThU = thU;
            cal.put("pEnt", pEnt);
            cal.put("pAuto", pAuto);
            cal.put("yEnt", yEnt);
            cal.put("yAuto", yAuto);
            cal.put("spd", speedPct);
            svc.sendCalibrationToWatch(cal);

            JSONObject cfg = new JSONObject();
            cfg.put("c", "setcfg");
            cfg.put("ppm", ppm);
            cfg.put("pym", pym);
            svc.sendConfigToWatch(cfg);

            Toast.makeText(this, String.format(Locale.GERMAN,
                "Gespeichert! Unten %.2fg · Oben %.2fg · Roll %+.1f°", curThP, thU, curRollOff), Toast.LENGTH_LONG).show();
        } catch (Throwable t) {
            Toast.makeText(this, "Fehler: " + t.getMessage(), Toast.LENGTH_SHORT).show();
        }
        updateStepUi();
    }

    private double[] computePointerStats() {
        List<DiagEntry> valid = new ArrayList<>();
        for (DiagEntry d : pointerDiags) if (d.passed) valid.add(d);
        if (valid.size() < 2) valid = new ArrayList<>(pointerDiags);
        List<Double> shs = new ArrayList<>();
        List<Double> rolls = new ArrayList<>();
        double sx = 0, sy = 0, sz = 0;
        for (DiagEntry d : valid) {
            shs.add((double) d.sh);
            rolls.add((double) d.roll);
            sx += d.hx; sy += d.hy; sz += d.hz;
        }
        double med = median(shs);
        double th = Math.max(0.085, Math.min(0.50, med * 0.62));
        double norm = Math.sqrt(sx * sx + sy * sy + sz * sz);
        if (norm < 1e-4) { sx = 1; sy = 0; sz = 0; norm = 1; }
        double rOff = curRollOff + median(rolls);
        rOff = Math.max(-20.0, Math.min(20.0, rOff));
        return new double[] { med, th, sx / norm, sy / norm, sz / norm, rOff };
    }

    private double getRecommendedThU() {
        if (manualThU > 0) return manualThU;
        if (palmDiags.size() < 2) return curThU;
        List<DiagEntry> valid = new ArrayList<>();
        for (DiagEntry d : palmDiags) if (d.passed) valid.add(d);
        if (valid.size() < 2) valid = new ArrayList<>(palmDiags);
        List<Double> shs = new ArrayList<>();
        for (DiagEntry d : valid) shs.add((double) d.sh);
        double med = median(shs);
        return Math.max(0.070, Math.min(0.40, med * 0.58));
    }

    private static double median(List<Double> vals) {
        if (vals.isEmpty()) return 0.0;
        Collections.sort(vals);
        int m = vals.size() / 2;
        if (vals.size() % 2 == 1) return vals.get(m);
        return 0.5 * (vals.get(m - 1) + vals.get(m));
    }

    private void refreshHeader() {
        LelaRemoteService svc = LelaRemoteService.getInstance();
        String ip = (svc != null) ? svc.getLastWatchIp() : "";
        String web = "http://" + getLocalIp() + ":" + LelaRemoteService.PAIRING_WEB_PORT;
        headerWatchTxt.setText(String.format(Locale.GERMAN,
            "Watch: %s   |   Unten-Schwelle: %.2fg   ·   Oben/Kante-Schwelle: %.2fg   |   Web-Steuerung: %s",
            ip.isEmpty() ? "Warte auf Watch..." : ip, curThP, getRecommendedThU(), web));
    }

    private void updateStepUi() {
        refreshHeader();
        if (step1Info != null) {
            String rec = (pointerDiags.size() >= 2)
                ? String.format(Locale.GERMAN, "Empfehlung: %.2fg", computePointerStats()[1])
                : "Noch mind. " + Math.max(0, 3 - pointerDiags.size()) + "× pinchen";
            step1Info.setText(String.format(Locale.GERMAN, "Pinches: %d  ·  %s", pointerDiags.size(), rec));
        }
        if (step1SpdLbl != null) step1SpdLbl.setText("Tempo: " + speedPct + "%");

        if (step2Posture != null) {
            String pName = livePos == 2 ? "HANDFLÄCHE OBEN (OK / Home / Gesten)"
                         : (livePos == 1 ? "HANDKANTE (Pause / Zurück)"
                         : "HANDFLÄCHE UNTEN (Mauszeiger)");
            int col = livePos == 2 ? Color.parseColor("#C084FC")
                    : (livePos == 1 ? Color.parseColor("#FBBF24") : Color.parseColor("#4ADE80"));
            step2Posture.setText(pName);
            step2Posture.setTextColor(col);
            rollBarView.setRoll(liveRoll);
            double rThU = getRecommendedThU();
            step2Info.setText(String.format(Locale.GERMAN,
                "Erfasste Pinches in Handkante/Oben: %d  ·  Empfohlene Schwelle: %.2fg",
                palmDiags.size(), rThU));
            step2ThreshLbl.setText(String.format(Locale.GERMAN, "%.2fg", rThU));
        }

        if (radarView != null) {
            radarView.pEnt = (float) pEnt; radarView.pAuto = (float) pAuto;
            radarView.yEnt = (float) yEnt; radarView.yAuto = (float) yAuto;
            radarView.dp = liveDP; radarView.dy = liveDY;
            radarView.dir = liveDir; radarView.auto = liveAuto;
            radarView.posture = livePos;
            radarView.invalidate();
            btnPitchMode.setText("Hoch/Runter: " + (ppm == 0 ? "Einzel→Auto" : "Stufenlos"));
            btnYawMode.setText("Links/Rechts: " + (pym == 0 ? "Einzel→Auto" : "Stufenlos"));
            step3Info.setText(String.format(Locale.GERMAN,
                "Aktuell: Hoch/Runter %+.0f° · Links/Rechts %+.0f°\n"
                + "Peaks: Hoch %.0f° · Runter %.0f° · Links %.0f° · Rechts %.0f°",
                liveDP, liveDY, peakUp, peakDn, peakLt, peakRt));
        }

        if (step4LogTxt != null) {
            StringBuilder sb = new StringBuilder();
            for (int i = sandboxLog.size() - 1; i >= 0; i--) {
                sb.append("• ").append(sandboxLog.get(i)).append("\n");
            }
            step4LogTxt.setText(sb.toString());
        }
    }

    @Override
    public void onTapDiag(JSONObject o) {
        DiagEntry d = new DiagEntry();
        d.sh = (float) o.optDouble("sh", 0);
        d.hx = (float) o.optDouble("hx", 1);
        d.hy = (float) o.optDouble("hy", 0);
        d.hz = (float) o.optDouble("hz", 0);
        d.passed = o.optInt("ok", 0) != 0;
        d.pos = o.optInt("pos", livePos);
        d.roll = liveRoll;
        String rsn = o.optString("rsn", "");

        ui.post(() -> {
            if (d.pos == 0) {
                pointerDiags.add(d);
                if (currentStep == STEP_TARGET && targetView != null) targetView.flashHit(d.passed);
            } else {
                palmDiags.add(d);
            }
            String pTag = d.pos == 2 ? "Oben" : (d.pos == 1 ? "Kante" : "Unten");
            String msg = String.format(Locale.GERMAN, "Pinch (%s): %.2fg %s (%s)",
                pTag, d.sh, d.passed ? "✓" : "✗", rsn);
            pushLog(msg);
            if (currentStep == STEP_SANDBOX && step4BigEvent != null) {
                step4BigEvent.setText(msg);
                step4BigEvent.setTextColor(Color.parseColor(d.passed ? "#4ADE80" : "#FBBF24"));
            }
            updateStepUi();
        });
    }

    @Override
    public void onCalTel(JSONObject o) {
        ui.post(() -> {
            livePos = o.optInt("pos", livePos);
            liveRoll = (float) o.optDouble("roll", liveRoll);
            liveDP = (float) o.optDouble("dp", 0);
            liveDY = (float) o.optDouble("dy", 0);
            liveDir = o.optInt("dir", 0);
            liveAuto = o.optInt("auto", 0) != 0;
            if (livePos == 2) {
                if (liveDP > peakUp) peakUp = liveDP;
                if (-liveDP > peakDn) peakDn = -liveDP;
                if (-liveDY > peakLt) peakLt = -liveDY;
                if (liveDY > peakRt) peakRt = liveDY;
            }
            if (currentStep == STEP_PALM_PINCH && rollBarView != null) {
                rollBarView.setRoll(liveRoll);
            }
            if (currentStep == STEP_ARM_GESTURES && radarView != null) {
                updateStepUi();
            } else if (currentStep == STEP_PALM_PINCH) {
                updateStepUi();
            }
        });
    }

    @Override
    public void onWatchCfg(JSONObject cfg) {
        ui.post(() -> {
            loadFromServiceCfg();
            updateStepUi();
        });
    }

    @Override
    public void onWatchEvent(String eventLabel) {
        ui.post(() -> {
            pushLog(eventLabel);
            if (currentStep == STEP_SANDBOX && step4BigEvent != null) {
                step4BigEvent.setText(eventLabel);
                step4BigEvent.setTextColor(Color.parseColor("#C084FC"));
            }
            updateStepUi();
        });
    }

    private void pushLog(String s) {
        sandboxLog.add(s);
        while (sandboxLog.size() > 8) sandboxLog.remove(0);
    }

    private Button makeTvBtn(String txt, String bgHex, float sp) {
        Button b = new Button(this);
        b.setText(txt);
        b.setAllCaps(false);
        b.setTextColor(Color.WHITE);
        b.setTextSize(sp);
        b.setBackground(tvPillBg(Color.parseColor(bgHex)));
        b.setPadding(18, 10, 18, 10);
        b.setFocusable(true);
        b.setMinHeight(0);
        b.setMinimumHeight(0);
        return b;
    }

    private static StateListDrawable tvPillBg(int color) {
        GradientDrawable norm = new GradientDrawable();
        norm.setColor(color);
        norm.setCornerRadius(14f);

        GradientDrawable foc = new GradientDrawable();
        foc.setColor(color);
        foc.setCornerRadius(14f);
        foc.setStroke(4, Color.parseColor("#38BDF8"));

        StateListDrawable st = new StateListDrawable();
        st.addState(new int[] { android.R.attr.state_focused }, foc);
        st.addState(new int[] {}, norm);
        return st;
    }

    private static LinearLayout.LayoutParams margRight(int px) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.rightMargin = px;
        return lp;
    }

    private static LinearLayout.LayoutParams margBot(int px) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.bottomMargin = px;
        return lp;
    }

    private static String getLocalIp() {
        try {
            for (java.net.NetworkInterface ni : java.util.Collections.list(java.net.NetworkInterface.getNetworkInterfaces())) {
                if (!ni.isUp() || ni.isLoopback()) continue;
                for (java.net.InetAddress addr : java.util.Collections.list(ni.getInetAddresses())) {
                    if (addr instanceof java.net.Inet4Address) return addr.getHostAddress();
                }
            }
        } catch (Throwable ignored) {}
        return "127.0.0.1";
    }
}
