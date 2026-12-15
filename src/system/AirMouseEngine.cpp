#include "AirMouseEngine.h"
#include <Preferences.h>
#include <math.h>

namespace {

static constexpr const char* AIR_NVS_NS = "lela_remote";

static inline float dot3(const float a[3], const float b[3]) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

static inline void cross3(const float a[3], const float b[3], float out[3]) {
    out[0] = a[1] * b[2] - a[2] * b[1];
    out[1] = a[2] * b[0] - a[0] * b[2];
    out[2] = a[0] * b[1] - a[1] * b[0];
}

static inline float len3(const float v[3]) {
    return sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
}

static inline float clampf(float v, float lo, float hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

static inline float oneEuroAlpha(float cutoff, float dt) {
    const float tau = 1.0f / (2.0f * (float)M_PI * max(cutoff, 0.05f));
    return 1.0f / (1.0f + tau / dt);
}

} // namespace

float AirMouseEngine::OneEuro1D::filter(float x, float dt, float minCutoff, float beta, float dCutoff) {
    if (!init) {
        init = true;
        xPrev = x;
        dxPrev = 0.0f;
        return x;
    }
    const float dx = (x - xPrev) / dt;
    const float aD = oneEuroAlpha(dCutoff, dt);
    const float ed = aD * dx + (1.0f - aD) * dxPrev;
    dxPrev = ed;

    const float cutoff = minCutoff + beta * fabsf(ed);
    const float aX = oneEuroAlpha(cutoff, dt);
    const float out = aX * x + (1.0f - aX) * xPrev;
    xPrev = out;
    return out;
}

void AirMouseEngine::loadFromNvs() {
    Preferences p;
    if (p.begin(AIR_NVS_NS, true)) {
        m_sensLevel  = p.getUChar("airSens", 1);
        if (m_sensLevel > 2) m_sensLevel = 1;
        m_invertY    = p.getBool("airInvY", false);
        m_freeMode   = p.getBool("airFree", true);
        uint8_t tm   = p.getUChar("airTap", 0);
        if (tm > 2) tm = 0;
        m_tapMode    = (AirTapMode)tm;
        uint8_t hm   = p.getUChar("airHoriz", 0);
        if (hm > 1) hm = 0;
        m_horizMode  = (AirHorizMode)hm;
        uint8_t ts   = p.getUChar("airTapStr", 1);
        if (ts > 2) ts = 1;
        m_tapStrength = (AirTapStrength)ts;
        m_calibrated = p.getBool("airCal", false);
        m_rollCalibrated = p.getBool("arCal", false);

        const float bx  = p.getFloat("abx", 0.0f);
        const float by  = p.getFloat("aby", 0.0f);
        const float bz  = p.getFloat("abz", 0.0f);
        const float nf  = p.getFloat("anf", 0.6f);
        const float ys  = p.getFloat("ays", -1.0f);
        const float px  = p.getFloat("apx", 1.0f);
        const float py  = p.getFloat("apy", 0.0f);
        const float pz  = p.getFloat("apz", 0.0f);
        const float rx  = p.getFloat("arx", 0.0f);
        const float ry  = p.getFloat("ary", 1.0f);
        const float rz  = p.getFloat("arz", 0.0f);
        const bool  tc  = p.getBool("tapCal", false);
        const float tm2 = p.getFloat("tapMed", 0.0f);
        const float tt2 = p.getFloat("tapTh", 0.48f);
        const float tax = p.getFloat("tax", 1.0f);
        const float tay = p.getFloat("tay", 0.0f);
        const float taz = p.getFloat("taz", 0.0f);
        p.end();

        if (isfinite(bx) && isfinite(by) && isfinite(bz)) {
            m_bias[0] = bx; m_bias[1] = by; m_bias[2] = bz;
        }
        m_noiseFloor = isfinite(nf) ? clampf(nf, 0.25f, 3.0f) : 0.6f;
        m_yawSign = (isfinite(ys) && ys >= 0.0f) ? 1.0f : -1.0f;

        if (isfinite(px) && isfinite(py) && isfinite(pz)) {
            const float pv[3] = { px, py, pz };
            const float plen = len3(pv);
            if (plen > 0.5f) {
                m_pitchAxis[0] = px / plen;
                m_pitchAxis[1] = py / plen;
                m_pitchAxis[2] = pz / plen;
            }
        }
        if (isfinite(rx) && isfinite(ry) && isfinite(rz)) {
            const float rv[3] = { rx, ry, rz };
            const float rlen = len3(rv);
            if (rlen > 0.5f) {
                m_rollAxis[0] = rx / rlen;
                m_rollAxis[1] = ry / rlen;
                m_rollAxis[2] = rz / rlen;
            }
        }

        m_tapCalibrated = false;
        m_tapCalMed = (isfinite(tm2) && tm2 > 0.0f && tm2 < 5.0f) ? tm2 : 0.0f;
        m_tapCalThresh = isfinite(tt2) ? clampf(tt2, 0.20f, 1.30f) : 0.48f;
        if (tc && isfinite(tax) && isfinite(tay) && isfinite(taz)) {
            const float tv[3] = { tax, tay, taz };
            const float tlen = len3(tv);
            if (tlen >= 0.1f) {
                m_tapAxis[0] = tax / tlen;
                m_tapAxis[1] = tay / tlen;
                m_tapAxis[2] = taz / tlen;
                m_tapCalibrated = true;
            }
        }
        if (!m_tapCalibrated) {
            m_tapAxis[0] = 1.0f; m_tapAxis[1] = 0.0f; m_tapAxis[2] = 0.0f;
            m_tapCalMed = 0.0f;
            m_tapCalThresh = 0.48f;
        }
    }
}

void AirMouseEngine::saveToNvs() {
    Preferences p;
    if (p.begin(AIR_NVS_NS, false)) {
        p.putUChar("airSens", m_sensLevel);
        p.putBool("airInvY", m_invertY);
        p.putBool("airFree", m_freeMode);
        p.putUChar("airTap", (uint8_t)m_tapMode);
        p.putUChar("airHoriz", (uint8_t)m_horizMode);
        p.putUChar("airTapStr", (uint8_t)m_tapStrength);
        p.putBool("airCal", m_calibrated);
        p.putBool("arCal", m_rollCalibrated);
        p.putFloat("abx", m_bias[0]);
        p.putFloat("aby", m_bias[1]);
        p.putFloat("abz", m_bias[2]);
        p.putFloat("anf", m_noiseFloor);
        p.putFloat("ays", m_yawSign);
        p.putFloat("apx", m_pitchAxis[0]);
        p.putFloat("apy", m_pitchAxis[1]);
        p.putFloat("apz", m_pitchAxis[2]);
        p.putFloat("arx", m_rollAxis[0]);
        p.putFloat("ary", m_rollAxis[1]);
        p.putFloat("arz", m_rollAxis[2]);
        p.putBool("tapCal", m_tapCalibrated);
        p.putFloat("tapMed", m_tapCalMed);
        p.putFloat("tapTh", m_tapCalThresh);
        p.putFloat("tax", m_tapAxis[0]);
        p.putFloat("tay", m_tapAxis[1]);
        p.putFloat("taz", m_tapAxis[2]);
        p.end();
    }
}

void AirMouseEngine::setSensLevel(uint8_t lvl) {
    m_sensLevel = (lvl > 2) ? 1 : lvl;
    saveToNvs();
}

void AirMouseEngine::setInvertY(bool inv) {
    m_invertY = inv;
    saveToNvs();
}

void AirMouseEngine::setFreeMode(bool free) {
    m_freeMode = free;
    saveToNvs();
}

void AirMouseEngine::setTapMode(AirTapMode mode) {
    m_tapMode = mode;
    m_hasPendingTap = false;
    m_pendingTapUs = 0;
    saveToNvs();
}

void AirMouseEngine::setHorizMode(AirHorizMode mode) {
    m_horizMode = mode;
    m_euroX.reset();
    saveToNvs();
}

void AirMouseEngine::setTapStrength(AirTapStrength s) {
    m_tapStrength = s;
    saveToNvs();
}

float AirMouseEngine::getTapEffectiveThresh() const {
    static constexpr float DEFAULT_THRESH[3] = { 0.35f, 0.48f, 0.65f };
    static constexpr float CAL_MULT[3]       = { 0.78f, 1.00f, 1.28f };
    const uint8_t idx = ((uint8_t)m_tapStrength <= 2) ? (uint8_t)m_tapStrength : 1;
    if (!m_tapCalibrated) {
        return DEFAULT_THRESH[idx];
    }
    return clampf(m_tapCalThresh * CAL_MULT[idx], 0.22f, 1.30f);
}

void AirMouseEngine::getTapAxis(float out[3]) const {
    if (!out) return;
    out[0] = m_tapAxis[0];
    out[1] = m_tapAxis[1];
    out[2] = m_tapAxis[2];
}

void AirMouseEngine::applyTapCalibration(float med, float thresh, float ax, float ay, float az) {
    if (!isfinite(med) || !isfinite(thresh) || !isfinite(ax) || !isfinite(ay) || !isfinite(az)) return;
    m_tapCalMed    = clampf(med, 0.20f, 3.0f);
    m_tapCalThresh = clampf(thresh, 0.22f, 1.25f);
    const float v[3] = { ax, ay, az };
    const float n = len3(v);
    if (n >= 0.1f) {
        m_tapAxis[0] = ax / n;
        m_tapAxis[1] = ay / n;
        m_tapAxis[2] = az / n;
    } else {
        m_tapAxis[0] = 1.0f; m_tapAxis[1] = 0.0f; m_tapAxis[2] = 0.0f;
    }
    m_tapCalibrated = true;
    m_tapCalActive  = false;
    m_tapCalDone    = false;
    saveToNvs();
    Serial.printf("[AirMouse] Tap-Kalibrierung uebernommen: med=%.3fg thresh=%.3fg axis=(%.2f,%.2f,%.2f)\n",
                  m_tapCalMed, m_tapCalThresh, m_tapAxis[0], m_tapAxis[1], m_tapAxis[2]);
}

void AirMouseEngine::startTapCalibration() {
    m_tapCalActive  = true;
    m_tapCalDone    = false;
    m_tapCalCount   = 0;
    m_tapCandActive = false;
    m_hasPendingTap = false;
    m_hasLastTap    = false;
    for (int i = 0; i < 3; i++) {
        m_tapCalPeaks[i] = 0.0f;
        m_tapCalAxes[i][0] = m_tapCalAxes[i][1] = m_tapCalAxes[i][2] = 0.0f;
    }
}

void AirMouseEngine::cancelTapCalibration() {
    m_tapCalActive  = false;
    m_tapCalDone    = false;
    m_tapCalCount   = 0;
    m_tapCandActive = false;
}

void AirMouseEngine::resetTapCalibration() {
    m_tapCalActive  = false;
    m_tapCalDone    = false;
    m_tapCalCount   = 0;
    m_tapCalibrated = false;
    m_tapCalMed     = 0.0f;
    m_tapCalThresh  = 0.48f;
    m_tapAxis[0]    = 1.0f;
    m_tapAxis[1]    = 0.0f;
    m_tapAxis[2]    = 0.0f;
    m_tapCandActive = false;
    saveToNvs();
}

bool AirMouseEngine::consumeTapCalibDone() {
    if (!m_tapCalDone) return false;
    m_tapCalDone = false;
    return true;
}

void AirMouseEngine::resetStillGate() {
    m_stillN = 0;
    m_stillMs = 0.0f;
    for (int i = 0; i < 3; i++) {
        m_sumG[i] = 0.0f;
        m_sumSqG[i] = 0.0f;
        m_minG[i] = m_maxG[i] = 0.0f;
        m_minA[i] = m_maxA[i] = 0.0f;
    }
}

void AirMouseEngine::startCalibration() {
    m_calStage = AirCalibStage::StillBias;
    m_calProgress = 0;
    m_disturbed = false;
    m_yawAccum = 0.0f;
    m_rollAccum[0] = m_rollAccum[1] = m_rollAccum[2] = 0.0f;
    m_pitchAccum[0] = m_pitchAccum[1] = m_pitchAccum[2] = 0.0f;
    resetStillGate();
}

void AirMouseEngine::cancelCalibration() {
    m_calStage = AirCalibStage::Idle;
    m_calProgress = 0;
    m_disturbed = false;
}

void AirMouseEngine::finishBiasOnly() {
    if (m_calStage == AirCalibStage::PanRight || m_calStage == AirCalibStage::TiltUp) {
        m_calibrated = true;
        saveToNvs();
        m_calStage = AirCalibStage::Done;
        m_calProgress = 100;
    }
}

void AirMouseEngine::beginHold() {
    m_holdStartUs = micros();
    m_holdBlankActive = true;
    m_tapCandActive = false;
    m_hasPendingTap = false;
    m_tapPreFreeze = false;
    m_tapPreDx = 0;
    m_tapPreDy = 0;
    for (uint8_t i = 0; i < SENT_HIST_LEN; i++) m_sentHist[i] = { 0, 0 };
    m_remX = 0.0f;
    m_remY = 0.0f;
    m_euroX.reset();
    m_euroY.reset();
}

void AirMouseEngine::endHold() {
    m_holdBlankActive = false;
    m_tapCandActive = false;
    m_hasPendingTap = false;
    m_tapPreFreeze = false;
    m_tapPreDx = 0;
    m_tapPreDy = 0;
    for (uint8_t i = 0; i < SENT_HIST_LEN; i++) m_sentHist[i] = { 0, 0 };
    m_remX = 0.0f;
    m_remY = 0.0f;
}

void AirMouseEngine::freezeCursorMs(uint32_t ms) {
    const uint32_t target = micros() + ms * 1000UL;
    if (!m_freezeActive || (int32_t)(target - m_freezeUntilUs) > 0) {
        m_freezeUntilUs = target;
        m_freezeActive = true;
    }
    m_remX = 0.0f;
    m_remY = 0.0f;
}

bool AirMouseEngine::isFrozen(uint32_t nowUs) {
    if (!m_freezeActive) return false;
    if ((int32_t)(m_freezeUntilUs - nowUs) > 0) return true;
    m_freezeActive = false;
    return false;
}

AirMouseOut AirMouseEngine::update(float gx, float gy, float gz,
                                   float ax, float ay, float az,
                                   bool holding, uint32_t nowUs) {
    AirMouseOut out = { 0, 0, 0.0f, 0.0f, AirTapEvent::None };
    if (!isfinite(gx) || !isfinite(gy) || !isfinite(gz) ||
        !isfinite(ax) || !isfinite(ay) || !isfinite(az)) {
        return out;
    }

    float dt = (m_lastUs == 0) ? 0.01f : ((float)(nowUs - m_lastUs) * 1e-6f);
    m_lastUs = nowUs;
    dt = clampf(dt, 0.002f, 0.10f);

    const float g[3] = { gx, gy, gz };
    const float a[3] = { ax, ay, az };

    // 1) Geglaetteter Schwerkraftvektor (u_up)
    const float aMag = len3(a);
    if (!m_gravInit) {
        if (aMag > 0.25f) {
            m_grav[0] = a[0] / aMag;
            m_grav[1] = a[1] / aMag;
            m_grav[2] = a[2] / aMag;
            m_gravInit = true;
        }
    } else if (aMag > 0.72f && aMag < 1.32f) {
        const float au[3] = { a[0] / aMag, a[1] / aMag, a[2] / aMag };
        float blended[3] = {
            0.90f * m_grav[0] + 0.10f * au[0],
            0.90f * m_grav[1] + 0.10f * au[1],
            0.90f * m_grav[2] + 0.10f * au[2],
        };
        const float bLen = len3(blended);
        if (bLen > 0.25f) {
            m_grav[0] = blended[0] / bLen;
            m_grav[1] = blended[1] / bLen;
            m_grav[2] = blended[2] / bLen;
        }
    }

    // 2) Gefuehrter 3-Schritt-Kalibrierungsassistent
    if (m_calStage != AirCalibStage::Idle) {
        if (m_calStage == AirCalibStage::StillBias) {
            static constexpr float STILL_TARGET_MS = 1200.0f;
            if (m_stillN == 0) {
                for (int i = 0; i < 3; i++) {
                    m_minG[i] = m_maxG[i] = g[i];
                    m_minA[i] = m_maxA[i] = a[i];
                }
            }
            bool bad = false;
            for (int i = 0; i < 3; i++) {
                if (g[i] < m_minG[i]) m_minG[i] = g[i];
                if (g[i] > m_maxG[i]) m_maxG[i] = g[i];
                if (a[i] < m_minA[i]) m_minA[i] = a[i];
                if (a[i] > m_maxA[i]) m_maxA[i] = a[i];
                if ((m_maxG[i] - m_minG[i]) > 4.5f || (m_maxA[i] - m_minA[i]) > 0.12f) {
                    bad = true;
                }
                m_sumG[i]   += g[i];
                m_sumSqG[i] += g[i] * g[i];
            }
            if (bad) {
                m_disturbed = true;
                resetStillGate();
                m_calProgress = 0;
                return out;
            }
            m_stillN++;
            m_stillMs += dt * 1000.0f;
            m_calProgress = (uint8_t)clampf((m_stillMs / STILL_TARGET_MS) * 100.0f, 0.0f, 100.0f);
            if (m_stillMs >= STILL_TARGET_MS && m_stillN >= 40) {
                float varSum = 0.0f;
                for (int i = 0; i < 3; i++) {
                    const float mean = m_sumG[i] / (float)m_stillN;
                    const float var = max(0.0f, (m_sumSqG[i] / (float)m_stillN) - mean * mean);
                    m_bias[i] = mean;
                    varSum += var;
                }
                m_noiseFloor = clampf(sqrtf(varSum) * 0.58f, 0.25f, 3.0f);
                m_disturbed = false;
                m_yawAccum = 0.0f;
                m_calProgress = 0;
                m_calStage = AirCalibStage::PanRight;
                Serial.printf("[AirMouse] Nullpunkt kalibriert (%u Samples): bias=(%.2f, %.2f, %.2f), noise=%.2f deg/s\n",
                              (unsigned)m_stillN, m_bias[0], m_bias[1], m_bias[2], m_noiseFloor);
            }
        } else if (m_calStage == AirCalibStage::PanRight) {
            const float w[3] = { g[0] - m_bias[0], g[1] - m_bias[1], g[2] - m_bias[2] };
            if (m_horizMode == AirHorizMode::Yaw) {
                const float wYaw = dot3(w, m_grav);
                if (fabsf(wYaw) > 8.0f) {
                    m_yawAccum += wYaw * dt;
                }
                m_calProgress = (uint8_t)clampf(fabsf(m_yawAccum) / 15.0f * 100.0f, 0.0f, 100.0f);
                if (fabsf(m_yawAccum) >= 15.0f) {
                    m_yawSign = (m_yawAccum >= 0.0f) ? 1.0f : -1.0f;
                    m_pitchAccum[0] = m_pitchAccum[1] = m_pitchAccum[2] = 0.0f;
                    m_calProgress = 0;
                    m_calStage = AirCalibStage::TiltUp;
                    Serial.printf("[AirMouse] Yaw-Vorzeichen erkannt: %.0f\n", m_yawSign);
                }
            } else {
                const float proj = dot3(w, m_grav);
                const float wPerp[3] = {
                    w[0] - proj * m_grav[0],
                    w[1] - proj * m_grav[1],
                    w[2] - proj * m_grav[2],
                };
                if (len3(wPerp) > 8.0f) {
                    m_rollAccum[0] += wPerp[0] * dt;
                    m_rollAccum[1] += wPerp[1] * dt;
                    m_rollAccum[2] += wPerp[2] * dt;
                }
                const float rAcc = len3(m_rollAccum);
                m_calProgress = (uint8_t)clampf(rAcc / 12.0f * 100.0f, 0.0f, 100.0f);
                if (rAcc >= 12.0f) {
                    m_rollAxis[0] = m_rollAccum[0] / rAcc;
                    m_rollAxis[1] = m_rollAccum[1] / rAcc;
                    m_rollAxis[2] = m_rollAccum[2] / rAcc;
                    m_rollCalibrated = true;
                    m_pitchAccum[0] = m_pitchAccum[1] = m_pitchAccum[2] = 0.0f;
                    m_calProgress = 0;
                    m_calStage = AirCalibStage::TiltUp;
                    Serial.printf("[AirMouse] Roll-Achse kalibriert: (%.3f, %.3f, %.3f)\n",
                                  m_rollAxis[0], m_rollAxis[1], m_rollAxis[2]);
                }
            }
        } else if (m_calStage == AirCalibStage::TiltUp) {
            const float w[3] = { g[0] - m_bias[0], g[1] - m_bias[1], g[2] - m_bias[2] };
            const float proj = dot3(w, m_grav);
            const float wPerp[3] = {
                w[0] - proj * m_grav[0],
                w[1] - proj * m_grav[1],
                w[2] - proj * m_grav[2],
            };
            if (len3(wPerp) > 8.0f) {
                m_pitchAccum[0] += wPerp[0] * dt;
                m_pitchAccum[1] += wPerp[1] * dt;
                m_pitchAccum[2] += wPerp[2] * dt;
            }
            const float accMag = len3(m_pitchAccum);
            m_calProgress = (uint8_t)clampf(accMag / 12.0f * 100.0f, 0.0f, 100.0f);
            if (accMag >= 12.0f) {
                m_pitchAxis[0] = m_pitchAccum[0] / accMag;
                m_pitchAxis[1] = m_pitchAccum[1] / accMag;
                m_pitchAxis[2] = m_pitchAccum[2] / accMag;
                m_calibrated = true;
                saveToNvs();
                m_calProgress = 100;
                m_calStage = AirCalibStage::Done;
                Serial.printf("[AirMouse] 3D-Pitch-Achse kalibriert: (%.3f, %.3f, %.3f)\n",
                              m_pitchAxis[0], m_pitchAxis[1], m_pitchAxis[2]);
            }
        }
        m_zuptPrevAcc[0] = a[0]; m_zuptPrevAcc[1] = a[1]; m_zuptPrevAcc[2] = a[2];
        m_zuptAccInit = true;
        return out;
    }

    // 3) Unbiased Gyro
    const float w[3] = { g[0] - m_bias[0], g[1] - m_bias[1], g[2] - m_bias[2] };

    // 4) Kontinuierliche Online-ZUPT-Driftkompensation (Zero-Velocity Update)
    float da = 0.0f;
    if (m_zuptAccInit) {
        const float d[3] = { a[0] - m_zuptPrevAcc[0], a[1] - m_zuptPrevAcc[1], a[2] - m_zuptPrevAcc[2] };
        da = len3(d);
    }
    m_zuptPrevAcc[0] = a[0]; m_zuptPrevAcc[1] = a[1]; m_zuptPrevAcc[2] = a[2];
    m_zuptAccInit = true;

    const float wMag = len3(w);

    // 4b) V2 Rueckseiten-Klopf-Detektor (85-ms Kontextfenster + Pre-Gyro/Drop/Posture/Pickup-Gates)
    if (!m_tapLpInit) {
        m_tapLp[0] = a[0]; m_tapLp[1] = a[1]; m_tapLp[2] = a[2];
        m_tapLpInit = true;
    }
    const float hp[3] = { a[0] - m_tapLp[0], a[1] - m_tapLp[1], a[2] - m_tapLp[2] };
    const float lpAlpha = clampf(dt / (0.0355f + dt), 0.10f, 0.45f);
    m_tapLp[0] += lpAlpha * hp[0];
    m_tapLp[1] += lpAlpha * hp[1];
    m_tapLp[2] += lpAlpha * hp[2];
    const float shock = len3(hp);

    TapSample& slot = m_tapRing[m_tapRingHead];
    slot.am      = aMag;
    slot.wm      = wMag;
    slot.sh      = shock;
    slot.hp[0]   = hp[0];
    slot.hp[1]   = hp[1];
    slot.hp[2]   = hp[2];
    slot.grav[0] = m_grav[0];
    slot.grav[1] = m_grav[1];
    slot.grav[2] = m_grav[2];
    m_tapRingHead = (uint8_t)((m_tapRingHead + 1) % TAP_RING_LEN);
    if (m_tapRingCount < TAP_RING_LEN) m_tapRingCount++;

    if (m_hasLastTap && (uint32_t)(nowUs - m_lastTapUs) >= 160000UL) {
        m_hasLastTap = false;
    }
    if (m_hasPendingTap && (uint32_t)(nowUs - m_pendingTapUs) > 580000UL) {
        m_hasPendingTap = false;
    }

    bool tapRewindNow = false;
    const bool tapWatch = (holding && m_tapMode != AirTapMode::Off) || m_tapCalActive;
    if (!tapWatch) {
        m_tapCandActive = false;
        m_hasPendingTap = false;
        m_tapPreFreeze  = false;
    } else {
        const float detThresh = m_tapCalActive ? 0.28f : getTapEffectiveThresh();
        const float obsThresh = min(0.24f, detThresh);
        auto capturePreTapRewind = [&]() {
            int sx = 0, sy = 0;
            for (int k = 1; k <= 4; k++) {
                const int idx = ((int)m_sentHistHead + (int)SENT_HIST_LEN - k) % (int)SENT_HIST_LEN;
                sx += m_sentHist[idx].dx;
                sy += m_sentHist[idx].dy;
            }
            if (sx > 45) sx = 45; else if (sx < -45) sx = -45;
            if (sy > 45) sy = 45; else if (sy < -45) sy = -45;
            m_tapPreDx = sx;
            m_tapPreDy = sy;
            for (uint8_t k = 0; k < SENT_HIST_LEN; k++) m_sentHist[k] = { 0, 0 };
        };

        if (!m_tapCandActive) {
            if (!m_hasLastTap && shock > obsThresh && m_tapRingCount >= 24) {
                m_tapCandActive = true;
                m_tapCandAge    = 0;
                m_tapCandSh     = shock;
                m_tapCandHp[0]  = hp[0];
                m_tapCandHp[1]  = hp[1];
                m_tapCandHp[2]  = hp[2];
                if (shock > detThresh) {
                    m_tapPreFreeze = true;
                    capturePreTapRewind();
                } else {
                    m_tapPreFreeze = false;
                    m_tapPreDx = 0;
                    m_tapPreDy = 0;
                }
            }
        } else {
            m_tapCandAge++;
            if (m_tapCandAge <= 4 && shock > m_tapCandSh) {
                m_tapCandSh    = shock;
                m_tapCandHp[0] = hp[0];
                m_tapCandHp[1] = hp[1];
                m_tapCandHp[2] = hp[2];
                m_tapCandAge   = 0;
            }
            if (!m_tapPreFreeze && m_tapCandSh > detThresh) {
                m_tapPreFreeze = true;
                capturePreTapRewind();
            }
            if (m_tapCandAge >= 8) {
                if (m_tapRingCount >= 32) {
                    auto ringAt = [&](int back) -> const TapSample& {
                        const int idx = ((int)m_tapRingHead + (int)TAP_RING_LEN - 1 - back) % (int)TAP_RING_LEN;
                        return m_tapRing[idx];
                    };

                    const int age = (int)m_tapCandAge;
                    float preW[16];
                    int   preWN = 0;
                    float preShMax = 0.0f;
                    for (int back = age + 7; back <= age + 22 && preWN < 16; back++) {
                        const TapSample& s = ringAt(back);
                        preW[preWN++] = s.wm;
                        if (s.sh > preShMax) preShMax = s.sh;
                    }
                    for (int i = 1; i < preWN; i++) {
                        const float v = preW[i];
                        int j = i - 1;
                        while (j >= 0 && preW[j] > v) {
                            preW[j + 1] = preW[j];
                            j--;
                        }
                        preW[j + 1] = v;
                    }
                    const float preWMed = (preWN > 0) ? preW[preWN / 2] : 0.0f;

                    float minPreA = 9.9f;
                    for (int back = age + 2; back <= age + 22; back++) {
                        const float amVal = ringAt(back).am;
                        if (amVal < minPreA) minPreA = amVal;
                    }

                    float postWMax = 0.0f;
                    for (int back = 0; back <= age - 2; back++) {
                        const float wmVal = ringAt(back).wm;
                        if (wmVal > postWMax) postWMax = wmVal;
                    }

                    const float gdCross = dot3(ringAt(age + 18).grav, ringAt(0).grav);

                    float hpN[3] = { 1.0f, 0.0f, 0.0f };
                    const float hpLen = len3(m_tapCandHp);
                    if (hpLen > 1e-4f) {
                        hpN[0] = m_tapCandHp[0] / hpLen;
                        hpN[1] = m_tapCandHp[1] / hpLen;
                        hpN[2] = m_tapCandHp[2] / hpLen;
                    }
                    const float axisDot = m_tapCalibrated ? fabsf(dot3(hpN, m_tapAxis)) : 1.0f;

                    const char* failReason = nullptr;
                    if (m_tapCandSh < detThresh)                                       failReason = "below_th";
                    else if (m_tapCandSh > 2.2f)                                       failReason = "too_hard";
                    else if (preWMed > 65.0f)                                          failReason = "pre_gyro";
                    else if (postWMax > 195.0f)                                        failReason = "post_gyro";
                    else if (minPreA < 0.85f)                                          failReason = "pre_drop";
                    else if (gdCross < 0.980f)                                         failReason = "posture";
                    else if (preShMax > m_tapCandSh * 0.45f && preShMax > 0.30f)       failReason = "recoil";
                    else if (preWMed < 2.5f && postWMax > 80.0f)                       failReason = "pickup";
                    else if (!m_tapCalActive && m_tapCalibrated && axisDot < 0.45f)    failReason = "axis";

                    const bool ok = (failReason == nullptr);
                    m_lastTapDiag.peakSh   = m_tapCandSh;
                    m_lastTapDiag.preWMed  = preWMed;
                    m_lastTapDiag.postWMax = postWMax;
                    m_lastTapDiag.minPreA  = minPreA;
                    m_lastTapDiag.gdCross  = gdCross;
                    m_lastTapDiag.axisDot  = axisDot;
                    m_lastTapDiag.hpN[0]   = hpN[0];
                    m_lastTapDiag.hpN[1]   = hpN[1];
                    m_lastTapDiag.hpN[2]   = hpN[2];
                    m_lastTapDiag.passed   = ok;
                    snprintf(m_lastTapDiag.reason, sizeof(m_lastTapDiag.reason), "%s", ok ? "ok" : failReason);
                    m_lastTapDiag.tsMs     = millis();
                    m_lastTapDiag.seq++;

                    if (ok) {
                        m_hasLastTap = true;
                        m_lastTapUs  = nowUs;
                        if (m_tapCalActive) {
                            if (m_tapCalCount < 3) {
                                m_tapCalPeaks[m_tapCalCount]   = m_tapCandSh;
                                m_tapCalAxes[m_tapCalCount][0] = hpN[0];
                                m_tapCalAxes[m_tapCalCount][1] = hpN[1];
                                m_tapCalAxes[m_tapCalCount][2] = hpN[2];
                                m_tapCalCount++;
                            }
                            if (m_tapCalCount >= 3) {
                                float p[3] = { m_tapCalPeaks[0], m_tapCalPeaks[1], m_tapCalPeaks[2] };
                                if (p[0] > p[1]) { float t = p[0]; p[0] = p[1]; p[1] = t; }
                                if (p[1] > p[2]) { float t = p[1]; p[1] = p[2]; p[2] = t; }
                                if (p[0] > p[1]) { float t = p[0]; p[0] = p[1]; p[1] = t; }
                                m_tapCalMed    = p[1];
                                m_tapCalThresh = clampf(0.55f * m_tapCalMed, 0.25f, 1.10f);

                                float sumAx[3] = { m_tapCalAxes[0][0], m_tapCalAxes[0][1], m_tapCalAxes[0][2] };
                                for (int k = 1; k < 3; k++) {
                                    const float sgn = (dot3(m_tapCalAxes[k], sumAx) < 0.0f) ? -1.0f : 1.0f;
                                    sumAx[0] += sgn * m_tapCalAxes[k][0];
                                    sumAx[1] += sgn * m_tapCalAxes[k][1];
                                    sumAx[2] += sgn * m_tapCalAxes[k][2];
                                }
                                const float sLen = len3(sumAx);
                                if (sLen > 0.1f) {
                                    m_tapAxis[0] = sumAx[0] / sLen;
                                    m_tapAxis[1] = sumAx[1] / sLen;
                                    m_tapAxis[2] = sumAx[2] / sLen;
                                } else {
                                    m_tapAxis[0] = 1.0f; m_tapAxis[1] = 0.0f; m_tapAxis[2] = 0.0f;
                                }
                                m_tapCalibrated = true;
                                m_tapCalActive  = false;
                                m_tapCalDone    = true;
                                saveToNvs();
                                Serial.printf("[AirMouse] Tap kalibriert: med=%.3fg thresh=%.3fg axis=(%.2f,%.2f,%.2f)\n",
                                              m_tapCalMed, m_tapCalThresh, m_tapAxis[0], m_tapAxis[1], m_tapAxis[2]);
                            }
                        } else {
                            tapRewindNow = m_tapPreFreeze;
                            freezeCursorMs(170);
                            m_remX = 0.0f;
                            m_remY = 0.0f;
                            m_euroX.reset();
                            m_euroY.reset();
                            if (m_tapMode == AirTapMode::SingleTap) {
                                out.tapEvent = AirTapEvent::LeftClick;
                            } else {
                                if (m_hasPendingTap) {
                                    const uint32_t gapUs = (uint32_t)(nowUs - m_pendingTapUs);
                                    if (gapUs >= 140000UL && gapUs <= 560000UL) {
                                        m_hasPendingTap = false;
                                        out.tapEvent = AirTapEvent::LeftClick;
                                    } else {
                                        m_pendingTapUs = nowUs;
                                    }
                                } else {
                                    m_hasPendingTap = true;
                                    m_pendingTapUs  = nowUs;
                                }
                            }
                        }
                    }
                }
                m_tapCandActive = false;
                m_tapPreFreeze  = false;
            }
        }
    }

    const float stillThresh = max(1.2f, 3.0f * m_noiseFloor);
    if (wMag < stillThresh && da < 0.025f) {
        m_zuptStillMs += dt * 1000.0f;
        if (m_zuptStillMs >= 400.0f) {
            m_bias[0] += 0.015f * w[0];
            m_bias[1] += 0.015f * w[1];
            m_bias[2] += 0.015f * w[2];
        }
    } else {
        m_zuptStillMs = 0.0f;
    }

    // 5) Schwerkraft-ausgerichtete 3D-Weltprojektion
    const float pDotG = dot3(m_pitchAxis, m_grav);
    float r[3] = {
        m_pitchAxis[0] - pDotG * m_grav[0],
        m_pitchAxis[1] - pDotG * m_grav[1],
        m_pitchAxis[2] - pDotG * m_grav[2],
    };
    const float rLen = len3(r);
    float uPitch[3];
    if (rLen > 0.2f) {
        uPitch[0] = r[0] / rLen;
        uPitch[1] = r[1] / rLen;
        uPitch[2] = r[2] / rLen;
    } else {
        uPitch[0] = m_pitchAxis[0];
        uPitch[1] = m_pitchAxis[1];
        uPitch[2] = m_pitchAxis[2];
    }

    float rawH = 0.0f;
    if (m_horizMode == AirHorizMode::Yaw) {
        rawH = m_yawSign * dot3(w, m_grav);
    } else {
        float uRoll[3] = { 0.0f, 0.0f, 0.0f };
        if (m_rollCalibrated) {
            const float rDotG = dot3(m_rollAxis, m_grav);
            float rr[3] = {
                m_rollAxis[0] - rDotG * m_grav[0],
                m_rollAxis[1] - rDotG * m_grav[1],
                m_rollAxis[2] - rDotG * m_grav[2],
            };
            const float rrLen = len3(rr);
            if (rrLen > 0.2f) {
                uRoll[0] = rr[0] / rrLen;
                uRoll[1] = rr[1] / rrLen;
                uRoll[2] = rr[2] / rrLen;
            } else {
                uRoll[0] = m_rollAxis[0];
                uRoll[1] = m_rollAxis[1];
                uRoll[2] = m_rollAxis[2];
            }
        } else {
            cross3(m_grav, uPitch, uRoll);
            const float crLen = len3(uRoll);
            if (crLen > 0.2f) {
                uRoll[0] /= crLen; uRoll[1] /= crLen; uRoll[2] /= crLen;
            }
        }
        rawH = dot3(w, uRoll);
    }

    float rawV = -dot3(w, uPitch);
    if (m_invertY) rawV = -rawV;

    // 6) Adaptiver 1-Euro-Filter gegen Handtremor bei Erhalt schneller Reaktionen
    const float filtH = m_euroX.filter(rawH, dt, 2.0f, 0.06f, 1.0f);
    const float filtV = m_euroY.filter(rawV, dt, 2.0f, 0.06f, 1.0f);

    out.normX = clampf(filtH / 60.0f, -1.0f, 1.0f);
    out.normY = clampf(filtV / 60.0f, -1.0f, 1.0f);

    // 7) Klick-Blanking (Touch-Freeze + Halten-Start + Pre-Freeze/Rewind) + Praezisionskurve
    auto pushSentHist = [&](int16_t sx, int16_t sy) {
        m_sentHist[m_sentHistHead] = { sx, sy };
        m_sentHistHead = (uint8_t)((m_sentHistHead + 1) % SENT_HIST_LEN);
    };

    if (m_holdBlankActive && (uint32_t)(nowUs - m_holdStartUs) >= 55000UL) {
        m_holdBlankActive = false;
    }
    if (tapRewindNow) {
        out.dx = -m_tapPreDx;
        out.dy = -m_tapPreDy;
        m_tapPreDx = 0;
        m_tapPreDy = 0;
        pushSentHist(0, 0);
        return out;
    }
    if (m_tapPreFreeze || !holding || isFrozen(nowUs) || (!m_freeMode && m_holdBlankActive)) {
        if (m_tapPreFreeze) {
            m_remX = 0.0f;
            m_remY = 0.0f;
        }
        pushSentHist(0, 0);
        return out;
    }

    const float dead = clampf(m_noiseFloor * 2.5f, 0.7f, 2.5f);
    static constexpr float BASE_GAIN[3] = { 12.0f, 22.0f, 36.0f };
    const float baseGain = BASE_GAIN[m_sensLevel % 3];

    auto rateToPx = [dead, baseGain, dt](float rate) -> float {
        const float aRate = fabsf(rate);
        if (aRate <= dead) return 0.0f;
        const float e = aRate - dead;
        float gain = baseGain;
        if (e < 8.0f) {
            gain *= (0.35f + 0.65f * (e / 8.0f));
        } else if (e > 20.0f) {
            gain *= (1.0f + min(1.3f, (e - 20.0f) * 0.018f));
        }
        return copysignf(e * dt * gain, rate);
    };

    m_remX += rateToPx(filtH);
    m_remY += rateToPx(filtV);

    int dx = (int)m_remX;
    int dy = (int)m_remY;
    m_remX -= (float)dx;
    m_remY -= (float)dy;

    if (dx > 50) dx = 50; else if (dx < -50) dx = -50;
    if (dy > 50) dy = 50; else if (dy < -50) dy = -50;

    pushSentHist((int16_t)dx, (int16_t)dy);
    out.dx = dx;
    out.dy = dy;
    return out;
}
