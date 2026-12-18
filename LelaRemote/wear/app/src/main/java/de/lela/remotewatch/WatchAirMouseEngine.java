package de.lela.remotewatch;

import android.content.Context;
import android.content.SharedPreferences;
import java.util.Arrays;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * 3D-Lagesensor-Maussteuerung + Wrist-Pinch-Erkennung (V2 85-ms Fenster + Rewind)
 * fuer Wear OS (Pixel Watch 4). Portiert und angepasst von Lela OS AirMouseEngine.
 */
public final class WatchAirMouseEngine {
    public static final int PINCH_OFF    = 0;
    public static final int PINCH_SINGLE = 1;
    public static final int PINCH_DOUBLE = 2;

    public static final int STR_LIGHT  = 0;
    public static final int STR_MEDIUM = 1;
    public static final int STR_STRONG = 2;

    // 3 Handhaltungs-Zonen
    public static final int POSTURE_POINTER = 0; // Handflaeche unten -> Steuern & Klicken
    public static final int POSTURE_CLUTCH  = 1; // Handkante unten / Pause
    public static final int POSTURE_PALM_UP = 2; // Handflaeche oben -> Remote-Gesten

    // Frei belegbare Aktionen
    public static final int ACT_NONE       = 0;
    public static final int ACT_SCROLL_DN  = 1;
    public static final int ACT_SCROLL_UP  = 2;
    public static final int ACT_VOL_UP     = 3;
    public static final int ACT_VOL_DN     = 4;
    public static final int ACT_BACK       = 5;
    public static final int ACT_HOME       = 6;
    public static final int ACT_LEFT       = 7;
    public static final int ACT_RIGHT      = 8;
    public static final int ACT_UP         = 9;
    public static final int ACT_DOWN       = 10;
    public static final int ACT_PLAY_PAUSE = 11;
    public static final int ACT_MUTE       = 12;
    public static final int ACT_OK         = 13;
    public static final int ACT_RCLICK     = 14;
    public static final int ACT_COUNT      = 15;

    // 7 konfigurierbare Gesten-Slots
    public static final int SLOT_CLUTCH_PINCH      = 0;
    public static final int SLOT_PALM_PINCH        = 1;
    public static final int SLOT_PALM_UP           = 2;
    public static final int SLOT_PALM_DOWN         = 3;
    public static final int SLOT_PALM_LEFT         = 4;
    public static final int SLOT_PALM_RIGHT        = 5;
    public static final int SLOT_PALM_DOUBLE_PINCH = 6;
    public static final int SLOT_COUNT             = 7;

    // Gesten-Ausloesemodus in Handflaeche oben
    public static final int GEST_MODE_STEP_AUTO    = 0; // Einzelimpuls -> erst ab Schwelle Auto-Repeat
    public static final int GEST_MODE_PROPORTIONAL = 1; // Stufenlos nach Winkel

    public static String getGestModeLabel(int mode) {
        return (mode == GEST_MODE_PROPORTIONAL) ? "Stufenlos" : "Einzel → Auto";
    }

    // Frei belegbare Kronen-Modi
    public static final int CROWN_SCROLL_V = 0;
    public static final int CROWN_VOLUME   = 1;
    public static final int CROWN_DPAD_V   = 2;
    public static final int CROWN_DPAD_H   = 3;
    public static final int CROWN_SCROLL_H = 4;
    public static final int CROWN_SPEED    = 5;
    public static final int CROWN_OFF      = 6;
    public static final int CROWN_COUNT    = 7;

    public static String getActionLabel(int act) {
        switch (act) {
            case ACT_SCROLL_DN:  return "Scroll runter";
            case ACT_SCROLL_UP:  return "Scroll hoch";
            case ACT_VOL_UP:     return "Lautstärke +";
            case ACT_VOL_DN:     return "Lautstärke −";
            case ACT_BACK:       return "Zurück";
            case ACT_HOME:       return "Home";
            case ACT_LEFT:       return "Links";
            case ACT_RIGHT:      return "Rechts";
            case ACT_UP:         return "Hoch";
            case ACT_DOWN:       return "Runter";
            case ACT_PLAY_PAUSE: return "Play/Pause";
            case ACT_MUTE:       return "Mute";
            case ACT_OK:         return "OK / Enter";
            case ACT_RCLICK:     return "Rechtsklick";
            default:             return "Aus";
        }
    }

    public static boolean isRepeatableAction(int act) {
        switch (act) {
            case ACT_SCROLL_DN:
            case ACT_SCROLL_UP:
            case ACT_VOL_UP:
            case ACT_VOL_DN:
            case ACT_LEFT:
            case ACT_RIGHT:
            case ACT_UP:
            case ACT_DOWN:
                return true;
            default:
                return false;
        }
    }

    public static String getSlotShortName(int slot) {
        switch (slot) {
            case SLOT_CLUTCH_PINCH:      return "Handkante";
            case SLOT_PALM_PINCH:        return "Hand oben 1×";
            case SLOT_PALM_DOUBLE_PINCH: return "Hand oben 2×";
            case SLOT_PALM_UP:           return "Arm hoch";
            case SLOT_PALM_DOWN:         return "Arm runter";
            case SLOT_PALM_LEFT:         return "Arm links";
            case SLOT_PALM_RIGHT:        return "Arm rechts";
            default:                     return "Geste";
        }
    }

    public static String getCrownModeLabel(int mode) {
        switch (mode) {
            case CROWN_VOLUME:   return "Lautstärke +/-";
            case CROWN_DPAD_V:   return "D-Pad Hoch/Runter";
            case CROWN_DPAD_H:   return "D-Pad Links/Rechts";
            case CROWN_SCROLL_H: return "Scroll Links/Rechts";
            case CROWN_SPEED:    return "Maus-Tempo";
            case CROWN_OFF:      return "Aus";
            default:             return "Scroll Hoch/Runter";
        }
    }

    private static final String PREFS = "lela_watch";
    private static final float RAD_TO_DEG = 57.2957795f;
    private static final float G_MPS2     = 9.80665f;

    public static final class PinchDiag {
        public float peakSh;
        public float preWMed;
        public float postWMax;
        public float minPreA = 1.0f;
        public float gdCross = 1.0f;
        public float axisDot = 1.0f;
        public final float[] hpN = new float[] { 1f, 0f, 0f };
        public boolean passed;
        public String reason = "none";
        public long seq;
        public int posture;

        public PinchDiag copy() {
            PinchDiag c = new PinchDiag();
            c.peakSh = peakSh; c.preWMed = preWMed; c.postWMax = postWMax;
            c.minPreA = minPreA; c.gdCross = gdCross; c.axisDot = axisDot;
            c.hpN[0] = hpN[0]; c.hpN[1] = hpN[1]; c.hpN[2] = hpN[2];
            c.passed = passed; c.reason = reason; c.seq = seq; c.posture = posture;
            return c;
        }
    }

    public static final class Out {
        public int dx;
        public int dy;
        public float normX;
        public float normY;
        public boolean pinchClick;
        public boolean pinchArmedTick;
        public int     posture;
        public int     gestureAction;
        public int     gestureSource;
        public boolean gestureFromPinch;
        public boolean armDropped;
        public boolean wristClutched;
        public float rollDeg;
        public float dPitchDeg;
        public float dYawDeg;
        public int   palmDir;
        public boolean palmAuto;
    }

    private static final class OneEuro1D {
        boolean init;
        float xPrev;
        float dxPrev;

        void reset() {
            init = false;
            xPrev = 0f;
            dxPrev = 0f;
        }

        private static float alpha(float cutoff, float dt) {
            float tau = 1.0f / (2.0f * (float) Math.PI * Math.max(cutoff, 0.05f));
            return 1.0f / (1.0f + tau / dt);
        }

        float filter(float x, float dt, float minCutoff, float beta, float dCutoff) {
            if (!init) {
                init = true;
                xPrev = x;
                dxPrev = 0f;
                return x;
            }
            float dx = (x - xPrev) / dt;
            float aD = alpha(dCutoff, dt);
            float ed = aD * dx + (1f - aD) * dxPrev;
            dxPrev = ed;
            float cutoff = minCutoff + beta * Math.abs(ed);
            float aX = alpha(cutoff, dt);
            float out = aX * x + (1f - aX) * xPrev;
            xPrev = out;
            return out;
        }
    }

    private static final class TapSample {
        float am;
        float wm;
        float sh;
        final float[] hp = new float[3];
        final float[] grav = new float[3];
    }

    private static final int TAP_RING_LEN = 36;
    private static final int SENT_HIST_LEN = 16;

    private final Context ctx;

    // Einstellungen (persistiert)
    private int     speedPct = 100;       // 25..250% stufenlos einstellbar (Standard 100%)
    private boolean invertY = false;
    private boolean rightWrist = false;   // false=Uhrkrone Richtung Finger (links), true=invertiert
    private int     pinchMode = PINCH_SINGLE;
    private int     pinchStrength = STR_MEDIUM;
    private boolean autoPauseArm = true;
    private boolean autoWristClutch = true;
    private boolean palmGesturesEnabled = true;
    private int     palmPitchMode = GEST_MODE_STEP_AUTO;
    private int     palmYawMode   = GEST_MODE_STEP_AUTO;
    private int     crownMode = CROWN_SCROLL_V;
    private final int[] slotActions = new int[] {
        ACT_BACK, ACT_OK, ACT_UP, ACT_DOWN, ACT_LEFT, ACT_RIGHT, ACT_HOME
    };

    private boolean tapCalibrated = false;
    private float   tapCalMed = 0f;
    private float   tapCalThresh = 0.13f;
    private final float[] tapAxis = new float[] { 1f, 0f, 0f };

    // Erweiterte Kalibrierung (Hand oben/Handkante Pinch, Roll-Offset, Gestenschwellen)
    private boolean palmTapCalibrated = false;
    private float   palmTapThresh = 0.10f;
    private float   rollOffsetDeg = 0f;
    private float   palmPitchEnterDeg = 18f;
    private float   palmPitchAutoDeg  = 33f;
    private float   palmYawEnterDeg   = 11f;
    private float   palmYawAutoDeg    = 23f;

    // Laufzeit-Zustand
    private final float[] bias = new float[3];
    private final float noiseFloor = 0.65f;
    private boolean gravInit = false;
    private final float[] grav = new float[] { 0f, 0f, 1f };

    private final TapSample[] tapRing = new TapSample[TAP_RING_LEN];
    private int tapRingHead = 0;
    private int tapRingCount = 0;
    private boolean tapCandActive = false;
    private int tapCandAge = 0;
    private float tapCandSh = 0f;
    private final float[] tapCandHp = new float[3];
    private boolean tapLpInit = false;
    private final float[] tapLp = new float[3];

    private boolean hasLastTap = false;
    private long lastTapNs = 0;
    private boolean hasPendingTap = false;
    private long pendingTapNs = 0;

    private final PinchDiag lastDiag = new PinchDiag();
    private final int[] sentHistX = new int[SENT_HIST_LEN];
    private final int[] sentHistY = new int[SENT_HIST_LEN];
    private int sentHistHead = 0;
    private int tapPreDx = 0;
    private int tapPreDy = 0;
    private boolean tapPreFreeze = false;
    private int clutchPreDx = 0;
    private int clutchPreDy = 0;

    private boolean zuptAccInit = false;
    private final float[] zuptPrevAcc = new float[3];
    private float zuptStillMs = 0f;
    private long lastNs = 0;
    private long freezeUntilNs = 0;
    private float remX = 0f;
    private float remY = 0f;
    private final OneEuro1D euroX = new OneEuro1D();
    private final OneEuro1D euroY = new OneEuro1D();
    private boolean armDropped = false;
    private boolean wristClutched = false;
    private int     posture = POSTURE_POINTER;
    private long    clutchEnteredNs = 0;
    private long    lastClutchTwistNs = 0L;
    private float   clutchPrevRollDeg = 0f;
    private long    palmEnteredNs = 0;
    private boolean palmZeroSet = false;
    private float   palmZeroPitchDeg = 0f;
    private float   palmYawDeg = 0f;
    private int     palmActiveDir = 0;
    private long    palmLastRepeatNs = 0;
    private long    palmLastActionNs = 0;
    private boolean palmFirstRepeatPending = false;
    private boolean palmInAutoZone = false;
    private boolean palmPendingSingle = false;
    private long    palmPendingSingleNs = 0;
    private long    lastGesturePinchNs = 0;

    public WatchAirMouseEngine(Context appContext) {
        this.ctx = appContext.getApplicationContext();
        for (int i = 0; i < TAP_RING_LEN; i++) tapRing[i] = new TapSample();
        load();
    }

    public synchronized void load() {
        SharedPreferences p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        if (p.contains("speedPct")) {
            speedPct = clampInt(p.getInt("speedPct", 100), 25, 250);
        } else {
            int legacy = clampInt(p.getInt("sens", 1), 0, 2);
            speedPct = (legacy == 0) ? 60 : (legacy == 2 ? 155 : 100);
        }
        invertY = p.getBoolean("invY", false);
        rightWrist = p.getBoolean("rightWrist", false);
        pinchMode = clampInt(p.getInt("pinchMode", PINCH_SINGLE), 0, 2);
        pinchStrength = clampInt(p.getInt("pinchStr", STR_MEDIUM), 0, 2);
        autoPauseArm = p.getBoolean("autoArm", true);
        autoWristClutch = p.getBoolean("wristClutch", true);
        palmGesturesEnabled = p.getBoolean("palmGest", true);
        palmPitchMode = clampInt(p.getInt("palmPitchMode", GEST_MODE_STEP_AUTO), 0, 1);
        palmYawMode = clampInt(p.getInt("palmYawMode", GEST_MODE_STEP_AUTO), 0, 1);
        crownMode = clampInt(p.getInt("crownMode", CROWN_SCROLL_V), 0, CROWN_COUNT - 1);
        int[] defSlots = { ACT_BACK, ACT_OK, ACT_UP, ACT_DOWN, ACT_LEFT, ACT_RIGHT, ACT_HOME };
        for (int i = 0; i < SLOT_COUNT; i++) {
            String key = "slot_" + i;
            if (p.contains(key)) {
                slotActions[i] = clampInt(p.getInt(key, defSlots[i]), 0, ACT_COUNT - 1);
            } else if (i == SLOT_CLUTCH_PINCH && p.contains("backGest")) {
                slotActions[i] = p.getBoolean("backGest", true) ? ACT_BACK : ACT_NONE;
            } else {
                slotActions[i] = defSlots[i];
            }
        }
        int slotVer = p.getInt("slotVer", 1);
        if (slotVer < 2) {
            if (slotActions[SLOT_PALM_PINCH] == ACT_HOME && !p.contains("slot_6")) {
                slotActions[SLOT_PALM_PINCH] = ACT_OK;
                slotActions[SLOT_PALM_DOUBLE_PINCH] = ACT_HOME;
            }
        }

        boolean tc = p.getBoolean("tapCal", false);
        float tm = p.getFloat("tapMed", 0f);
        float tt = p.getFloat("tapTh", 0.13f);
        float ax = p.getFloat("tax", 1f);
        float ay = p.getFloat("tay", 0f);
        float az = p.getFloat("taz", 0f);
        float n = len3(ax, ay, az);
        if (tc && Float.isFinite(tm) && Float.isFinite(tt) && n >= 0.1f) {
            tapCalibrated = true;
            tapCalMed = clampf(tm, 0.08f, 3.0f);
            tapCalThresh = clampf(tt, 0.09f, 0.90f);
            tapAxis[0] = ax / n; tapAxis[1] = ay / n; tapAxis[2] = az / n;
        } else {
            tapCalibrated = false;
            tapCalMed = 0f;
            tapCalThresh = 0.13f;
            tapAxis[0] = 1f; tapAxis[1] = 0f; tapAxis[2] = 0f;
        }
        palmTapCalibrated = p.getBoolean("palmTapCal", false);
        palmTapThresh = clampf(p.getFloat("palmTapTh", 0.10f), 0.065f, 0.60f);
        rollOffsetDeg = clampf(p.getFloat("rollOff", 0f), -25f, 25f);
        palmPitchEnterDeg = clampf(p.getFloat("pEnt", 18f), 10f, 30f);
        palmPitchAutoDeg  = clampf(p.getFloat("pAuto", 33f), palmPitchEnterDeg + 4f, 48f);
        palmYawEnterDeg   = clampf(p.getFloat("yEnt", 11f), 7f, 22f);
        palmYawAutoDeg    = clampf(p.getFloat("yAuto", 23f), palmYawEnterDeg + 4f, 38f);
    }

    private void save() {
        SharedPreferences.Editor ed = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putInt("speedPct", speedPct)
            .putBoolean("invY", invertY)
            .putBoolean("rightWrist", rightWrist)
            .putInt("pinchMode", pinchMode)
            .putInt("pinchStr", pinchStrength)
            .putBoolean("autoArm", autoPauseArm)
            .putBoolean("wristClutch", autoWristClutch)
            .putBoolean("palmGest", palmGesturesEnabled)
            .putInt("palmPitchMode", palmPitchMode)
            .putInt("palmYawMode", palmYawMode)
            .putInt("slotVer", 2)
            .putInt("crownMode", crownMode)
            .putBoolean("tapCal", tapCalibrated)
            .putFloat("tapMed", tapCalMed)
            .putFloat("tapTh", tapCalThresh)
            .putFloat("tax", tapAxis[0])
            .putFloat("tay", tapAxis[1])
            .putFloat("taz", tapAxis[2])
            .putBoolean("palmTapCal", palmTapCalibrated)
            .putFloat("palmTapTh", palmTapThresh)
            .putFloat("rollOff", rollOffsetDeg)
            .putFloat("pEnt", palmPitchEnterDeg)
            .putFloat("pAuto", palmPitchAutoDeg)
            .putFloat("yEnt", palmYawEnterDeg)
            .putFloat("yAuto", palmYawAutoDeg);
        for (int i = 0; i < SLOT_COUNT; i++) {
            ed.putInt("slot_" + i, slotActions[i]);
        }
        ed.apply();
    }

    public synchronized int getSpeedPct() { return speedPct; }
    public synchronized void setSpeedPct(int pct) { speedPct = clampInt(pct, 25, 250); save(); }
    public synchronized int adjustSpeedPct(int delta) {
        speedPct = clampInt(speedPct + delta, 25, 250);
        save();
        return speedPct;
    }
    public synchronized boolean getInvertY() { return invertY; }
    public synchronized void setInvertY(boolean v) { invertY = v; save(); }
    public synchronized boolean getRightWrist() { return rightWrist; }
    public synchronized void setRightWrist(boolean v) { rightWrist = v; euroX.reset(); euroY.reset(); save(); }
    public synchronized int getPinchMode() { return pinchMode; }
    public synchronized void setPinchMode(int m) { pinchMode = clampInt(m, 0, 2); hasPendingTap = false; save(); }
    public synchronized int getPinchStrength() { return pinchStrength; }
    public synchronized void setPinchStrength(int s) { pinchStrength = clampInt(s, 0, 2); save(); }
    public synchronized boolean getAutoPauseArm() { return autoPauseArm; }
    public synchronized void setAutoPauseArm(boolean v) { autoPauseArm = v; if (!v) armDropped = false; save(); }
    public synchronized boolean getAutoWristClutch() { return autoWristClutch; }
    public synchronized void setAutoWristClutch(boolean v) {
        autoWristClutch = v;
        if (!v) {
            wristClutched = false;
            posture = POSTURE_POINTER;
            palmZeroSet = false;
            palmActiveDir = 0;
        }
        save();
    }
    public synchronized boolean getPalmGesturesEnabled() { return palmGesturesEnabled; }
    public synchronized void setPalmGesturesEnabled(boolean v) {
        palmGesturesEnabled = v;
        if (!v && posture == POSTURE_PALM_UP) {
            posture = POSTURE_CLUTCH;
            palmZeroSet = false;
            palmActiveDir = 0;
            palmInAutoZone = false;
            palmPendingSingle = false;
        }
        save();
    }
    public synchronized int getPalmPitchMode() { return palmPitchMode; }
    public synchronized void setPalmPitchMode(int m) { palmPitchMode = clampInt(m, 0, 1); save(); }
    public synchronized int getPalmYawMode() { return palmYawMode; }
    public synchronized void setPalmYawMode(int m) { palmYawMode = clampInt(m, 0, 1); save(); }
    public synchronized int getCrownMode() { return crownMode; }
    public synchronized void setCrownMode(int mode) { crownMode = clampInt(mode, 0, CROWN_COUNT - 1); save(); }
    public synchronized int getSlotAction(int slot) {
        return (slot >= 0 && slot < SLOT_COUNT) ? slotActions[slot] : ACT_NONE;
    }
    public synchronized void setSlotAction(int slot, int action) {
        if (slot < 0 || slot >= SLOT_COUNT) return;
        slotActions[slot] = clampInt(action, 0, ACT_COUNT - 1);
        save();
    }
    public synchronized int cycleSlotAction(int slot) {
        if (slot < 0 || slot >= SLOT_COUNT) return ACT_NONE;
        slotActions[slot] = (slotActions[slot] + 1) % ACT_COUNT;
        save();
        return slotActions[slot];
    }
    public synchronized int getPosture() { return posture; }
    public synchronized boolean isTapCalibrated() { return tapCalibrated; }
    public synchronized boolean isArmDropped() { return armDropped; }
    public synchronized boolean isWristClutched() { return wristClutched; }

    public synchronized float getTapEffectiveThresh() {
        final float[] defTh = new float[] { 0.10f, 0.13f, 0.18f };
        final float[] calMul = new float[] { 0.78f, 1.00f, 1.28f };
        if (!tapCalibrated) return defTh[pinchStrength];
        return clampf(tapCalThresh * calMul[pinchStrength], 0.085f, 0.90f);
    }

    public synchronized float getPalmTapEffectiveThresh() {
        final float[] calMul = new float[] { 0.78f, 1.00f, 1.28f };
        if (!palmTapCalibrated) {
            return clampf(getTapEffectiveThresh() * 0.78f, 0.070f, 0.60f);
        }
        return clampf(palmTapThresh * calMul[pinchStrength], 0.065f, 0.60f);
    }

    public synchronized float getPalmTapThreshBase() { return palmTapThresh; }
    public synchronized boolean isPalmTapCalibrated() { return palmTapCalibrated; }
    public synchronized float getRollOffsetDeg() { return rollOffsetDeg; }
    public synchronized float getPalmPitchEnterDeg() { return palmPitchEnterDeg; }
    public synchronized float getPalmPitchAutoDeg() { return palmPitchAutoDeg; }
    public synchronized float getPalmYawEnterDeg() { return palmYawEnterDeg; }
    public synchronized float getPalmYawAutoDeg() { return palmYawAutoDeg; }

    public synchronized PinchDiag getLastDiagCopy() {
        return lastDiag.copy();
    }

    public synchronized void applyCalibration(float med, float thresh, float ax, float ay, float az) {
        if (!Float.isFinite(med) || !Float.isFinite(thresh)) return;
        float n = len3(ax, ay, az);
        tapCalMed = clampf(med, 0.08f, 3.0f);
        tapCalThresh = clampf(thresh, 0.09f, 0.90f);
        if (n >= 0.1f) {
            tapAxis[0] = ax / n; tapAxis[1] = ay / n; tapAxis[2] = az / n;
        } else {
            tapAxis[0] = 1f; tapAxis[1] = 0f; tapAxis[2] = 0f;
        }
        tapCalibrated = true;
        save();
    }

    public synchronized void resetCalibration() {
        tapCalibrated = false;
        tapCalMed = 0f;
        tapCalThresh = 0.13f;
        tapAxis[0] = 1f; tapAxis[1] = 0f; tapAxis[2] = 0f;
        palmTapCalibrated = false;
        palmTapThresh = 0.10f;
        rollOffsetDeg = 0f;
        palmPitchEnterDeg = 18f;
        palmPitchAutoDeg = 33f;
        palmYawEnterDeg = 11f;
        palmYawAutoDeg = 23f;
        save();
    }

    public synchronized boolean applyExtendedCalibration(JSONObject o) {
        if (o == null) return false;
        if (o.optInt("reset", 0) != 0) {
            resetCalibration();
            return true;
        }
        if (o.has("med") && o.has("th")) {
            float med = (float) o.optDouble("med", 0.28);
            float th  = (float) o.optDouble("th", 0.13);
            float ax  = (float) o.optDouble("ax", 1.0);
            float ay  = (float) o.optDouble("ay", 0.0);
            float az  = (float) o.optDouble("az", 0.0);
            if (Float.isFinite(med) && Float.isFinite(th) && th > 0.01f) {
                applyCalibration(med, th, ax, ay, az);
            }
        }
        if (o.has("thU")) {
            float thU = (float) o.optDouble("thU", palmTapThresh);
            if (Float.isFinite(thU) && thU > 0.01f) {
                palmTapThresh = clampf(thU, 0.065f, 0.60f);
                palmTapCalibrated = true;
            }
        }
        if (o.has("rOff")) {
            float ro = (float) o.optDouble("rOff", rollOffsetDeg);
            if (Float.isFinite(ro)) rollOffsetDeg = clampf(ro, -25f, 25f);
        }
        if (o.has("pEnt")) palmPitchEnterDeg = clampf((float) o.optDouble("pEnt", palmPitchEnterDeg), 10f, 30f);
        if (o.has("pAuto")) palmPitchAutoDeg = clampf((float) o.optDouble("pAuto", palmPitchAutoDeg), palmPitchEnterDeg + 4f, 48f);
        if (o.has("yEnt")) palmYawEnterDeg = clampf((float) o.optDouble("yEnt", palmYawEnterDeg), 7f, 22f);
        if (o.has("yAuto")) palmYawAutoDeg = clampf((float) o.optDouble("yAuto", palmYawAutoDeg), palmYawEnterDeg + 4f, 38f);
        if (o.has("spd")) speedPct = clampInt(o.optInt("spd", speedPct), 25, 250);
        save();
        return false;
    }

    public synchronized String exportConfigJson() {
        try {
            JSONObject o = new JSONObject();
            o.put("c", "wcfg");
            o.put("spd", speedPct);
            o.put("invY", invertY ? 1 : 0);
            o.put("rw", rightWrist ? 1 : 0);
            o.put("pm", pinchMode);
            o.put("ps", pinchStrength);
            o.put("arm", autoPauseArm ? 1 : 0);
            o.put("cl", autoWristClutch ? 1 : 0);
            o.put("pg", palmGesturesEnabled ? 1 : 0);
            o.put("cm", crownMode);
            o.put("ppm", palmPitchMode);
            o.put("pym", palmYawMode);
            JSONArray arr = new JSONArray();
            for (int i = 0; i < SLOT_COUNT; i++) arr.put(slotActions[i]);
            o.put("slots", arr);
            o.put("cal", tapCalibrated ? 1 : 0);
            o.put("th", Math.round(tapCalThresh * 1000f) / 1000f);
            o.put("calU", palmTapCalibrated ? 1 : 0);
            o.put("thU", Math.round(palmTapThresh * 1000f) / 1000f);
            o.put("rOff", Math.round(rollOffsetDeg * 10f) / 10f);
            o.put("pEnt", Math.round(palmPitchEnterDeg * 10f) / 10f);
            o.put("pAuto", Math.round(palmPitchAutoDeg * 10f) / 10f);
            o.put("yEnt", Math.round(palmYawEnterDeg * 10f) / 10f);
            o.put("yAuto", Math.round(palmYawAutoDeg * 10f) / 10f);
            return o.toString();
        } catch (Throwable t) {
            return "{\"c\":\"wcfg\"}";
        }
    }

    public synchronized void applyConfigJson(JSONObject o) {
        if (o == null) return;
        if (o.has("spd")) speedPct = clampInt(o.optInt("spd", speedPct), 25, 250);
        if (o.has("invY")) invertY = o.optInt("invY", invertY ? 1 : 0) != 0;
        if (o.has("rw")) {
            boolean nextRw = o.optInt("rw", rightWrist ? 1 : 0) != 0;
            if (nextRw != rightWrist) { rightWrist = nextRw; euroX.reset(); euroY.reset(); }
        }
        if (o.has("pm")) { pinchMode = clampInt(o.optInt("pm", pinchMode), 0, 2); hasPendingTap = false; }
        if (o.has("ps")) pinchStrength = clampInt(o.optInt("ps", pinchStrength), 0, 2);
        if (o.has("arm")) {
            autoPauseArm = o.optInt("arm", autoPauseArm ? 1 : 0) != 0;
            if (!autoPauseArm) armDropped = false;
        }
        if (o.has("cl")) {
            autoWristClutch = o.optInt("cl", autoWristClutch ? 1 : 0) != 0;
            if (!autoWristClutch) {
                wristClutched = false; posture = POSTURE_POINTER; palmZeroSet = false; palmActiveDir = 0;
            }
        }
        if (o.has("pg")) {
            palmGesturesEnabled = o.optInt("pg", palmGesturesEnabled ? 1 : 0) != 0;
            if (!palmGesturesEnabled && posture == POSTURE_PALM_UP) {
                posture = POSTURE_CLUTCH; palmZeroSet = false; palmActiveDir = 0; palmInAutoZone = false; palmPendingSingle = false;
            }
        }
        if (o.has("cm")) crownMode = clampInt(o.optInt("cm", crownMode), 0, CROWN_COUNT - 1);
        if (o.has("ppm")) palmPitchMode = clampInt(o.optInt("ppm", palmPitchMode), 0, 1);
        if (o.has("pym")) palmYawMode = clampInt(o.optInt("pym", palmYawMode), 0, 1);
        JSONArray arr = o.optJSONArray("slots");
        if (arr != null) {
            for (int i = 0; i < Math.min(arr.length(), SLOT_COUNT); i++) {
                slotActions[i] = clampInt(arr.optInt(i, slotActions[i]), 0, ACT_COUNT - 1);
            }
        }
        if (o.has("th")) {
            float th = (float) o.optDouble("th", tapCalThresh);
            if (Float.isFinite(th) && th > 0.01f) { tapCalThresh = clampf(th, 0.08f, 0.90f); tapCalibrated = true; }
        }
        if (o.has("thU")) {
            float thU = (float) o.optDouble("thU", palmTapThresh);
            if (Float.isFinite(thU) && thU > 0.01f) { palmTapThresh = clampf(thU, 0.065f, 0.60f); palmTapCalibrated = true; }
        }
        if (o.has("rOff")) {
            float ro = (float) o.optDouble("rOff", rollOffsetDeg);
            if (Float.isFinite(ro)) rollOffsetDeg = clampf(ro, -25f, 25f);
        }
        if (o.has("pEnt")) palmPitchEnterDeg = clampf((float) o.optDouble("pEnt", palmPitchEnterDeg), 10f, 30f);
        if (o.has("pAuto")) palmPitchAutoDeg = clampf((float) o.optDouble("pAuto", palmPitchAutoDeg), palmPitchEnterDeg + 4f, 48f);
        if (o.has("yEnt")) palmYawEnterDeg = clampf((float) o.optDouble("yEnt", palmYawEnterDeg), 7f, 22f);
        if (o.has("yAuto")) palmYawAutoDeg = clampf((float) o.optDouble("yAuto", palmYawAutoDeg), palmYawEnterDeg + 4f, 38f);
        save();
    }

    public synchronized void beginHold() {
        tapCandActive = false;
        hasPendingTap = false;
        tapPreFreeze = false;
        tapPreDx = 0;
        tapPreDy = 0;
        Arrays.fill(sentHistX, 0);
        Arrays.fill(sentHistY, 0);
        remX = 0f;
        remY = 0f;
        euroX.reset();
        euroY.reset();
    }

    public synchronized void freezeCursorMs(long ms) {
        long target = System.nanoTime() + ms * 1_000_000L;
        if (target - freezeUntilNs > 0) freezeUntilNs = target;
        remX = 0f;
        remY = 0f;
    }

    public synchronized Out update(float gxRad, float gyRad, float gzRad,
                                    float axMps2, float ayMps2, float azMps2,
                                    boolean active, long nowNs) {
        Out out = new Out();
        if (!Float.isFinite(gxRad) || !Float.isFinite(gyRad) || !Float.isFinite(gzRad) ||
            !Float.isFinite(axMps2) || !Float.isFinite(ayMps2) || !Float.isFinite(azMps2)) {
            return out;
        }

        float gx = gxRad * RAD_TO_DEG;
        float gy = gyRad * RAD_TO_DEG;
        float gz = gzRad * RAD_TO_DEG;
        float ax = axMps2 / G_MPS2;
        float ay = ayMps2 / G_MPS2;
        float az = azMps2 / G_MPS2;

        float dt = (lastNs == 0) ? 0.01f : ((nowNs - lastNs) * 1e-9f);
        lastNs = nowNs;
        dt = clampf(dt, 0.002f, 0.10f);

        float aMag = len3(ax, ay, az);
        if (!gravInit) {
            if (aMag > 0.25f) {
                grav[0] = ax / aMag; grav[1] = ay / aMag; grav[2] = az / aMag;
                gravInit = true;
            }
        } else if (aMag > 0.85f && aMag < 1.15f) {
            float bx = 0.90f * grav[0] + 0.10f * (ax / aMag);
            float by = 0.90f * grav[1] + 0.10f * (ay / aMag);
            float bz = 0.90f * grav[2] + 0.10f * (az / aMag);
            float bLen = len3(bx, by, bz);
            if (bLen > 0.25f) {
                grav[0] = bx / bLen; grav[1] = by / bLen; grav[2] = bz / bLen;
            }
        }

        // Armwinkel & Auto-Pause wenn der Arm entspannt herunterhaengt
        float fingerAxisX = rightWrist ? -1.0f : 1.0f;
        float armDot = grav[0] * fingerAxisX;
        float pitchDeg = (float) (Math.asin(clampf(armDot, -1f, 1f)) * RAD_TO_DEG);
        if (autoPauseArm && gravInit) {
            float dropEnter = (posture == POSTURE_PALM_UP) ? -0.88f : -0.68f;
            float dropExit  = (posture == POSTURE_PALM_UP) ? -0.74f : -0.50f;
            if (!armDropped && armDot < dropEnter) {
                armDropped = true;
                palmActiveDir = 0;
                palmZeroSet = false;
                beginHold();
            } else if (armDropped && armDot > dropExit) {
                armDropped = false;
                beginHold();
            }
        } else {
            armDropped = false;
        }

        // 3-Zonen Handhaltung: Handflaeche unten (Pointer) / Handkante (Pause) / Handflaeche oben (Gesten)
        float signedGy = rightWrist ? -grav[1] : grav[1];
        float rawRollDeg = (float) (Math.atan2(signedGy, grav[2]) * RAD_TO_DEG);
        float rollDeg = wrapDeg180(rawRollDeg - rollOffsetDeg);
        float absRoll = Math.abs(rollDeg);
        out.rollDeg = rollDeg;

        boolean clutchRewindNow = false;
        if (autoWristClutch && gravInit && !armDropped) {
            boolean rollReliable = Math.abs(armDot) < 0.90f;
            if (rollReliable) {
                if (posture == POSTURE_POINTER) {
                    if (palmGesturesEnabled && absRoll > 135f) {
                        captureClutchRewind();
                        clutchRewindNow = true;
                        posture = POSTURE_PALM_UP;
                        beginHold();
                        enterPalmUp(nowNs);
                    } else if (rollDeg > 38f || rollDeg < -62f) {
                        captureClutchRewind();
                        clutchRewindNow = true;
                        posture = POSTURE_CLUTCH;
                        clutchEnteredNs = nowNs;
                        lastClutchTwistNs = nowNs;
                        clutchPrevRollDeg = rollDeg;
                        beginHold();
                    }
                } else if (posture == POSTURE_CLUTCH) {
                    if (palmGesturesEnabled && absRoll > 135f) {
                        posture = POSTURE_PALM_UP;
                        beginHold();
                        enterPalmUp(nowNs);
                    } else if (rollDeg < 24f && rollDeg > -48f) {
                        posture = POSTURE_POINTER;
                        beginHold();
                        freezeCursorMs(160);
                    }
                } else { // POSTURE_PALM_UP
                    float palmExitRoll = (palmActiveDir == 3 || palmActiveDir == 4 || Math.abs(palmYawDeg) >= 8f) ? 98f : 118f;
                    if (!palmGesturesEnabled || absRoll < palmExitRoll) {
                        palmActiveDir = 0;
                        palmZeroSet = false;
                        palmYawDeg = 0f;
                        palmInAutoZone = false;
                        palmPendingSingle = false;
                        if (rollDeg < 24f && rollDeg > -48f) {
                            posture = POSTURE_POINTER;
                            beginHold();
                            freezeCursorMs(160);
                        } else {
                            posture = POSTURE_CLUTCH;
                            clutchEnteredNs = nowNs;
                            lastClutchTwistNs = nowNs;
                            clutchPrevRollDeg = rollDeg;
                            beginHold();
                        }
                    }
                }
            }
        } else {
            posture = POSTURE_POINTER;
            palmActiveDir = 0;
            palmZeroSet = false;
            palmInAutoZone = false;
            palmPendingSingle = false;
        }

        wristClutched = (posture != POSTURE_POINTER);
        out.armDropped = armDropped;
        out.wristClutched = wristClutched;
        out.posture = posture;
        boolean effectiveActive = active && !armDropped && (posture == POSTURE_POINTER);

        float wx = gx - bias[0];
        float wy = gy - bias[1];
        float wz = gz - bias[2];
        float wMag = len3(wx, wy, wz);
        float rawH = -(wx * grav[0] + wy * grav[1] + wz * grav[2]);

        if (active && !armDropped && posture == POSTURE_CLUTCH) {
            float dRoll = Math.abs(wrapDeg180(rollDeg - clutchPrevRollDeg));
            clutchPrevRollDeg = rollDeg;
            if (!tapCandActive && (Math.abs(wx) > 28f || wMag > 35f || dRoll > 3.0f)) {
                lastClutchTwistNs = nowNs;
            }
        } else {
            clutchPrevRollDeg = rollDeg;
        }

        // Handflaeche oben: relative 4-Wege-Armgesten (Hoch / Runter / Links / Rechts)
        if (active && !armDropped && posture == POSTURE_PALM_UP) {
            if (palmPendingSingle && (nowNs - palmPendingSingleNs) > 480_000_000L) {
                palmPendingSingle = false;
                if (slotActions[SLOT_PALM_PINCH] != ACT_NONE) {
                    lastGesturePinchNs = nowNs;
                    out.gestureAction = slotActions[SLOT_PALM_PINCH];
                    out.gestureSource = SLOT_PALM_PINCH;
                    out.gestureFromPinch = true;
                }
            }

            long palmAgeNs = nowNs - palmEnteredNs;
            if (!palmZeroSet) {
                if (palmAgeNs >= 220_000_000L && (wMag < 45f || palmAgeNs >= 420_000_000L)) {
                    palmZeroPitchDeg = pitchDeg;
                    palmYawDeg = 0f;
                    palmActiveDir = 0;
                    palmInAutoZone = false;
                    palmFirstRepeatPending = false;
                    palmZeroSet = true;
                }
            } else {
                if (Math.abs(rawH) > 1.8f) {
                    palmYawDeg = clampf(palmYawDeg + rawH * dt, -55f, 55f);
                } else if (palmActiveDir == 0 && Math.abs(rawH) < 2.0f && Math.abs(palmYawDeg) < 6f) {
                    palmYawDeg *= Math.max(0f, 1f - 2.0f * dt);
                }

                float dPitch = pitchDeg - palmZeroPitchDeg;
                float dYaw = palmYawDeg;
                out.dPitchDeg = dPitch;
                out.dYawDeg = dYaw;
                float pEnt = palmPitchEnterDeg;
                float yEnt = palmYawEnterDeg;
                if (palmActiveDir == 0) {
                    float normP = Math.abs(dPitch) / pEnt;
                    float normY = Math.abs(dYaw) / yEnt;
                    if (normP >= 1.0f && normP >= normY * 1.15f) {
                        palmActiveDir = (dPitch > 0f) ? 1 : 2;
                    } else if (normY >= 1.0f && normY >= normP * 1.15f) {
                        palmActiveDir = (dYaw > 0f) ? 4 : 3;
                    }
                    if (palmActiveDir != 0) {
                        palmPendingSingle = false;
                        int gSlot = dirToSlot(palmActiveDir);
                        int act = slotActions[gSlot];
                        palmLastRepeatNs = nowNs;
                        palmLastActionNs = nowNs;
                        palmFirstRepeatPending = true;
                        palmInAutoZone = false;
                        if (act != ACT_NONE) {
                            out.gestureAction = act;
                            out.gestureSource = gSlot;
                            out.gestureFromPinch = false;
                        }
                    }
                } else {
                    float pExit = pEnt * 0.55f;
                    float yExit = yEnt * 0.52f;
                    boolean returned =
                        (palmActiveDir == 1 && dPitch < pExit) ||
                        (palmActiveDir == 2 && dPitch > -pExit) ||
                        (palmActiveDir == 3 && dYaw > -yExit) ||
                        (palmActiveDir == 4 && dYaw < yExit);
                    if (returned) {
                        palmActiveDir = 0;
                        palmInAutoZone = false;
                        palmFirstRepeatPending = false;
                    } else {
                        int gSlot = dirToSlot(palmActiveDir);
                        int act = slotActions[gSlot];
                        if (isRepeatableAction(act)) {
                            boolean isPitch = (palmActiveDir <= 2);
                            int mode = isPitch ? palmPitchMode : palmYawMode;
                            float mag = isPitch ? Math.abs(dPitch) : Math.abs(dYaw);
                            if (mode == GEST_MODE_STEP_AUTO) {
                                float autoEnter = isPitch ? palmPitchAutoDeg : palmYawAutoDeg;
                                float autoExit  = Math.max((isPitch ? pEnt : yEnt) + 2f, autoEnter - 4.5f);
                                float fullDeg   = autoEnter + (isPitch ? 22f : 17f);
                                if (!palmInAutoZone) {
                                    if (mag >= autoEnter) {
                                        palmInAutoZone = true;
                                        if ((nowNs - palmLastRepeatNs) >= 260_000_000L) {
                                            palmLastRepeatNs = nowNs;
                                            palmLastActionNs = nowNs;
                                            out.gestureAction = act;
                                            out.gestureSource = gSlot;
                                            out.gestureFromPinch = false;
                                        }
                                    }
                                } else if (mag < autoExit) {
                                    palmInAutoZone = false;
                                } else {
                                    float t = clampf((mag - autoEnter) / (fullDeg - autoEnter), 0f, 1f);
                                    float curve = 0.45f * t + 0.55f * t * t;
                                    long repeatMs = Math.round(480f - 310f * curve);
                                    if ((nowNs - palmLastRepeatNs) >= repeatMs * 1_000_000L) {
                                        palmLastRepeatNs = nowNs;
                                        palmLastActionNs = nowNs;
                                        out.gestureAction = act;
                                        out.gestureSource = gSlot;
                                        out.gestureFromPinch = false;
                                    }
                                }
                            } else {
                                float enterDeg = isPitch ? pEnt : yEnt;
                                float spanDeg  = isPitch ? 34f : 25f;
                                float t = clampf((mag - enterDeg) / spanDeg, 0f, 1f);
                                float curve = 0.45f * t + 0.55f * t * t;
                                long repeatMs = Math.round(720f - 550f * curve);
                                if (palmFirstRepeatPending) {
                                    repeatMs += Math.round(140f * (1f - t));
                                }
                                if ((nowNs - palmLastRepeatNs) >= repeatMs * 1_000_000L) {
                                    palmFirstRepeatPending = false;
                                    palmLastRepeatNs = nowNs;
                                    palmLastActionNs = nowNs;
                                    out.gestureAction = act;
                                    out.gestureSource = gSlot;
                                    out.gestureFromPinch = false;
                                }
                            }
                        }
                    }
                }
                out.palmDir = palmActiveDir;
                out.palmAuto = palmInAutoZone;
            }
        }

        float da = 0f;
        if (zuptAccInit) {
            da = len3(ax - zuptPrevAcc[0], ay - zuptPrevAcc[1], az - zuptPrevAcc[2]);
        }
        zuptPrevAcc[0] = ax; zuptPrevAcc[1] = ay; zuptPrevAcc[2] = az;
        zuptAccInit = true;

        // V2 Pinch High-Pass + Ringpuffer
        if (!tapLpInit) {
            tapLp[0] = ax; tapLp[1] = ay; tapLp[2] = az;
            tapLpInit = true;
        }
        float hpx = ax - tapLp[0];
        float hpy = ay - tapLp[1];
        float hpz = az - tapLp[2];
        float lpAlpha = clampf(dt / (0.0355f + dt), 0.10f, 0.45f);
        tapLp[0] += lpAlpha * hpx;
        tapLp[1] += lpAlpha * hpy;
        tapLp[2] += lpAlpha * hpz;
        float shock = len3(hpx, hpy, hpz);

        TapSample slot = tapRing[tapRingHead];
        slot.am = aMag;
        slot.wm = wMag;
        slot.sh = shock;
        slot.hp[0] = hpx; slot.hp[1] = hpy; slot.hp[2] = hpz;
        slot.grav[0] = grav[0]; slot.grav[1] = grav[1]; slot.grav[2] = grav[2];
        tapRingHead = (tapRingHead + 1) % TAP_RING_LEN;
        if (tapRingCount < TAP_RING_LEN) tapRingCount++;

        if (hasLastTap && (nowNs - lastTapNs) >= 130_000_000L) hasLastTap = false;
        if (hasPendingTap && (nowNs - pendingTapNs) > 580_000_000L) hasPendingTap = false;

        boolean tapRewindNow = false;
        boolean clutchQuiet = tapCandActive
            || ((nowNs - clutchEnteredNs) >= 350_000_000L && (nowNs - lastClutchTwistNs) >= 240_000_000L);
        boolean clutchPinchArmed = active && !armDropped && posture == POSTURE_CLUTCH
            && pinchMode != PINCH_OFF
            && slotActions[SLOT_CLUTCH_PINCH] != ACT_NONE
            && clutchQuiet
            && (nowNs - lastGesturePinchNs) >= 750_000_000L;
        boolean palmHasPinchAction = (slotActions[SLOT_PALM_PINCH] != ACT_NONE)
            || (slotActions[SLOT_PALM_DOUBLE_PINCH] != ACT_NONE);
        boolean palmPinchArmed = active && !armDropped && posture == POSTURE_PALM_UP
            && pinchMode != PINCH_OFF
            && palmHasPinchAction
            && palmZeroSet && palmActiveDir == 0
            && (nowNs - palmLastActionNs) >= 350_000_000L
            && (palmPendingSingle || (nowNs - lastGesturePinchNs) >= 750_000_000L);
        boolean pinchListen = (effectiveActive && pinchMode != PINCH_OFF) || clutchPinchArmed || palmPinchArmed;
        if (!pinchListen) {
            tapCandActive = false;
            hasPendingTap = false;
            tapPreFreeze = false;
        } else {
            float detThresh = (posture == POSTURE_POINTER) ? getTapEffectiveThresh() : getPalmTapEffectiveThresh();
            float obsThresh = Math.min(0.065f, detThresh);

            if (!tapCandActive) {
                if (!hasLastTap && shock > obsThresh && tapRingCount >= 24) {
                    tapCandActive = true;
                    tapCandAge = 0;
                    tapCandSh = shock;
                    tapCandHp[0] = hpx; tapCandHp[1] = hpy; tapCandHp[2] = hpz;
                    if (posture == POSTURE_POINTER && shock > detThresh) {
                        tapPreFreeze = true;
                        capturePreRewind();
                    } else {
                        tapPreFreeze = false;
                        tapPreDx = 0; tapPreDy = 0;
                    }
                }
            } else {
                tapCandAge++;
                if (tapCandAge <= 4 && shock > tapCandSh) {
                    tapCandSh = shock;
                    tapCandHp[0] = hpx; tapCandHp[1] = hpy; tapCandHp[2] = hpz;
                    tapCandAge = 0;
                }
                if (posture == POSTURE_POINTER && !tapPreFreeze && tapCandSh > detThresh) {
                    tapPreFreeze = true;
                    capturePreRewind();
                }
                if (tapCandAge >= 8) {
                    if (tapRingCount >= 32) {
                        int age = tapCandAge;
                        float[] preW = new float[16];
                        int preWN = 0;
                        float preShMax = 0f;
                        for (int back = age + 7; back <= age + 22 && preWN < 16; back++) {
                            TapSample s = ringAt(back);
                            preW[preWN++] = s.wm;
                            if (s.sh > preShMax) preShMax = s.sh;
                        }
                        Arrays.sort(preW, 0, preWN);
                        float preWMed = (preWN > 0) ? preW[preWN / 2] : 0f;

                        float minPreA = 9.9f;
                        for (int back = age + 2; back <= age + 22; back++) {
                            float av = ringAt(back).am;
                            if (av < minPreA) minPreA = av;
                        }

                        float postWMax = 0f;
                        for (int back = 0; back <= age - 2; back++) {
                            float wv = ringAt(back).wm;
                            if (wv > postWMax) postWMax = wv;
                        }

                        TapSample gStart = ringAt(age + 18);
                        TapSample gEnd = ringAt(0);
                        float gdCross = gStart.grav[0]*gEnd.grav[0] + gStart.grav[1]*gEnd.grav[1] + gStart.grav[2]*gEnd.grav[2];

                        float hpLen = len3(tapCandHp[0], tapCandHp[1], tapCandHp[2]);
                        float nx = (hpLen > 1e-4f) ? tapCandHp[0] / hpLen : 1f;
                        float ny = (hpLen > 1e-4f) ? tapCandHp[1] / hpLen : 0f;
                        float nz = (hpLen > 1e-4f) ? tapCandHp[2] / hpLen : 0f;
                        float axisDot = tapCalibrated ? Math.abs(nx*tapAxis[0] + ny*tapAxis[1] + nz*tapAxis[2]) : 1.0f;

                        float maxPreW = (posture == POSTURE_POINTER) ? 15f : ((posture == POSTURE_CLUTCH) ? 18f : 23f);
                        float minGd = (posture == POSTURE_POINTER) ? 0.990f : ((posture == POSTURE_CLUTCH) ? 0.988f : 0.984f);
                        String fail = null;
                        if (tapCandSh < detThresh) fail = "below_th";
                        else if (tapCandSh > 2.2f) fail = "too_hard";
                        else if (preWMed > maxPreW) fail = "pre_gyro";
                        else if (postWMax > 92f) fail = "post_gyro";
                        else if (minPreA < 0.88f) fail = "pre_drop";
                        else if (gdCross < minGd) fail = "posture";
                        else if (preShMax > tapCandSh * 0.45f && preShMax > 0.14f) fail = "recoil";
                        else if (preWMed < 2.0f && postWMax > 95f) fail = "pickup";

                        boolean ok = (fail == null);
                        lastDiag.peakSh = tapCandSh;
                        lastDiag.preWMed = preWMed;
                        lastDiag.postWMax = postWMax;
                        lastDiag.minPreA = minPreA;
                        lastDiag.gdCross = gdCross;
                        lastDiag.axisDot = axisDot;
                        lastDiag.hpN[0] = nx; lastDiag.hpN[1] = ny; lastDiag.hpN[2] = nz;
                        lastDiag.passed = ok;
                        lastDiag.posture = posture;
                        lastDiag.reason = ok
                            ? (posture == POSTURE_CLUTCH ? "clutch_ok" : (posture == POSTURE_PALM_UP ? "palm_ok" : "ok"))
                            : fail;
                        lastDiag.seq++;

                        if (ok) {
                            hasLastTap = true;
                            lastTapNs = nowNs;
                            if (posture == POSTURE_CLUTCH) {
                                lastGesturePinchNs = nowNs;
                                hasPendingTap = false;
                                out.gestureAction = slotActions[SLOT_CLUTCH_PINCH];
                                out.gestureSource = SLOT_CLUTCH_PINCH;
                                out.gestureFromPinch = true;
                            } else if (posture == POSTURE_PALM_UP) {
                                hasPendingTap = false;
                                if (slotActions[SLOT_PALM_DOUBLE_PINCH] == ACT_NONE) {
                                    lastGesturePinchNs = nowNs;
                                    out.gestureAction = slotActions[SLOT_PALM_PINCH];
                                    out.gestureSource = SLOT_PALM_PINCH;
                                    out.gestureFromPinch = true;
                                } else if (palmPendingSingle) {
                                    long gap = nowNs - palmPendingSingleNs;
                                    if (gap >= 130_000_000L && gap <= 480_000_000L) {
                                        palmPendingSingle = false;
                                        lastGesturePinchNs = nowNs;
                                        out.gestureAction = slotActions[SLOT_PALM_DOUBLE_PINCH];
                                        out.gestureSource = SLOT_PALM_DOUBLE_PINCH;
                                        out.gestureFromPinch = true;
                                    } else {
                                        palmPendingSingleNs = nowNs;
                                        out.pinchArmedTick = true;
                                    }
                                } else {
                                    palmPendingSingle = true;
                                    palmPendingSingleNs = nowNs;
                                    out.pinchArmedTick = true;
                                }
                            } else {
                                tapRewindNow = tapPreFreeze;
                                freezeCursorMs(170);
                                remX = 0f; remY = 0f;
                                euroX.reset(); euroY.reset();
                                if (pinchMode == PINCH_SINGLE) {
                                    out.pinchClick = true;
                                } else {
                                    if (hasPendingTap) {
                                        long gap = nowNs - pendingTapNs;
                                        if (gap >= 140_000_000L && gap <= 560_000_000L) {
                                            hasPendingTap = false;
                                            out.pinchClick = true;
                                        } else {
                                            pendingTapNs = nowNs;
                                        }
                                    } else {
                                        hasPendingTap = true;
                                        pendingTapNs = nowNs;
                                    }
                                }
                            }
                        }
                    }
                    tapCandActive = false;
                    tapPreFreeze = false;
                }
            }
        }

        // ZUPT Bias-Driftkompensation
        if (wMag < 2.2f && da < 0.025f) {
            zuptStillMs += dt * 1000f;
            if (zuptStillMs >= 400f) {
                bias[0] += 0.015f * wx;
                bias[1] += 0.015f * wy;
                bias[2] += 0.015f * wz;
            }
        } else {
            zuptStillMs = 0f;
        }

        // 3D-Weltprojektion: uPitch = normalize(grav x fingerAxis)
        float uPx = 0f;
        float uPy = grav[2] * fingerAxisX;
        float uPz = -grav[1] * fingerAxisX;
        float pLen = len3(uPx, uPy, uPz);
        if (pLen > 0.2f) {
            uPx /= pLen; uPy /= pLen; uPz /= pLen;
        } else {
            uPx = 0f; uPy = rightWrist ? -1f : 1f; uPz = 0f;
        }

        float rawV = (wx * uPx + wy * uPy + wz * uPz);
        if (invertY) rawV = -rawV;

        float filtH = euroX.filter(rawH, dt, 2.0f, 0.06f, 1.0f);
        float filtV = euroY.filter(rawV, dt, 2.0f, 0.06f, 1.0f);
        out.normX = clampf(filtH / 60f, -1f, 1f);
        out.normY = clampf(filtV / 60f, -1f, 1f);

        if (clutchRewindNow) {
            out.dx = -clutchPreDx;
            out.dy = -clutchPreDy;
            clutchPreDx = 0; clutchPreDy = 0;
            pushSent(0, 0);
            return out;
        }
        if (tapRewindNow) {
            out.dx = -tapPreDx;
            out.dy = -tapPreDy;
            tapPreDx = 0; tapPreDy = 0;
            pushSent(0, 0);
            return out;
        }
        boolean preTwistBlank = autoWristClutch && !wristClutched && active && !armDropped &&
            (Math.abs(wx) > 70f || ((rollDeg > 24f || rollDeg < -50f) && Math.abs(wx) > 35f));
        if (preTwistBlank || tapPreFreeze || !effectiveActive || (freezeUntilNs - System.nanoTime() > 0)) {
            if (tapPreFreeze || preTwistBlank) { remX = 0f; remY = 0f; }
            pushSent(0, 0);
            return out;
        }

        float dead = clampf(noiseFloor * 2.5f, 0.8f, 2.5f);
        float gainBase = 28.0f * (speedPct / 100.0f);

        remX += rateToPx(filtH, dead, gainBase, dt);
        remY += rateToPx(filtV, dead, gainBase, dt);

        int dx = (int) remX;
        int dy = (int) remY;
        remX -= dx;
        remY -= dy;
        int maxStep = clampInt(Math.round(50.0f * Math.max(1.0f, speedPct / 100.0f)), 50, 110);
        dx = clampInt(dx, -maxStep, maxStep);
        dy = clampInt(dy, -maxStep, maxStep);

        pushSent(dx, dy);
        out.dx = dx;
        out.dy = dy;
        return out;
    }

    private void enterPalmUp(long nowNs) {
        palmEnteredNs = nowNs;
        palmZeroSet = false;
        palmYawDeg = 0f;
        palmActiveDir = 0;
        palmLastRepeatNs = 0;
        palmFirstRepeatPending = false;
        palmInAutoZone = false;
        palmPendingSingle = false;
    }

    private static int dirToSlot(int dir) {
        switch (dir) {
            case 1:  return SLOT_PALM_UP;
            case 2:  return SLOT_PALM_DOWN;
            case 3:  return SLOT_PALM_LEFT;
            case 4:  return SLOT_PALM_RIGHT;
            default: return SLOT_PALM_UP;
        }
    }

    private TapSample ringAt(int back) {
        int idx = (tapRingHead + TAP_RING_LEN - 1 - back) % TAP_RING_LEN;
        return tapRing[idx];
    }

    private void captureClutchRewind() {
        int sx = 0, sy = 0;
        for (int k = 1; k <= 12; k++) {
            int idx = (sentHistHead + SENT_HIST_LEN - k) % SENT_HIST_LEN;
            sx += sentHistX[idx];
            sy += sentHistY[idx];
        }
        clutchPreDx = clampInt(sx, -90, 90);
        clutchPreDy = clampInt(sy, -90, 90);
        Arrays.fill(sentHistX, 0);
        Arrays.fill(sentHistY, 0);
    }

    private void capturePreRewind() {
        int sx = 0, sy = 0;
        for (int k = 1; k <= 4; k++) {
            int idx = (sentHistHead + SENT_HIST_LEN - k) % SENT_HIST_LEN;
            sx += sentHistX[idx];
            sy += sentHistY[idx];
        }
        tapPreDx = clampInt(sx, -45, 45);
        tapPreDy = clampInt(sy, -45, 45);
        Arrays.fill(sentHistX, 0);
        Arrays.fill(sentHistY, 0);
    }

    private void pushSent(int dx, int dy) {
        sentHistX[sentHistHead] = dx;
        sentHistY[sentHistHead] = dy;
        sentHistHead = (sentHistHead + 1) % SENT_HIST_LEN;
    }

    private static float rateToPx(float rate, float dead, float baseGain, float dt) {
        float ar = Math.abs(rate);
        if (ar <= dead) return 0f;
        float e = ar - dead;
        float gain = baseGain;
        if (e < 8f) gain *= (0.35f + 0.65f * (e / 8f));
        else if (e > 20f) gain *= (1.0f + Math.min(1.3f, (e - 20f) * 0.018f));
        return Math.copySign(e * dt * gain, rate);
    }

    private static float wrapDeg180(float d) {
        while (d > 180f) d -= 360f;
        while (d <= -180f) d += 360f;
        return d;
    }

    private static float len3(float x, float y, float z) {
        return (float) Math.sqrt(x*x + y*y + z*z);
    }

    private static float clampf(float v, float lo, float hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    private static int clampInt(int v, int lo, int hi) {
        return Math.max(lo, Math.min(hi, v));
    }
}
