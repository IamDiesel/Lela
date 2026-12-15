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
    m_remX = 0.0f;
    m_remY = 0.0f;
    m_euroX.reset();
    m_euroY.reset();
}

void AirMouseEngine::endHold() {
    m_holdBlankActive = false;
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
    } else if (aMag > 0.5f && aMag < 1.6f) {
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

    // Ringpuffer fuer Lagewechsel-Check (ca. 250 ms Rueckblick bei 100 Hz)
    m_gravHist[m_gravHistIdx][0] = m_grav[0];
    m_gravHist[m_gravHistIdx][1] = m_grav[1];
    m_gravHist[m_gravHistIdx][2] = m_grav[2];
    m_gravHistIdx = (uint8_t)((m_gravHistIdx + 1) % 25);
    if (m_gravHistIdx == 0) m_gravHistFilled = true;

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
        m_prevAcc[0] = a[0]; m_prevAcc[1] = a[1]; m_prevAcc[2] = a[2];
        m_prevAccInit = true;
        return out;
    }

    // 3) Unbiased Gyro
    const float w[3] = { g[0] - m_bias[0], g[1] - m_bias[1], g[2] - m_bias[2] };

    // 4) Kontinuierliche Online-ZUPT-Driftkompensation (Zero-Velocity Update)
    float da = 0.0f;
    if (m_prevAccInit) {
        const float d[3] = { a[0] - m_prevAcc[0], a[1] - m_prevAcc[1], a[2] - m_prevAcc[2] };
        da = len3(d);
    }
    m_prevAcc[0] = a[0]; m_prevAcc[1] = a[1]; m_prevAcc[2] = a[2];
    m_prevAccInit = true;

    const float wMag = len3(w);

    // 4b) Pixel-aehnliche Rueckseiten-Klopf-Erkennung (100 Hz High-Pass + Staerke + Hinlege-Veto)
    if (!m_tapLpInit) {
        m_tapLp[0] = a[0]; m_tapLp[1] = a[1]; m_tapLp[2] = a[2];
        m_tapLpInit = true;
    } else {
        const float hp[3] = { a[0] - m_tapLp[0], a[1] - m_tapLp[1], a[2] - m_tapLp[2] };
        const float shock = len3(hp);
        m_tapLp[0] = 0.78f * m_tapLp[0] + 0.22f * a[0];
        m_tapLp[1] = 0.78f * m_tapLp[1] + 0.22f * a[1];
        m_tapLp[2] = 0.78f * m_tapLp[2] + 0.22f * a[2];

        if (m_hasLastTap && (nowUs - m_lastTapUs) >= 120000UL) {
            m_hasLastTap = false;
        }
        if (m_hasPendingTap && (nowUs - m_pendingTapUs) > 480000UL) {
            m_hasPendingTap = false;
        }

        if (m_tapMode != AirTapMode::Off && !m_hasLastTap) {
            static constexpr float TAP_THRESH[3] = { 0.24f, 0.38f, 0.58f };
            const float tapThresh = TAP_THRESH[(uint8_t)m_tapStrength % 3];
            const float gravDot = m_gravHistFilled ? dot3(m_grav, m_gravHist[m_gravHistIdx]) : 1.0f;
            const bool postureShifted = (gravDot < 0.985f); // > ~10 Grad Lagewechsel (Hinlegen/Aufheben)

            if (shock > tapThresh && shock < 2.0f && wMag < 60.0f && !postureShifted) {
                m_lastTapUs = nowUs;
                m_hasLastTap = true;
                freezeCursorMs(180);
                if (m_tapMode == AirTapMode::SingleTap) {
                    out.tapEvent = AirTapEvent::LeftClick;
                } else {
                    if (m_hasPendingTap && (nowUs - m_pendingTapUs) <= 480000UL) {
                        m_hasPendingTap = false;
                        out.tapEvent = AirTapEvent::LeftClick;
                    } else {
                        m_pendingTapUs = nowUs;
                        m_hasPendingTap = true;
                    }
                }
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

    // 7) Klick-Blanking (Touch-Freeze + Halten-Start) + Praezisionskurve
    if (m_holdBlankActive && (nowUs - m_holdStartUs) >= 55000UL) {
        m_holdBlankActive = false;
    }
    if (!holding || isFrozen(nowUs) || (!m_freeMode && m_holdBlankActive)) {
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

    out.dx = dx;
    out.dy = dy;
    return out;
}
