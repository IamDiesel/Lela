package de.lela.remotewatch;

import android.content.Context;
import android.content.SharedPreferences;
import java.util.Arrays;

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

        public PinchDiag copy() {
            PinchDiag c = new PinchDiag();
            c.peakSh = peakSh; c.preWMed = preWMed; c.postWMax = postWMax;
            c.minPreA = minPreA; c.gdCross = gdCross; c.axisDot = axisDot;
            c.hpN[0] = hpN[0]; c.hpN[1] = hpN[1]; c.hpN[2] = hpN[2];
            c.passed = passed; c.reason = reason; c.seq = seq;
            return c;
        }
    }

    public static final class Out {
        public int dx;
        public int dy;
        public float normX;
        public float normY;
        public boolean pinchClick;
        public boolean armDropped;
        public boolean wristClutched;
        public float rollDeg;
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
    private int     sensLevel = 1;        // 0=Langsam, 1=Mittel, 2=Schnell
    private boolean invertY = false;
    private boolean rightWrist = false;   // false=Uhrkrone Richtung Finger (links), true=invertiert
    private int     pinchMode = PINCH_SINGLE;
    private int     pinchStrength = STR_MEDIUM;
    private boolean autoPauseArm = true;
    private boolean autoWristClutch = true;

    private boolean tapCalibrated = false;
    private float   tapCalMed = 0f;
    private float   tapCalThresh = 0.13f;
    private final float[] tapAxis = new float[] { 1f, 0f, 0f };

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

    public WatchAirMouseEngine(Context appContext) {
        this.ctx = appContext.getApplicationContext();
        for (int i = 0; i < TAP_RING_LEN; i++) tapRing[i] = new TapSample();
        load();
    }

    public synchronized void load() {
        SharedPreferences p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        sensLevel = clampInt(p.getInt("sens", 1), 0, 2);
        invertY = p.getBoolean("invY", false);
        rightWrist = p.getBoolean("rightWrist", false);
        pinchMode = clampInt(p.getInt("pinchMode", PINCH_SINGLE), 0, 2);
        pinchStrength = clampInt(p.getInt("pinchStr", STR_MEDIUM), 0, 2);
        autoPauseArm = p.getBoolean("autoArm", true);
        autoWristClutch = p.getBoolean("wristClutch", true);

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
    }

    private void save() {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putInt("sens", sensLevel)
            .putBoolean("invY", invertY)
            .putBoolean("rightWrist", rightWrist)
            .putInt("pinchMode", pinchMode)
            .putInt("pinchStr", pinchStrength)
            .putBoolean("autoArm", autoPauseArm)
            .putBoolean("wristClutch", autoWristClutch)
            .putBoolean("tapCal", tapCalibrated)
            .putFloat("tapMed", tapCalMed)
            .putFloat("tapTh", tapCalThresh)
            .putFloat("tax", tapAxis[0])
            .putFloat("tay", tapAxis[1])
            .putFloat("taz", tapAxis[2])
            .apply();
    }

    public synchronized int getSensLevel() { return sensLevel; }
    public synchronized void setSensLevel(int lvl) { sensLevel = clampInt(lvl, 0, 2); save(); }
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
    public synchronized void setAutoWristClutch(boolean v) { autoWristClutch = v; if (!v) wristClutched = false; save(); }
    public synchronized boolean isTapCalibrated() { return tapCalibrated; }
    public synchronized boolean isArmDropped() { return armDropped; }
    public synchronized boolean isWristClutched() { return wristClutched; }

    public synchronized float getTapEffectiveThresh() {
        final float[] defTh = new float[] { 0.10f, 0.13f, 0.18f };
        final float[] calMul = new float[] { 0.78f, 1.00f, 1.28f };
        if (!tapCalibrated) return defTh[pinchStrength];
        return clampf(tapCalThresh * calMul[pinchStrength], 0.09f, 0.90f);
    }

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

        // Auto-Pause wenn der Arm entspannt herunterhaengt
        float fingerAxisX = rightWrist ? -1.0f : 1.0f;
        if (autoPauseArm && gravInit) {
            float armDot = grav[0] * fingerAxisX;
            if (!armDropped && armDot < -0.68f) {
                armDropped = true;
                beginHold();
            } else if (armDropped && armDot > -0.50f) {
                armDropped = false;
                beginHold();
            }
        } else {
            armDropped = false;
        }

        // Dreh-Clutch: asymmetrisch (+38 Grad im Uhrzeigersinn / -68 Grad gegen Uhrzeigersinn auf linker Hand)
        float signedGy = rightWrist ? -grav[1] : grav[1];
        float rollDeg = (float) (Math.atan2(signedGy, grav[2]) * RAD_TO_DEG);
        out.rollDeg = rollDeg;

        boolean clutchRewindNow = false;
        if (autoWristClutch && gravInit && !armDropped) {
            if (!wristClutched && (rollDeg > 38f || rollDeg < -68f)) {
                captureClutchRewind();
                wristClutched = true;
                clutchRewindNow = true;
                beginHold();
            } else if (wristClutched && rollDeg < 24f && rollDeg > -50f) {
                wristClutched = false;
                beginHold();
                freezeCursorMs(140);
            }
        } else {
            wristClutched = false;
        }

        out.armDropped = armDropped;
        out.wristClutched = wristClutched;
        boolean effectiveActive = active && !armDropped && !wristClutched;

        float wx = gx - bias[0];
        float wy = gy - bias[1];
        float wz = gz - bias[2];
        float wMag = len3(wx, wy, wz);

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

        if (hasLastTap && (nowNs - lastTapNs) >= 160_000_000L) hasLastTap = false;
        if (hasPendingTap && (nowNs - pendingTapNs) > 580_000_000L) hasPendingTap = false;

        boolean tapRewindNow = false;
        if (!effectiveActive || pinchMode == PINCH_OFF) {
            tapCandActive = false;
            hasPendingTap = false;
            tapPreFreeze = false;
        } else {
            float detThresh = getTapEffectiveThresh();
            float obsThresh = Math.min(0.08f, detThresh);

            if (!tapCandActive) {
                if (!hasLastTap && shock > obsThresh && tapRingCount >= 24) {
                    tapCandActive = true;
                    tapCandAge = 0;
                    tapCandSh = shock;
                    tapCandHp[0] = hpx; tapCandHp[1] = hpy; tapCandHp[2] = hpz;
                    if (shock > detThresh) {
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
                if (!tapPreFreeze && tapCandSh > detThresh) {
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

                        String fail = null;
                        if (tapCandSh < detThresh) fail = "below_th";
                        else if (tapCandSh > 2.2f) fail = "too_hard";
                        else if (preWMed > 15f) fail = "pre_gyro";
                        else if (postWMax > 85f) fail = "post_gyro";
                        else if (minPreA < 0.88f) fail = "pre_drop";
                        else if (gdCross < 0.990f) fail = "posture";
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
                        lastDiag.reason = ok ? "ok" : fail;
                        lastDiag.seq++;

                        if (ok) {
                            hasLastTap = true;
                            lastTapNs = nowNs;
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

        float rawH = -(wx * grav[0] + wy * grav[1] + wz * grav[2]);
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
        final float[] gains = new float[] { 16f, 28f, 44f };
        float gainBase = gains[sensLevel];

        remX += rateToPx(filtH, dead, gainBase, dt);
        remY += rateToPx(filtV, dead, gainBase, dt);

        int dx = (int) remX;
        int dy = (int) remY;
        remX -= dx;
        remY -= dy;
        dx = clampInt(dx, -50, 50);
        dy = clampInt(dy, -50, 50);

        pushSent(dx, dy);
        out.dx = dx;
        out.dy = dy;
        return out;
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
