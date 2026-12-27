#pragma once
// ==============================================================================
// GameImuCal - Dedizierte NVS-IMU-Kalibrierung fuer Lela Spiele (entkoppelt
//              von AirMouse "lela_remote")
// ==============================================================================

#include "DisplayOrientation.h"
#include <M5Unified.h>
#include <Preferences.h>
#include <math.h>
#include <stdint.h>

namespace GameImuCal {

static constexpr const char* kNvsNs = "game_imu";

// Tab5 M5.Display.setRotation(1) Querformat: +X runter, +Y links, +Z ins Display -> -Y ist Rechts-Lenkachse
static constexpr float kSteerAxis[3] = { 0.0f, -1.0f, 0.0f };
// Ergonomische Default-Haltung (~45 Grad zum Nutzer geneigt, perfekt waagerecht in Y=0)
static constexpr float kDefaultG0[3] = { -0.70710678f, 0.0f, -0.70710678f };

static inline void normalize3(float v[3]) {
    const float n = sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    if (isfinite(n) && n > 1e-4f) {
        v[0] /= n;
        v[1] /= n;
        v[2] /= n;
    } else {
        v[0] = kDefaultG0[0];
        v[1] = kDefaultG0[1];
        v[2] = kDefaultG0[2];
    }
}

static inline void load(float outG0[3], bool& outSaved) {
    outG0[0] = kDefaultG0[0];
    outG0[1] = kDefaultG0[1];
    outG0[2] = kDefaultG0[2];
    outSaved = false;

    Preferences p;
    if (p.begin(kNvsNs, true)) {
        if (p.getBool("valid", false)) {
            const float gx = p.getFloat("g0x", kDefaultG0[0]);
            const float gy = p.getFloat("g0y", kDefaultG0[1]);
            const float gz = p.getFloat("g0z", kDefaultG0[2]);
            const float n  = sqrtf(gx * gx + gy * gy + gz * gz);
            if (isfinite(n) && n > 0.4f) {
                outG0[0] = gx / n;
                outG0[1] = gy / n;
                outG0[2] = gz / n;
                outSaved = true;
            }
        }
        p.end();
    }
}

static inline bool save(const float g0In[3]) {
    float g[3] = { g0In[0], g0In[1], g0In[2] };
    normalize3(g);
    Preferences p;
    if (!p.begin(kNvsNs, false)) return false;
    p.putFloat("g0x", g[0]);
    p.putFloat("g0y", g[1]);
    p.putFloat("g0z", g[2]);
    p.putBool("valid", true);
    p.end();
    return true;
}

static inline void reset() {
    Preferences p;
    if (p.begin(kNvsNs, false)) {
        p.putBool("valid", false);
        p.end();
    }
}

static inline bool sampleAverageG(float outG[3], int samples = 20, int delayMs = 4) {
    if (!M5.Imu.isEnabled() || samples <= 0) return false;
    float sx = 0.0f, sy = 0.0f, sz = 0.0f;
    int cnt = 0;
    for (int i = 0; i < samples; i++) {
        float ax = 0, ay = 0, az = 0;
        M5.Imu.update();
        M5.Imu.getAccelData(&ax, &ay, &az);
        DisplayOrientation_ImuToScreen(&ax, &ay);
        const float gl = sqrtf(ax * ax + ay * ay + az * az);
        if (isfinite(gl) && gl > 0.35f) {
            sx += ax / gl;
            sy += ay / gl;
            sz += az / gl;
            cnt++;
        }
        if (delayMs > 0 && i + 1 < samples) delay((uint32_t)delayMs);
    }
    if (cnt <= 0) return false;
    outG[0] = sx / (float)cnt;
    outG[1] = sy / (float)cnt;
    outG[2] = sz / (float)cnt;
    normalize3(outG);
    return true;
}

static inline void buildBasis(const float g0[3], float outUBack[3]) {
    // uBack = normalize(cross(kSteerAxis, g0)) -> Vor-/Rueck-Neigung fuer Drift/Bremse
    float fx = kSteerAxis[1] * g0[2] - kSteerAxis[2] * g0[1];
    float fy = kSteerAxis[2] * g0[0] - kSteerAxis[0] * g0[2];
    float fz = kSteerAxis[0] * g0[1] - kSteerAxis[1] * g0[0];
    const float fl = sqrtf(fx * fx + fy * fy + fz * fz);
    if (isfinite(fl) && fl > 0.15f) {
        outUBack[0] = fx / fl;
        outUBack[1] = fy / fl;
        outUBack[2] = fz / fl;
    } else {
        outUBack[0] = 0.70710678f;
        outUBack[1] = 0.0f;
        outUBack[2] = -0.70710678f;
    }
}

static inline void evalTilt(float ax, float ay, float az,
                            const float g0[3], const float uBack[3],
                            float& outSteer, float& outPitchBack) {
    outSteer = 0.0f;
    outPitchBack = 0.0f;
    const float gl = sqrtf(ax * ax + ay * ay + az * az);
    if (!isfinite(gl) || gl <= 0.4f) return;

    const float gn[3] = { ax / gl, ay / gl, az / gl };
    const float rollNow = gn[0] * kSteerAxis[0] + gn[1] * kSteerAxis[1] + gn[2] * kSteerAxis[2];
    const float roll0   = g0[0] * kSteerAxis[0] + g0[1] * kSteerAxis[1] + g0[2] * kSteerAxis[2];
    const float dRoll   = rollNow - roll0;
    if (fabsf(dRoll) > 0.055f) {
        float s = (dRoll - (dRoll > 0.0f ? 0.055f : -0.055f)) / 0.34f;
        if (s > 1.0f) s = 1.0f;
        else if (s < -1.0f) s = -1.0f;
        outSteer = s;
    }
    outPitchBack = gn[0] * uBack[0] + gn[1] * uBack[1] + gn[2] * uBack[2];
}

} // namespace GameImuCal
