#include "LelaHostAudio.h"
#include <chrono>
#include <math.h>
#include <mutex>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <vector>

namespace LelaHostAudio {

static constexpr uint32_t kRate = 22050;

enum class SfxId : uint8_t {
    Click = 0, Jump, Meow, Salmon, KibbleSnooty, Milk, Splash, Purr,
    Hurt, LevelClear, Victory, Hiss, DuckQuack, DryOff, Stomp, WormCatch,
    RopeGrab, Snuggles, Countdown, Go, Hop, Boost, SpinOut, Lap, Glider,
    EngineBlow, CdRed, CdYellow, Cheer, Boo, Applause,
    Backfire, ShiftPop, Bov, NosHit, HomingLaunch, HomingWarn, HomingTrack, Count
};

struct Clip {
    int16_t* data = nullptr;
    size_t   len  = 0;
};

static std::mutex s_mtx;
static Clip       s_bgm;
static Clip       s_sfx[(size_t)SfxId::Count];
static bool       s_inited  = false;
static bool       s_enabled = true;

// Active playback voices
static bool           s_bgmOn       = false;
static double         s_bgmPosF     = 0.0;
static const int16_t* s_bgmCustPcm  = nullptr;
static size_t         s_bgmCustLen  = 0;
static uint32_t       s_bgmCustRate = kRate;
static float          s_bgmCurTempo = 1.0f;
static float          s_bgmTgtTempo = 1.0f;
static float          s_bgmDuckMul  = 1.0f;
static size_t         s_bgmDuckRem  = 0;

static const int16_t* s_sfxPtr = nullptr;
static size_t         s_sfxLen = 0;
static size_t         s_sfxPos = 0;

// Geraeusche der Mitspieler, siehe playOther()
struct OtherSfx {
    const int16_t* pcm  = nullptr;
    size_t         len  = 0;
    size_t         pos  = 0;
    float          gain = 0.0f;
};
static OtherSfx s_others[4];

static const int16_t* s_wavPtr = nullptr;
static size_t         s_wavLen = 0;
static double         s_wavPos = 0.0;
static double         s_wavStep = 1.0;
static bool           s_wavLoop = false;
static float          s_wavGain = 1.0f;     // siehe levelGain()
static float          s_fxShare = 1.0f;     // mehrere Geraeusche zugleich: zusammen kaum lauter als eines

static float  s_toneFreq = 0.0f;
static size_t s_toneRem  = 0;
static float  s_tonePh   = 0.0f;

// Continuous 4-Band Multi-RPM sample-based combustion engine synth (4 karts x 4 RPM bands)
struct EngineBand {
    const int16_t* pcm     = nullptr;
    size_t         len     = 0;
    uint32_t       rate    = 22050;
    float          baseRpm = 0.5f;
};
static constexpr size_t kTunBufLen = 768; // ~35 ms slapback echo @ 22050 Hz
static constexpr int    kMaxRivals = 8;   // normal klingen zwei, im geteilten Bild je Platz eine (core/tv_sound.lua)
struct RivalVoice {
    bool  active     = false;
    int   kart       = 1;
    float curRpm     = 0.25f;
    float tgtRpm     = 0.25f;
    float curGain    = 0.0f;
    float tgtGain    = 0.0f;
    float curDop     = 1.0f;
    float tgtDop     = 1.0f;
    float bandPos[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
    float fbPh       = 0.0f;
    float lp1        = 0.0f;
};
static RivalVoice s_rivals[kMaxRivals];
static constexpr int kMaxEngBanks = 11;
// Kaiserwanne: Der Motor ist eine Entenstimme. Die Schaltpause schliesst den Schnabel (fast stumm und dumpf), beim
// Oeffnen entsteht das "Qu-a". Alle Baender laufen im selben Takt, sonst klaenge das Ueberblenden nach zwei Enten.
static constexpr int kDuckBank = 9;
static EngineBand s_engBank[kMaxEngBanks][4];
static float      s_engBandPos[4]  = { 0.0f, 0.0f, 0.0f, 0.0f };
static bool       s_engActive      = false;
static int        s_engKart        = 1;
static float      s_engCurRpm      = 0.14f;
static float      s_engTargetRpm   = 0.14f;
static float      s_engPredRpm     = 0.14f;
static float      s_engRpmRate     = 0.0f; // RPM units per audio sample
static std::chrono::steady_clock::time_point s_engLastTp = {};
static bool       s_engHasTp       = false;
static float      s_engCurLoad     = 0.25f;
static float      s_engTargetLoad  = 0.25f;
static float      s_engCurBoost    = 0.0f;
static float      s_engTargetBoost = 0.0f;
static float      s_engCurShift    = 0.0f;
static float      s_engTargetShift = 0.0f;
static float      s_engCurTun      = 0.0f;
static float      s_engTargetTun   = 0.0f;
static float      s_engCurLim      = 0.0f;
static float      s_engTargetLim   = 0.0f;
static float      s_engCurAir      = 0.0f;
static float      s_engTargetAir   = 0.0f;
static constexpr float RAIN_GAIN      = 2300.0f; // Regen: liegt unter Motor und Musik
static float      s_rainTarget     = 0.0f;
static float      s_rainRoof       = 0.0f;
static int        s_rainHold       = 0;       // Samples, bis der Regen ohne neuen Aufruf ausklingt
static float      s_rainCur        = 0.0f;
static float      s_rainRoofCur    = 0.0f;
static float      s_rainLp         = 0.0f;
static float      s_rainBody       = 0.0f;
static float      s_rainDrop       = 0.0f;
static uint32_t   s_rainRng        = 0x5EED1234u;
static constexpr float WIND_GAIN      = 0.28f;  // Fahrtwind im Flug: hoerbar, aber leiser als der Motor
static constexpr float AIR_ENGINE_CUT = 0.35f;  // so viel leiser wird der eigene Motor im Flug
static float      s_engWindLp1     = 0.0f;
static float      s_engWindLp2     = 0.0f;
static uint32_t   s_engWindRng     = 0xA1B2C3D4u;
static float      s_engFbPh        = 0.0f;
static float      s_engTurboPh     = 0.0f;
static float      s_engLimPh       = 0.0f;
static float      s_engLp1         = 0.0f;
static float      s_tunBuf[kTunBufLen] = {};
static size_t     s_tunIdx         = 0;
static float      s_engMix         = 1.0f;    // Anteil des eigenen Motors, siehe setEngineMix()
static float      s_engMixTarget   = 1.0f;
static float      s_bgmLevel       = 0.70f;
static float      s_engLevel       = 0.70f;
static float      s_sfxLevel       = 0.70f;

static inline int16_t clamp16(float v) {
    if (v >  0.98f) v =  0.98f;
    if (v < -0.98f) v = -0.98f;
    return (int16_t)lrintf(v * 32767.0f);
}

static inline int16_t* allocPcm(size_t samples) {
    int16_t* p = (int16_t*)calloc(samples, sizeof(int16_t));
    return p;
}

static inline void edgeFade(int16_t* buf, size_t len, float fadeMs = 6.0f) {
    if (!buf || len == 0) return;
    size_t n = (size_t)((fadeMs * 0.001f) * kRate);
    if (n * 2 > len) n = len / 2;
    for (size_t i = 0; i < n; i++) {
        const float g = (float)i / (float)n;
        buf[i] = (int16_t)lrintf((float)buf[i] * g);
        buf[len - 1 - i] = (int16_t)lrintf((float)buf[len - 1 - i] * g);
    }
}

static inline float triWave(float phaseTurns) {
    const float p = phaseTurns - floorf(phaseTurns);
    return (p < 0.25f) ? (4.0f * p) : (p < 0.75f ? (2.0f - 4.0f * p) : (-4.0f + 4.0f * p));
}

// Warmer, abwechslungsreicher 12.8s Rhodes/Marimba-Groove als angenehmer Fallback (64 Achtel)
static void buildBgm() {
    static constexpr float STEP_S = 0.20f;
    static constexpr int   STEPS  = 64;
    // Melodie ueber C - Am - F - G - Em - Am - Dm - G7
    static constexpr float MEL[STEPS] = {
        523.25f, 0.0f,    659.25f, 783.99f,  659.25f, 0.0f,    587.33f, 523.25f,
        440.00f, 0.0f,    523.25f, 659.25f,  587.33f, 523.25f, 440.00f, 0.0f,
        349.23f, 440.00f, 523.25f, 659.25f,  523.25f, 0.0f,    440.00f, 0.0f,
        392.00f, 493.88f, 587.33f, 659.25f,  587.33f, 0.0f,    493.88f, 0.0f,
        659.25f, 0.0f,    783.99f, 659.25f,  587.33f, 523.25f, 493.88f, 0.0f,
        523.25f, 659.25f, 880.00f, 783.99f,  659.25f, 0.0f,    523.25f, 0.0f,
        587.33f, 698.46f, 880.00f, 698.46f,  659.25f, 587.33f, 523.25f, 0.0f,
        587.33f, 0.0f,    493.88f, 587.33f,  523.25f, 0.0f,    392.00f, 0.0f,
    };
    static constexpr float BASS[16] = {
        130.81f, 164.81f, 110.00f, 164.81f,
        174.61f, 130.81f, 196.00f, 146.83f,
        164.81f, 196.00f, 110.00f, 130.81f,
        146.83f, 174.61f, 196.00f, 146.83f,
    };
    static constexpr float CHORD_ROOT[8] = {
        261.63f, 220.00f, 174.61f, 196.00f,
        164.81f, 220.00f, 146.83f, 196.00f,
    };
    static constexpr float CHORD_3RD[8] = {
        329.63f, 261.63f, 220.00f, 246.94f,
        196.00f, 261.63f, 174.61f, 246.94f,
    };
    const size_t total = (size_t)(STEPS * STEP_S * kRate);
    int16_t* buf = allocPcm(total);
    if (!buf) return;
    const size_t stepSam = (size_t)(STEP_S * kRate);
    const size_t halfBar = stepSam * 4;
    const size_t barSam  = stepSam * 8;
    float phMel = 0.0f, phBass = 0.0f, phC1 = 0.0f, phC2 = 0.0f, lp = 0.0f;
    for (size_t i = 0; i < total; i++) {
        const size_t st = (i / stepSam) % STEPS;
        const float  lt = (float)(i % stepSam) / (float)kRate;
        float out = 0.0f;
        const float mf = MEL[st];
        if (mf > 1.0f) {
            const float env = fminf(1.0f, lt / 0.014f) * expf(-lt * 6.2f);
            phMel += mf / (float)kRate;
            if (phMel >= 1.0f) phMel -= floorf(phMel);
            const float w = 6.2831853f * phMel;
            out += 0.28f * env * (sinf(w) + 0.18f * sinf(2.0f * w) * expf(-lt * 10.0f));
        }
        const size_t bar = (i / barSam) % 8;
        const float btBar = (float)(i % barSam) / (float)kRate;
        const float cenv = fminf(1.0f, btBar / 0.045f) * expf(-btBar * 1.45f);
        phC1 += CHORD_ROOT[bar] / (float)kRate; if (phC1 >= 1.0f) phC1 -= floorf(phC1);
        phC2 += CHORD_3RD[bar]  / (float)kRate; if (phC2 >= 1.0f) phC2 -= floorf(phC2);
        out += 0.14f * cenv * (sinf(6.2831853f * phC1) + sinf(6.2831853f * phC2));

        const size_t bi = (i / halfBar) % 16;
        const float  bt = (float)(i % halfBar) / (float)kRate;
        const float  benv = fminf(1.0f, bt / 0.018f) * expf(-bt * 2.8f);
        phBass += BASS[bi] / (float)kRate;
        if (phBass >= 1.0f) phBass -= floorf(phBass);
        out += 0.22f * benv * triWave(phBass);

        lp += 0.22f * (out - lp); // sanfter Warm-Lowpass gegen scharfe Hoehen
        buf[i] = clamp16(lp * 0.85f);
    }
    edgeFade(buf, total, 14.0f);
    s_bgm = { buf, total };
}

static void buildWarmClick() {
    static constexpr float durS = 0.038f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        const float f = 520.0f - 180.0f * u;
        ph += f / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        const float env = fminf(1.0f, u / 0.08f) * expf(-u * 5.2f);
        const float w = 6.2831853f * ph;
        buf[i] = clamp16(0.42f * env * (sinf(w) + 0.22f * sinf(2.0f * w)));
    }
    edgeFade(buf, n, 3.0f);
    s_sfx[(size_t)SfxId::Click] = { buf, n };
}

static void buildWarmHop() {
    static constexpr float durS = 0.115f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph1 = 0.0f, ph2 = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        const float f = 240.0f + 380.0f * (1.0f - (1.0f - u) * (1.0f - u));
        ph1 += f / (float)kRate; if (ph1 >= 1.0f) ph1 -= floorf(ph1);
        ph2 += (120.0f - 45.0f * u) / (float)kRate; if (ph2 >= 1.0f) ph2 -= floorf(ph2);
        const float env = fminf(1.0f, u / 0.06f) * powf(1.0f - u, 0.9f);
        const float thump = expf(-u * 9.0f) * sinf(6.2831853f * ph2) * 0.30f;
        buf[i] = clamp16(0.58f * (env * (sinf(6.2831853f * ph1) + 0.20f * sinf(12.56637f * ph1)) + thump));
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::Hop] = { buf, n };
}

static void buildWarmBoost() {
    static constexpr float durS = 0.30f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0xB0057F11u;
    float lp = 0.0f, p1 = 0.0f, p2 = 0.0f, p3 = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        const float bend = 1.0f + 0.55f * (1.0f - (1.0f - u) * (1.0f - u));
        p1 += (392.00f * bend) / (float)kRate; if (p1 >= 1.0f) p1 -= floorf(p1);
        p2 += (493.88f * bend) / (float)kRate; if (p2 >= 1.0f) p2 -= floorf(p2);
        p3 += (587.33f * bend) / (float)kRate; if (p3 >= 1.0f) p3 -= floorf(p3);
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp += 0.16f * (white - lp);
        const float env = fminf(1.0f, u / 0.07f) * powf(1.0f - u, 0.85f);
        const float chord = (sinf(6.2831853f * p1) + 0.72f * sinf(6.2831853f * p2) + 0.58f * sinf(6.2831853f * p3)) * 0.34f;
        buf[i] = clamp16(env * (chord + 0.24f * lp) * 0.82f);
    }
    edgeFade(buf, n, 5.0f);
    s_sfx[(size_t)SfxId::Boost] = { buf, n };
}

static void buildWarmSpin() {
    static constexpr float durS = 0.34f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f, lp = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        const float wob = sinf(6.2831853f * 13.0f * t) * 42.0f * (1.0f - 0.4f * u);
        ph += fmaxf(90.0f, 520.0f - 330.0f * u + wob) / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        const float env = fminf(1.0f, u / 0.06f) * powf(1.0f - u, 0.80f);
        const float raw = env * (sinf(6.2831853f * ph) + 0.28f * triWave(ph * 2.0f));
        lp += 0.26f * (raw - lp);
        buf[i] = clamp16(lp * 0.62f);
    }
    edgeFade(buf, n, 5.0f);
    s_sfx[(size_t)SfxId::SpinOut] = { buf, n };
}

static void buildBrassStab(SfxId id, const float* freqs, int count, float durS, float gain = 0.62f) {
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph[4] = {};
    float lp = 0.0f;
    const int c = (count > 4) ? 4 : count;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        const float env = fminf(1.0f, t / 0.012f) * expf(-u * 2.4f) * (1.0f - 0.15f * u);
        float s = 0.0f;
        for (int k = 0; k < c; k++) {
            ph[k] += freqs[k] / (float)kRate;
            if (ph[k] >= 1.0f) ph[k] -= floorf(ph[k]);
            const float w = 6.2831853f * ph[k];
            s += sinf(w) + 0.36f * sinf(2.0f * w) + 0.16f * sinf(3.0f * w);
        }
        s = (s / (float)c) * env * gain;
        lp += 0.30f * (s - lp);
        buf[i] = clamp16(lp);
    }
    edgeFade(buf, n, 6.0f);
    s_sfx[(size_t)id] = { buf, n };
}

static void buildSweep(SfxId id, float f0, float f1, float durS, float trillHz = 0.0f, float gain = 0.65f) {
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        const float f = f0 + (f1 - f0) * u;
        ph += f / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        float env = fminf(1.0f, u / 0.08f) * powf(1.0f - u, 0.75f);
        if (trillHz > 0.0f) env *= 0.62f + 0.38f * sinf(6.2831853f * trillHz * ((float)i / (float)kRate));
        const float w = 6.2831853f * ph;
        buf[i] = clamp16(gain * env * (sinf(w) + 0.25f * sinf(2.0f * w)));
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)id] = { buf, n };
}

static void buildNotes(SfxId id, const float* freqs, int count, float noteS, float decay, float gain = 0.65f) {
    const size_t per = (size_t)(noteS * kRate);
    const size_t n   = per * (size_t)count;
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (int k = 0; k < count; k++) {
        const float f = freqs[k];
        for (size_t j = 0; j < per; j++) {
            const float lt = (float)j / (float)kRate;
            ph += f / (float)kRate;
            if (ph >= 1.0f) ph -= floorf(ph);
            const float env = fminf(1.0f, lt / 0.006f) * expf(-lt * decay);
            const float w = 6.2831853f * ph;
            buf[(size_t)k * per + j] = clamp16(gain * env * (sinf(w) + 0.30f * sinf(2.0f * w) + 0.10f * sinf(3.0f * w)));
        }
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)id] = { buf, n };
}

static void buildMeow() {
    static constexpr float durS = 0.32f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        float f;
        if (u < 0.30f) {
            const float a = u / 0.30f;
            f = 540.0f + (960.0f - 540.0f) * (1.0f - (1.0f - a) * (1.0f - a));
        } else {
            const float b = (u - 0.30f) / 0.70f;
            f = 960.0f + (640.0f - 960.0f) * (b * b * (3.0f - 2.0f * b));
        }
        ph += f / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        float env = fminf(1.0f, t / 0.018f);
        if (u > 0.72f) env *= (1.0f - u) / 0.28f;
        if (t < 0.10f) {
            const float tr = 0.5f - 0.5f * cosf(6.2831853f * 26.0f * t);
            env *= 1.0f - 0.55f * tr * (1.0f - t / 0.10f);
        }
        const float w = 6.2831853f * ph;
        buf[i] = clamp16(0.55f * env * (sinf(w) + 0.42f * sinf(2.0f * w) + 0.16f * sinf(3.0f * w)));
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::Meow] = { buf, n };
}

static void buildSplash() {
    static constexpr float durS = 0.16f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0x13579BDFu;
    float lp = 0.0f, ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp = lp * 0.78f + white * 0.22f;
        ph += (440.0f - 220.0f * u) / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        const float env = powf(1.0f - u, 1.3f);
        buf[i] = clamp16(env * (0.48f * lp + 0.35f * sinf(6.2831853f * ph)));
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::Splash] = { buf, n };
}

static void buildHiss() {
    static constexpr float durS = 0.22f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0xCAFEBABEu;
    float prev = 0.0f, ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        const float hp = white - 0.82f * prev;
        prev = white;
        ph += (420.0f - 180.0f * u) / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        const float env = fminf(1.0f, u / 0.08f) * powf(1.0f - u, 0.85f);
        buf[i] = clamp16(env * (0.58f * hp + 0.22f * sinf(6.2831853f * ph)));
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::Hiss] = { buf, n };
}

static void buildGlider() {
    static constexpr float durS = 0.30f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0x517CC1B7u;
    float lp = 0.0f, ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp = lp * 0.84f + white * 0.16f;
        const float f = 240.0f + 340.0f * (1.0f - (1.0f - u) * (1.0f - u));
        ph += f / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        const float env = fminf(1.0f, u / 0.08f) * powf(1.0f - u, 0.72f);
        const float w = 6.2831853f * ph;
        buf[i] = clamp16(env * (0.42f * lp + 0.38f * (sinf(w) + 0.25f * sinf(2.0f * w))));
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::Glider] = { buf, n };
}

static void buildEngineBlow() {
    static constexpr float durS = 0.50f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0xB10BEEF1u;
    float lp = 0.0f, ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp = lp * 0.72f + white * 0.28f;
        ph += (190.0f - 145.0f * sqrtf(u)) / (float)kRate;
        if (ph >= 1.0f) ph -= floorf(ph);
        const float boomEnv = fminf(1.0f, u / 0.03f) * expf(-u * 6.5f);
        const float puffEnv = fminf(1.0f, u / 0.05f) * powf(1.0f - u, 1.05f);
        const float sputter = (u > 0.22f) ? (0.65f + 0.35f * sinf(6.2831853f * 24.0f * u * durS)) : 1.0f;
        buf[i] = clamp16((0.68f * boomEnv * sinf(6.2831853f * ph) + 0.52f * puffEnv * lp) * sputter);
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::EngineBlow] = { buf, n };
}

static void buildCheer() {
    static constexpr float durS = 0.68f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0xC4EE2026u;
    float lp = 0.0f, ph1 = 0.0f, ph2 = 0.0f, ph3 = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp = lp * 0.80f + white * 0.20f;
        const float env = fminf(1.0f, u / 0.08f) * powf(1.0f - u, 0.72f);
        ph1 += (523.25f + 261.0f * u * 0.35f) / (float)kRate;
        ph2 += (659.25f + 180.0f * sinf(6.2831853f * 4.5f * t) * 0.06f) / (float)kRate;
        ph3 += (783.99f + 260.0f * u * 0.25f) / (float)kRate;
        if (ph1 >= 1.0f) ph1 -= floorf(ph1);
        if (ph2 >= 1.0f) ph2 -= floorf(ph2);
        if (ph3 >= 1.0f) ph3 -= floorf(ph3);
        const float chime = 0.28f * sinf(6.2831853f * ph1) + 0.24f * sinf(6.2831853f * ph2) + 0.20f * sinf(6.2831853f * ph3);
        const float clap = 0.24f * lp * (0.55f + 0.45f * sinf(6.2831853f * 13.0f * t));
        buf[i] = clamp16(env * (chime + clap));
    }
    edgeFade(buf, n, 6.0f);
    s_sfx[(size_t)SfxId::Cheer] = { buf, n };
}

static void buildBoo() {
    static constexpr float durS = 0.76f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph1 = 0.0f, ph2 = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        const float vib = sinf(6.2831853f * 5.2f * t) * 7.0f;
        ph1 += (235.0f - 95.0f * u + vib) / (float)kRate;
        ph2 += (342.0f - 155.0f * u - vib * 0.7f) / (float)kRate;
        if (ph1 >= 1.0f) ph1 -= floorf(ph1);
        if (ph2 >= 1.0f) ph2 -= floorf(ph2);
        const float env = fminf(1.0f, u / 0.10f) * powf(1.0f - u, 0.55f);
        const float w1 = 6.2831853f * ph1;
        const float w2 = 6.2831853f * ph2;
        buf[i] = clamp16(0.42f * env * (sinf(w1) + 0.35f * sinf(2.0f * w1) + 0.15f * sinf(3.0f * w1) + 0.65f * (sinf(w2) + 0.30f * sinf(2.0f * w2))));
    }
    edgeFade(buf, n, 8.0f);
    s_sfx[(size_t)SfxId::Boo] = { buf, n };
}

static void buildApplause() {
    static constexpr float durS = 0.68f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0xA991A05Eu;
    float prev = 0.0f, lp = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        const float bp = white - 0.55f * prev;
        prev = white;
        lp = lp * 0.62f + bp * 0.38f;
        const float c1 = powf(fmaxf(0.0f, sinf(6.2831853f * 6.5f * t)), 6.0f);
        const float c2 = powf(fmaxf(0.0f, sinf(6.2831853f * 8.2f * t + 1.1f)), 6.0f);
        const float c3 = powf(fmaxf(0.0f, sinf(6.2831853f * 10.7f * t + 2.4f)), 6.0f);
        const float env = fminf(1.0f, u / 0.06f) * powf(1.0f - u, 0.55f) * (0.28f + 0.72f * fminf(1.0f, c1 + c2 + c3));
        buf[i] = clamp16(0.75f * env * lp);
    }
    edgeFade(buf, n, 6.0f);
    s_sfx[(size_t)SfxId::Applause] = { buf, n };
}

static void exhaustCombProcess(const float* exc, float* out, size_t n, int delay, float fb, float fbLpA, float hpA) {
    float cb[96] = {};
    if (delay > 96) delay = 96;
    int ci = 0;
    float lp = 0.0f, hpInPrev = 0.0f, hpOutPrev = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float d = cb[ci];
        lp += fbLpA * (d - lp);
        const float y = exc[i] + fb * lp;
        cb[ci] = (y > 1.5f) ? 1.5f : ((y < -1.5f) ? -1.5f : y);
        if (++ci >= delay) ci = 0;
        const float hp = hpA * (hpOutPrev + y - hpInPrev);
        hpInPrev = y;
        hpOutPrev = hp;
        out[i] = hp;
    }
}

static void buildBackfire() {
    static constexpr float durS = 0.42f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    float* exc = (float*)calloc(n, sizeof(float));
    float* res = (float*)calloc(n, sizeof(float));
    if (!buf || !exc || !res) { free(buf); free(exc); free(res); return; }
    uint32_t rng = 0xE74A5791u;
    const float t0[5]  = { 0.000f, 0.048f, 0.122f, 0.218f, 0.302f };
    const float amp[5] = { 0.58f,  1.00f,  0.44f,  0.86f,  0.38f };
    const float dur[5] = { 0.015f, 0.024f, 0.013f, 0.021f, 0.014f };
    float noiseLp = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        noiseLp += 0.34f * (white - noiseLp);
        const float grit = noiseLp + 0.28f * ((white > 0.0f) ? white : (white * 0.25f));
        float s = 0.0f;
        for (int h = 0; h < 5; h++) {
            const float dt = t - t0[h];
            if (dt >= 0.0f && dt < dur[h] * 4.5f) {
                const float rise = fminf(1.0f, dt / 0.0020f);
                s += amp[h] * rise * expf(-dt / (dur[h] * 0.62f)) * grit;
            }
        }
        exc[i] = s;
    }
    exhaustCombProcess(exc, res, n, 68, 0.38f, 0.30f, 0.980f);
    float lp = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float sc = tanhf(res[i] * 1.45f) * 0.76f;
        lp += 0.56f * (sc - lp);
        buf[i] = clamp16(lp);
    }
    free(exc); free(res);
    edgeFade(buf, n, 6.0f);
    s_sfx[(size_t)SfxId::Backfire] = { buf, n };
}

static void buildHomingLaunch() {
    static constexpr float durS = 0.24f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0x71E9A321u;
    float lp = 0.0f, ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        // Double radar lock-on chirp + crisp air zip
        float f = (t < 0.07f) ? 880.0f : ((t < 0.14f) ? 1175.0f : (920.0f - u * 420.0f));
        ph += f / (float)kRate;
        if (ph >= 1.0f) ph -= 1.0f;
        float chirp = sinf(6.2831853f * ph) * ((t < 0.06f) ? 0.45f : ((t >= 0.07f && t < 0.135f) ? 0.55f : 0.0f));
        rng = rng * 1664525u + 1013904223u;
        float wh = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp += (0.18f + 0.45f * (1.0f - u)) * (wh - lp);
        float zip = lp * sinf(3.1415926f * u) * 0.60f;
        buf[i] = clamp16((chirp + zip) * 0.72f);
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::HomingLaunch] = { buf, n };
}

static void buildHomingWarn() {
    static constexpr float durS = 0.070f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        const float f = 1320.0f + 440.0f * u;
        ph += f / (float)kRate;
        if (ph >= 1.0f) ph -= 1.0f;
        const float env = sinf(3.1415926f * fminf(1.0f, u / 0.15f)) * (1.0f - 0.55f * u);
        const float tone = 0.72f * sinf(6.2831853f * ph) + 0.20f * sinf(12.5663706f * ph);
        buf[i] = clamp16(tone * env * 0.62f);
    }
    edgeFade(buf, n, 3.0f);
    s_sfx[(size_t)SfxId::HomingWarn] = { buf, n };
}

static void buildHomingTrack() {
    static constexpr float durS = 0.048f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        ph += 680.0f / (float)kRate;
        if (ph >= 1.0f) ph -= 1.0f;
        const float env = sinf(3.1415926f * u);
        buf[i] = clamp16(sinf(6.2831853f * ph) * env * 0.30f);
    }
    edgeFade(buf, n, 2.0f);
    s_sfx[(size_t)SfxId::HomingTrack] = { buf, n };
}

static void buildShiftPop() {
    static constexpr float durS = 0.095f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    float* exc = (float*)calloc(n, sizeof(float));
    float* res = (float*)calloc(n, sizeof(float));
    if (!buf || !exc || !res) { free(buf); free(exc); free(res); return; }
    uint32_t rng = 0x51F7C2A1u;
    float noiseLp = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        noiseLp += 0.32f * (white - noiseLp);
        const float grit = noiseLp + 0.25f * ((white > 0.0f) ? white : (white * 0.25f));
        const float rise = fminf(1.0f, t / 0.0018f);
        exc[i] = grit * rise * expf(-t / 0.013f) * 1.05f;
    }
    exhaustCombProcess(exc, res, n, 68, 0.36f, 0.30f, 0.980f);
    float lp = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float sc = tanhf(res[i] * 1.35f) * 0.56f;
        lp += 0.54f * (sc - lp);
        buf[i] = clamp16(lp);
    }
    free(exc); free(res);
    edgeFade(buf, n, 5.0f);
    s_sfx[(size_t)SfxId::ShiftPop] = { buf, n };
}

static void buildBov() {
    static constexpr float durS = 0.16f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0xB07F1088u;
    float bp1 = 0.0f, bp2 = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        bp1 += 0.45f * (white - bp1);
        bp2 += 0.26f * (bp1 - bp2);
        const float air = bp1 - bp2;
        const float flutter = 0.35f + 0.65f * (0.5f + 0.5f * cosf(6.2831853f * 28.0f * t));
        const float env = fminf(1.0f, u / 0.05f) * expf(-u * 4.4f) * flutter;
        buf[i] = clamp16(air * env * 0.62f);
    }
    edgeFade(buf, n, 4.0f);
    s_sfx[(size_t)SfxId::Bov] = { buf, n };
}

static void buildNosHit() {
    static constexpr float durS = 0.28f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    uint32_t rng = 0x0517F00Du;
    float lp = 0.0f, bp1 = 0.0f, bp2 = 0.0f, phSub = 0.0f, phTur = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float t = (float)i / (float)kRate;
        const float u = t / durS;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp += 0.14f * (white - lp);
        bp1 += 0.24f * (white - bp1);
        bp2 += 0.10f * (bp1 - bp2);
        phSub += (135.0f * expf(-t * 14.0f) + 46.0f) / (float)kRate;
        const float sub = sinf(6.2831853f * phSub) * expf(-t * 10.5f);
        phTur += (240.0f + 340.0f * powf(u, 0.7f)) / (float)kRate;
        const float tur = sinf(6.2831853f * phTur) * sinf(u * 3.1415926f) * 0.14f;
        const float whoosh = (bp1 - bp2) * expf(-t * 8.5f);
        buf[i] = clamp16(tanhf((0.76f * sub + tur + 0.34f * whoosh + 0.26f * lp * expf(-t * 7.5f)) * 1.2f) * 0.72f);
    }
    edgeFade(buf, n, 3.0f);
    s_sfx[(size_t)SfxId::NosHit] = { buf, n };
}

// ===== Einheitliche Lautstaerke =====
// Motor, Rennklaenge und Fanfaren stehen in festem Verhaeltnis: Rennklaenge knapp ueber dem Motor, Fanfaren etwas darueber.
// Gemessen wird die lauteste Stelle (50 ms), so bewertet, wie das Ohr sie hoert (hohe Toene zaehlen mehr als tiefe).
static constexpr float kEngineAmp   = 19500.0f;   // Motor bei voller Lautstaerke, entspricht im Rennen etwa 0,10 in loudest()
static constexpr float kLoudRace    = 0.150f;     // Turbo, Boost, Treffer, Items
static constexpr float kLoudFanfare = 0.190f;     // Ziel, Runde, Start, Jubel

static float loudest(const int16_t* pcm, size_t n, uint32_t rate) {
    const size_t win = (size_t)(rate / 20u);
    const float  aLow = 1.0f / (1.0f + 6.2831853f * 60.0f / (float)rate), aHigh = 1.0f / (1.0f + 6.2831853f * 1500.0f / (float)rate);
    float prev = 0.0f, low = 0.0f, high = 0.0f, best = 0.0f, sum = 0.0f;
    size_t cnt = 0;
    for (size_t i = 0; i < n; i++) {
        const float x = (float)pcm[i] / 32768.0f;
        low  = aLow  * (low  + x - prev);
        high = aHigh * (high + x - prev);
        prev = x;
        const float y = low + 0.58f * high;
        sum += y * y;
        if (++cnt == win || i + 1 == n) {
            best = fmaxf(best, sum / (float)win);
            sum = 0.0f;
            cnt = 0;
        }
    }
    return sqrtf(best);
}

//! Faktor, der einen Klang auf die Lautstaerke `target` senkt. Leisere bleiben, wie sie sind (Fehlzuendung, Schaltknall).
static float levelGain(const int16_t* pcm, size_t n, uint32_t rate, float target) {
    const float loud = loudest(pcm, n, rate);
    return (loud > target) ? target / loud : 1.0f;
}

static void levelSfx() {
    for (size_t i = 0; i < (size_t)SfxId::Count; i++) {
        const SfxId id = (SfxId)i;
        Clip& c = s_sfx[i];
        if (!c.data || id == SfxId::Click) continue;      // der Menueklick bleibt dezent
        const bool fanfare = id == SfxId::LevelClear || id == SfxId::Victory || id == SfxId::Go || id == SfxId::Lap || id == SfxId::Countdown ||
                             id == SfxId::CdRed || id == SfxId::CdYellow || id == SfxId::Cheer || id == SfxId::Boo || id == SfxId::Applause;
        const float g = levelGain(c.data, c.len, kRate, fanfare ? kLoudFanfare : kLoudRace);
        for (size_t k = 0; k < c.len; k++) c.data[k] = clamp16((float)c.data[k] / 32768.0f * g);
    }
}

void init() {
    std::lock_guard<std::mutex> lk(s_mtx);
    if (s_inited) return;
    s_inited = true;

    buildBgm();
    buildWarmClick();
    buildSweep(SfxId::Jump,         330.0f,  790.0f, 0.115f, 0.0f, 0.65f);
    buildMeow();
    static constexpr float kSalmonN[] = { 1046.50f, 1318.51f, 1567.98f };
    buildNotes(SfxId::Salmon, kSalmonN, 3, 0.075f, 10.0f, 0.62f);
    buildSweep(SfxId::KibbleSnooty, 390.0f,  215.0f, 0.19f,  0.0f, 0.62f);
    static constexpr float kMilkN[]   = { 783.99f, 987.77f, 1174.66f, 1318.51f, 1567.98f };
    buildNotes(SfxId::Milk, kMilkN, 5, 0.058f, 11.0f, 0.60f);
    buildSplash();
    buildSweep(SfxId::Purr,         165.0f,  195.0f, 0.38f, 26.0f, 0.60f);
    buildSweep(SfxId::Hurt,         540.0f,  195.0f, 0.21f,  0.0f, 0.68f);
    static constexpr float kClrN[]    = { 523.25f, 659.25f, 783.99f, 1046.50f };
    buildNotes(SfxId::LevelClear, kClrN, 4, 0.115f, 6.5f, 0.65f);
    static constexpr float kVicN[]    = { 523.25f, 659.25f, 783.99f, 987.77f, 1046.50f };
    buildNotes(SfxId::Victory, kVicN, 5, 0.145f, 5.2f, 0.65f);
    buildHiss();
    static constexpr float kQuackN[]  = { 1244.51f, 1567.98f };
    buildNotes(SfxId::DuckQuack, kQuackN, 2, 0.085f, 11.0f, 0.62f);
    static constexpr float kDryN[]    = { 659.25f, 880.00f, 1174.66f, 1567.98f };
    buildNotes(SfxId::DryOff, kDryN, 4, 0.070f, 9.5f, 0.60f);
    buildSweep(SfxId::Stomp,        260.0f,  860.0f, 0.13f,  0.0f, 0.70f);
    static constexpr float kWormN[]   = { 880.00f, 1318.51f, 1760.00f };
    buildNotes(SfxId::WormCatch, kWormN, 3, 0.062f, 11.5f, 0.65f);
    buildSweep(SfxId::RopeGrab,     420.0f,  640.0f, 0.075f, 0.0f, 0.58f);
    static constexpr float kSnugN[]   = { 523.25f, 659.25f, 783.99f, 1046.50f };
    buildNotes(SfxId::Snuggles, kSnugN, 4, 0.068f, 9.0f, 0.62f);
    static constexpr float kCdRedN[]  = { 349.23f, 523.25f };
    static constexpr float kCdYelN[]  = { 440.00f, 659.25f };
    static constexpr float kGoN[]     = { 523.25f, 659.25f, 783.99f };
    buildBrassStab(SfxId::Countdown, kCdRedN, 2, 0.14f, 0.56f);
    buildBrassStab(SfxId::Go,        kGoN,    3, 0.30f, 0.68f);
    buildWarmHop();
    buildWarmBoost();
    buildWarmSpin();
    static constexpr float kLapN[]    = { 587.33f, 739.99f, 880.00f, 1174.66f };
    buildNotes(SfxId::Lap, kLapN, 4, 0.088f, 6.2f, 0.68f);
    buildGlider();
    buildEngineBlow();
    buildBrassStab(SfxId::CdRed,    kCdRedN, 2, 0.17f, 0.60f);
    buildBrassStab(SfxId::CdYellow, kCdYelN, 2, 0.17f, 0.62f);
    buildCheer();
    buildBoo();
    buildApplause();
    buildBackfire();
    buildShiftPop();
    buildBov();
    buildNosHit();
    buildHomingLaunch();
    buildHomingWarn();
    buildHomingTrack();
    levelSfx();
}

void shutdown() {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_bgmOn = false;
    s_engActive = false;
    s_engTargetAir = 0.0f;
    s_engCurAir = 0.0f;
    s_engPredRpm = s_engCurRpm;
    s_engRpmRate = 0.0f;
    s_engHasTp = false;
    s_sfxPtr = nullptr;
    s_wavPtr = nullptr;
    s_toneRem = 0;
    if (s_bgm.data) { free(s_bgm.data); s_bgm.data = nullptr; s_bgm.len = 0; }
    for (size_t i = 0; i < (size_t)SfxId::Count; i++) {
        if (s_sfx[i].data) { free(s_sfx[i].data); s_sfx[i].data = nullptr; s_sfx[i].len = 0; }
    }
    s_inited = false;
}

void setBgm(bool on) {
    std::lock_guard<std::mutex> lk(s_mtx);
    if (on && !s_bgmOn) s_bgmPosF = 0.0;
    s_bgmOn = on;
}

void setCustomBgm(const int16_t* pcm, size_t samples, uint32_t rate) {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_bgmCustPcm  = pcm;
    s_bgmCustLen  = samples;
    s_bgmCustRate = (rate >= 4000) ? rate : kRate;
    s_bgmPosF     = 0.0;
}

void clearCustomBgm() {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_bgmCustPcm  = nullptr;
    s_bgmCustLen  = 0;
    s_bgmCustRate = kRate;
    s_bgmPosF     = 0.0;
}

void setBgmTempo(float tempoMul) {
    std::lock_guard<std::mutex> lk(s_mtx);
    if (tempoMul < 0.80f) tempoMul = 0.80f;
    if (tempoMul > 1.30f) tempoMul = 1.30f;
    s_bgmTgtTempo = tempoMul;
}

void setEnabled(bool enabled) {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_enabled = enabled;
    if (!enabled) {
        s_sfxPtr = nullptr;
        s_wavPtr = nullptr;
        s_toneRem = 0;
        s_engActive = false;
        s_engPredRpm = s_engCurRpm;
        s_engRpmRate = 0.0f;
        s_engHasTp = false;
    }
}

void setLevels(float bgmGain, float engGain, float sfxGain) {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_bgmLevel = (bgmGain < 0.0f) ? 0.0f : ((bgmGain > 1.0f) ? 1.0f : bgmGain);
    s_engLevel = (engGain < 0.0f) ? 0.0f : ((engGain > 1.0f) ? 1.0f : engGain);
    s_sfxLevel = (sfxGain < 0.0f) ? 0.0f : ((sfxGain > 1.0f) ? 1.0f : sfxGain);
    if (s_engLevel <= 0.01f) {
        s_engActive = false;
        s_engPredRpm = s_engCurRpm;
        s_engRpmRate = 0.0f;
        s_engHasTp = false;
    }
    if (s_sfxLevel <= 0.01f) {
        s_sfxPtr = nullptr;
        for (OtherSfx& o : s_others) o.pcm = nullptr;
        s_wavPtr = nullptr;
        s_toneRem = 0;
    }
}

void setEngineSample(int kartIdx, int bandIdx, const int16_t* pcm, size_t samples, uint32_t rate, float baseRpm01) {
    if (kartIdx < 1 || kartIdx > kMaxEngBanks || bandIdx < 1 || bandIdx > 4) return;
    std::lock_guard<std::mutex> lk(s_mtx);
    EngineBand& b = s_engBank[kartIdx - 1][bandIdx - 1];
    b.pcm     = pcm;
    b.len     = samples;
    b.rate    = (rate >= 4000) ? rate : kRate;
    b.baseRpm = (baseRpm01 < 0.10f) ? 0.10f : ((baseRpm01 > 1.20f) ? 1.20f : baseRpm01);
}

void clearEngineSamples() {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_engActive = false;
    s_engTargetAir = 0.0f;
    s_engCurAir = 0.0f;
    s_engPredRpm = s_engCurRpm;
    s_engRpmRate = 0.0f;
    s_engHasTp = false;
    for (int k = 0; k < kMaxEngBanks; k++) {
        for (int b = 0; b < 4; b++) {
            s_engBank[k][b] = EngineBand();
        }
    }
    for (int b = 0; b < 4; b++) s_engBandPos[b] = 0.0f;
    for (int ri = 0; ri < kMaxRivals; ri++) s_rivals[ri] = RivalVoice();
    memset(s_tunBuf, 0, sizeof(s_tunBuf));
    s_tunIdx = 0;
}

void setEngine(int kartIdx, float rpm01, float load01, float drift01, float boost01, float shiftCut01, float tunnel01, float limiter01, bool active, float air01) {
    (void)drift01;
    std::lock_guard<std::mutex> lk(s_mtx);
    if (!active || !s_enabled || s_engLevel <= 0.01f) {
        s_engActive = false;
        s_engTargetAir = 0.0f;
        s_engCurAir = 0.0f;
        s_engPredRpm = s_engCurRpm;
        s_engRpmRate = 0.0f;
        s_engHasTp = false;
        return;
    }
    const bool  wasActive = s_engActive;
    const bool  hadTp     = s_engHasTp;
    const float prevTgt   = s_engTargetRpm;
    const float newTgt    = (rpm01 < 0.08f) ? 0.08f : ((rpm01 > 1.20f) ? 1.20f : rpm01);
    const auto  nowTp     = std::chrono::steady_clock::now();
    const float dt        = hadTp ? std::chrono::duration<float>(nowTp - s_engLastTp).count() : 0.0f;
    s_engLastTp = nowTp;
    s_engHasTp  = true;

    if (!wasActive || !hadTp) {
        s_engCurRpm  = newTgt;
        s_engPredRpm = newTgt;
        s_engRpmRate = 0.0f;
    } else {
        const float dr = newTgt - prevTgt;
        if (fabsf(dr) >= 0.085f || shiftCut01 > 0.25f || limiter01 > 0.20f) {
            s_engRpmRate = 0.0f;
            s_engPredRpm = newTgt;
        } else {
            const float dtClamped = (dt < 0.005f) ? 0.005f : ((dt > 0.15f) ? 0.15f : dt);
            float vel = dr / dtClamped;
            if (vel < -0.95f) vel = -0.95f;
            else if (vel > 1.15f) vel = 1.15f;
            const float instRate = vel / (float)kRate;
            s_engRpmRate += (instRate - s_engRpmRate) * 0.40f;
            s_engPredRpm = newTgt;
        }
    }

    s_engKart        = (kartIdx < 1) ? 1 : ((kartIdx > kMaxEngBanks) ? kMaxEngBanks : kartIdx);
    s_engTargetRpm   = newTgt;
    s_engTargetLoad  = (load01 < 0.0f) ? 0.0f : ((load01 > 1.0f) ? 1.0f : load01);
    s_engTargetBoost = (boost01 < 0.0f) ? 0.0f : ((boost01 > 1.0f) ? 1.0f : boost01);
    s_engTargetShift = (shiftCut01 < 0.0f) ? 0.0f : ((shiftCut01 > 1.0f) ? 1.0f : shiftCut01);
    s_engTargetTun   = (tunnel01 < 0.0f) ? 0.0f : ((tunnel01 > 1.0f) ? 1.0f : tunnel01);
    s_engTargetLim   = (limiter01 < 0.0f) ? 0.0f : ((limiter01 > 1.0f) ? 1.0f : limiter01);
    s_engTargetAir   = (air01 < 0.0f) ? 0.0f : ((air01 > 1.0f) ? 1.0f : air01);
    s_engActive      = true;
}

void setRivalEngine(int slot, int kartIdx, float rpm01, float gain01, float doppler, bool active) {
    if (slot < 1 || slot > kMaxRivals) return;
    std::lock_guard<std::mutex> lk(s_mtx);
    RivalVoice& rv = s_rivals[slot - 1];
    if (!active || !s_enabled || s_engLevel <= 0.01f || gain01 <= 0.005f) {
        rv.active  = false;
        rv.tgtGain = 0.0f;
        return;
    }
    const int kClamped = (kartIdx < 1) ? 1 : ((kartIdx > kMaxEngBanks) ? kMaxEngBanks : kartIdx);
    const float rC = (rpm01 < 0.12f) ? 0.12f : ((rpm01 > 1.15f) ? 1.15f : rpm01);
    const float gC = (gain01 < 0.0f) ? 0.0f : ((gain01 > 0.85f) ? 0.85f : gain01);
    const float dC = (doppler < 0.78f) ? 0.78f : ((doppler > 1.26f) ? 1.26f : doppler);
    if (!rv.active) {
        rv.curRpm = rC;
        rv.curDop = dC;
    }
    rv.kart    = kClamped;
    rv.tgtRpm  = rC;
    rv.tgtGain = gC;
    rv.tgtDop  = dC;
    rv.active  = true;
}

void setEngineMix(float ownGain) {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_engMixTarget = (ownGain < 0.0f) ? 0.0f : ((ownGain > 1.0f) ? 1.0f : ownGain);
}

void setRain(float level01, float roof01) {
    std::lock_guard<std::mutex> lock(s_mtx);
    s_rainTarget = fminf(fmaxf(level01, 0.0f), 1.0f);
    s_rainRoof   = fminf(fmaxf(roof01, 0.0f), 1.0f);
    s_rainHold   = (int)kRate / 2;
}

// Ein Sample Regen: gleichmaessiges Rauschen ohne Baesse, dazu das Prasseln einzelner Tropfen
static float rainSample() {
    const float goal = (s_rainHold > 0) ? s_rainTarget : 0.0f;
    if (s_rainHold > 0) s_rainHold--;
    s_rainCur     += (goal - s_rainCur) * 0.00008f;                   // rund eine halbe Sekunde
    s_rainRoofCur += (s_rainRoof - s_rainRoofCur) * 0.00025f;
    if (s_rainCur < 0.003f) return 0.0f;
    s_rainRng = s_rainRng * 1664525u + 1013904223u;
    const float white = (float)((int32_t)(s_rainRng >> 16) - 32768) * (1.0f / 32768.0f);
    if ((s_rainRng >> 8) % (uint32_t)kRate < 70u) s_rainDrop = 1.0f;  // etwa 70 Tropfen je Sekunde
    s_rainDrop *= 0.988f;
    s_rainLp   += (0.42f - 0.32f * s_rainRoofCur) * (white * (1.0f + 1.6f * s_rainDrop) - s_rainLp);
    s_rainBody += 0.09f * (s_rainLp - s_rainBody);
    const float open = s_rainLp - s_rainBody * 0.8f;
    return (open + (s_rainLp - open) * s_rainRoofCur) * s_rainCur * (1.0f - 0.35f * s_rainRoofCur) * RAIN_GAIN * s_sfxLevel;
}

void stopAll() {
    std::lock_guard<std::mutex> lk(s_mtx);
    s_bgmOn = false;
    s_sfxPtr = nullptr;
    for (OtherSfx& o : s_others) o.pcm = nullptr;
    s_wavPtr = nullptr;
    s_toneRem = 0;
    s_engActive = false;
    s_engTargetAir = 0.0f;
    s_engCurAir = 0.0f;
    s_engPredRpm = s_engCurRpm;
    s_engRpmRate = 0.0f;
    s_engHasTp = false;
    for (int ri = 0; ri < kMaxRivals; ri++) s_rivals[ri] = RivalVoice();
    memset(s_tunBuf, 0, sizeof(s_tunBuf));
    s_tunIdx = 0;
}

static SfxId sfxByName(const char* name) {
    SfxId id = SfxId::Count;
    if (strcasecmp(name, "click") == 0)            id = SfxId::Click;
    else if (strcasecmp(name, "jump") == 0)        id = SfxId::Jump;
    else if (strcasecmp(name, "meow") == 0)        id = SfxId::Meow;
    else if (strcasecmp(name, "salmon") == 0)      id = SfxId::Salmon;
    else if (strcasecmp(name, "kibble") == 0 || strcasecmp(name, "snooty") == 0) id = SfxId::KibbleSnooty;
    else if (strcasecmp(name, "milk") == 0)        id = SfxId::Milk;
    else if (strcasecmp(name, "splash") == 0)      id = SfxId::Splash;
    else if (strcasecmp(name, "purr") == 0)        id = SfxId::Purr;
    else if (strcasecmp(name, "hurt") == 0)        id = SfxId::Hurt;
    else if (strcasecmp(name, "clear") == 0 || strcasecmp(name, "levelclear") == 0) id = SfxId::LevelClear;
    else if (strcasecmp(name, "victory") == 0)     id = SfxId::Victory;
    else if (strcasecmp(name, "hiss") == 0)        id = SfxId::Hiss;
    else if (strcasecmp(name, "quack") == 0)       id = SfxId::DuckQuack;
    else if (strcasecmp(name, "dry") == 0)         id = SfxId::DryOff;
    else if (strcasecmp(name, "stomp") == 0)       id = SfxId::Stomp;
    else if (strcasecmp(name, "worm") == 0)        id = SfxId::WormCatch;
    else if (strcasecmp(name, "rope") == 0)        id = SfxId::RopeGrab;
    else if (strcasecmp(name, "snuggles") == 0)    id = SfxId::Snuggles;
    else if (strcasecmp(name, "countdown") == 0)   id = SfxId::Countdown;
    else if (strcasecmp(name, "go") == 0)          id = SfxId::Go;
    else if (strcasecmp(name, "hop") == 0)         id = SfxId::Hop;
    else if (strcasecmp(name, "boost") == 0)       id = SfxId::Boost;
    else if (strcasecmp(name, "spin") == 0)        id = SfxId::SpinOut;
    else if (strcasecmp(name, "lap") == 0)         id = SfxId::Lap;
    else if (strcasecmp(name, "glider") == 0)      id = SfxId::Glider;
    else if (strcasecmp(name, "engine_blow") == 0) id = SfxId::EngineBlow;
    else if (strcasecmp(name, "cd_red") == 0)      id = SfxId::CdRed;
    else if (strcasecmp(name, "cd_yellow") == 0)   id = SfxId::CdYellow;
    else if (strcasecmp(name, "cheer") == 0)       id = SfxId::Cheer;
    else if (strcasecmp(name, "boo") == 0)         id = SfxId::Boo;
    else if (strcasecmp(name, "applause") == 0)    id = SfxId::Applause;
    else if (strcasecmp(name, "backfire") == 0)    id = SfxId::Backfire;
    else if (strcasecmp(name, "shift_pop") == 0)   id = SfxId::ShiftPop;
    else if (strcasecmp(name, "bov") == 0)           id = SfxId::Bov;
    else if (strcasecmp(name, "nos_hit") == 0)       id = SfxId::NosHit;
    else if (strcasecmp(name, "homing_launch") == 0) id = SfxId::HomingLaunch;
    else if (strcasecmp(name, "homing_warn") == 0)   id = SfxId::HomingWarn;
    else if (strcasecmp(name, "homing_track") == 0)  id = SfxId::HomingTrack;
    else if (strcasecmp(name, "bump") == 0)        id = SfxId::Stomp;
    else if (strcasecmp(name, "horn") == 0)        id = SfxId::Meow;
    else if (strcasecmp(name, "shield") == 0)      id = SfxId::Milk;
    else if (strcasecmp(name, "trick") == 0)       id = SfxId::Purr;
    return id;
}

void playOther(const char* name, float gain) {
    const SfxId id = name ? sfxByName(name) : SfxId::Count;
    if (id == SfxId::Count) return;
    std::lock_guard<std::mutex> lk(s_mtx);
    const Clip& cl = s_sfx[(size_t)id];
    if (!s_enabled || s_sfxLevel <= 0.01f || !cl.data || cl.len == 0) return;
    OtherSfx* slot = &s_others[0];
    for (OtherSfx& o : s_others) {
        if (!o.pcm) { slot = &o; break; }
        if (o.len - o.pos < slot->len - slot->pos) slot = &o;      // alles belegt: das am weitesten abgespielte weicht
    }
    *slot = { cl.data, cl.len, 0, (gain < 0.0f) ? 0.0f : ((gain > 1.0f) ? 1.0f : gain) };
}

void playByName(const char* name) {
    if (!name) return;
    const SfxId id = sfxByName(name);
    if (id == SfxId::Count) return;

    std::lock_guard<std::mutex> lk(s_mtx);
    if (!s_enabled || s_sfxLevel <= 0.01f) return;
    const Clip& cl = s_sfx[(size_t)id];
    if (cl.data && cl.len > 0) {
        s_sfxPtr = cl.data;
        s_sfxLen = cl.len;
        s_sfxPos = 0;
        if (id == SfxId::Victory || id == SfxId::Cheer || id == SfxId::Boo || id == SfxId::LevelClear) {
            s_bgmDuckRem = (size_t)(1.10f * kRate);
        } else if (id == SfxId::Go || id == SfxId::Lap || id == SfxId::CdRed || id == SfxId::CdYellow || id == SfxId::EngineBlow) {
            s_bgmDuckRem = (size_t)(0.65f * kRate);
        }
    }
}

void playTone(uint16_t freqHz, uint32_t durMs) {
    if (freqHz < 40 || durMs == 0) return;
    std::lock_guard<std::mutex> lk(s_mtx);
    if (!s_enabled || s_sfxLevel <= 0.01f) return;
    s_toneFreq = (float)freqHz;
    s_toneRem = (size_t)(((uint64_t)durMs * kRate) / 1000u);
    s_tonePh = 0.0f;
}

void playRawPcm(const int16_t* data, size_t samples, uint32_t rate, bool loop) {
    if (!data || samples == 0 || rate == 0) return;
    std::lock_guard<std::mutex> lk(s_mtx);
    if (!s_enabled || s_sfxLevel <= 0.01f) return;
    s_wavPtr  = data;
    s_wavLen  = samples;
    s_wavPos  = 0.0;
    s_wavStep = (double)rate / (double)kRate;
    s_wavLoop = loop;
    s_wavGain = levelGain(data, samples, rate, kLoudRace);
}

void mix(int16_t* out, size_t numSamples) {
    if (!out || numSamples == 0) return;
    std::lock_guard<std::mutex> lk(s_mtx);
    if (!s_enabled) {
        memset(out, 0, numSamples * sizeof(int16_t));
        return;
    }
    for (size_t i = 0; i < numSamples; i++) {
        int32_t acc = 0;
        if (s_bgmOn && s_bgmLevel > 0.01f) {
            const bool useCust = (s_bgmCustPcm && s_bgmCustLen > 1);
            const int16_t* bPcm = useCust ? s_bgmCustPcm : s_bgm.data;
            const size_t   bLen = useCust ? s_bgmCustLen : s_bgm.len;
            const uint32_t bRate = useCust ? s_bgmCustRate : kRate;
            if (bPcm && bLen > 1) {
                s_bgmCurTempo += (s_bgmTgtTempo - s_bgmCurTempo) * 0.0008f;
                const float duckTgt = (s_bgmDuckRem > 0) ? 0.42f : 1.0f;
                if (s_bgmDuckRem > 0) s_bgmDuckRem--;
                s_bgmDuckMul += (duckTgt - s_bgmDuckMul) * ((duckTgt < s_bgmDuckMul) ? 0.008f : 0.0012f);
                const size_t i0 = (size_t)s_bgmPosF;
                const size_t i1 = (i0 + 1 < bLen) ? (i0 + 1) : 0;
                const float frac = (float)(s_bgmPosF - (double)i0);
                const float samp = (float)bPcm[i0] * (1.0f - frac) + (float)bPcm[i1] * frac;
                const float bScale = (useCust ? 0.46f : 0.32f) * s_bgmLevel * s_bgmDuckMul;
                acc += (int32_t)lrintf(samp * bScale);
                s_bgmPosF += ((double)bRate / (double)kRate) * (double)s_bgmCurTempo;
                while (s_bgmPosF >= (double)bLen) s_bgmPosF -= (double)bLen;
            }
        }
        int fxCount = (s_sfxPtr ? 1 : 0) + (s_wavPtr ? 1 : 0);
        for (const OtherSfx& o : s_others) if (o.pcm) fxCount++;
        s_fxShare += (((fxCount > 1) ? 1.0f / sqrtf((float)fxCount) : 1.0f) - s_fxShare) * 0.004f;
        const float fxAmp = 0.95f * s_sfxLevel * s_fxShare;
        if (s_sfxPtr) {
            acc += (int32_t)lrintf((float)s_sfxPtr[s_sfxPos] * fxAmp);
            if (++s_sfxPos >= s_sfxLen) s_sfxPtr = nullptr;
        }
        for (OtherSfx& o : s_others) {
            if (!o.pcm) continue;
            acc += (int32_t)lrintf((float)o.pcm[o.pos] * (fxAmp * o.gain));
            if (++o.pos >= o.len) o.pcm = nullptr;
        }
        if (s_wavPtr) {
            const size_t wi = (size_t)s_wavPos;
            if (wi < s_wavLen) {
                acc += (int32_t)lrintf((float)s_wavPtr[wi] * (fxAmp * s_wavGain));
                s_wavPos += s_wavStep;
            }
            if ((size_t)s_wavPos >= s_wavLen) {
                if (s_wavLoop) s_wavPos = 0.0;
                else s_wavPtr = nullptr;
            }
        }
        if (s_toneRem > 0) {
            s_tonePh += s_toneFreq / (float)kRate;
            if (s_tonePh >= 1.0f) s_tonePh -= floorf(s_tonePh);
            acc += (int32_t)lrintf(sinf(6.2831853f * s_tonePh) * (9000.0f * s_sfxLevel));
            s_toneRem--;
        }
        if (s_rainHold > 0 || s_rainCur > 0.003f) acc += (int32_t)lrintf(rainSample());
        if (s_engActive && s_engLevel > 0.01f) {
            constexpr float kTwoPi  = 6.2831853f;
            constexpr float kHalfPi = 1.5707963f;
            const int k = (s_engKart < 1) ? 0 : ((s_engKart > kMaxEngBanks) ? (kMaxEngBanks - 1) : (s_engKart - 1));
            s_engPredRpm += s_engRpmRate;
            const float pMin = fmaxf(0.08f, s_engTargetRpm - 0.08f);
            const float pMax = fminf(1.16f, s_engTargetRpm + 0.09f);
            if (s_engPredRpm < pMin) s_engPredRpm = pMin;
            else if (s_engPredRpm > pMax) s_engPredRpm = pMax;
            s_engRpmRate *= 0.9996f;
            const bool isShiftJump = (s_engCurShift > 0.15f) || (fabsf(s_engPredRpm - s_engCurRpm) > 0.09f);
            const float rpmSlew = isShiftJump ? ((k == 0) ? 0.0065f : 0.0055f)
                                              : ((k == 0) ? 0.0020f : 0.0018f);
            s_engCurRpm   += (s_engPredRpm   - s_engCurRpm)   * rpmSlew;
            s_engCurLoad  += (s_engTargetLoad  - s_engCurLoad)  * 0.0045f;
            s_engCurBoost += (s_engTargetBoost - s_engCurBoost) * 0.0035f;
            s_engCurShift += (s_engTargetShift - s_engCurShift) * ((k == 0) ? 0.0220f
                             : ((k == kDuckBank && s_engTargetShift < s_engCurShift) ? 0.0010f : 0.0180f));   // Ente: Schnabel oeffnet sanft
            s_engCurTun   += (s_engTargetTun   - s_engCurTun)   * 0.0018f;
            s_engCurLim   += (s_engTargetLim   - s_engCurLim)   * 0.0200f;
            float rpm = s_engCurRpm;
            if (rpm < 0.08f) rpm = 0.08f;
            if (rpm > 1.16f) rpm = 1.16f;
            const float load  = (s_engCurLoad  < 0.0f) ? 0.0f : ((s_engCurLoad  > 1.0f) ? 1.0f : s_engCurLoad);
            const float boost = (s_engCurBoost < 0.0f) ? 0.0f : ((s_engCurBoost > 1.0f) ? 1.0f : s_engCurBoost);
            const float shift = (s_engCurShift < 0.0f) ? 0.0f : ((s_engCurShift > 1.0f) ? 1.0f : s_engCurShift);
            const float tun   = (s_engCurTun   < 0.0f) ? 0.0f : ((s_engCurTun   > 1.0f) ? 1.0f : s_engCurTun);
            const float lim   = (s_engCurLim   < 0.0f) ? 0.0f : ((s_engCurLim   > 1.0f) ? 1.0f : s_engCurLim);

            const EngineBand* bank = s_engBank[k];
            const bool hasSamples = (bank[0].pcm && bank[0].len > 1) ||
                                    (bank[1].pcm && bank[1].len > 1) ||
                                    (bank[2].pcm && bank[2].len > 1) ||
                                    (bank[3].pcm && bank[3].len > 1);

            float sig = 0.0f;
            if (hasSamples) {
                const float b0 = (bank[0].len > 1) ? bank[0].baseRpm : 0.18f;
                const float b1 = (bank[1].len > 1) ? bank[1].baseRpm : 0.44f;
                const float b2 = (bank[2].len > 1) ? bank[2].baseRpm : 0.72f;
                const float b3 = (bank[3].len > 1) ? bank[3].baseRpm : 1.00f;
                const float s01 = b0 + 0.15f * (b1 - b0), e01 = b1 - 0.15f * (b1 - b0);
                const float s12 = b1 + 0.15f * (b2 - b1), e12 = b2 - 0.15f * (b2 - b1);
                const float s23 = b2 + 0.15f * (b3 - b2), e23 = b3 - 0.15f * (b3 - b2);
                float d01 = e01 - s01; if (d01 < 0.04f) d01 = 0.04f;
                float d12 = e12 - s12; if (d12 < 0.04f) d12 = 0.04f;
                float d23 = e23 - s23; if (d23 < 0.04f) d23 = 0.04f;
                float u01 = (rpm - s01) / d01; if (u01 < 0.0f) u01 = 0.0f; else if (u01 > 1.0f) u01 = 1.0f;
                float u12 = (rpm - s12) / d12; if (u12 < 0.0f) u12 = 0.0f; else if (u12 > 1.0f) u12 = 1.0f;
                float u23 = (rpm - s23) / d23; if (u23 < 0.0f) u23 = 0.0f; else if (u23 > 1.0f) u23 = 1.0f;
                float w[4] = {
                    cosf(u01 * kHalfPi),
                    sinf(u01 * kHalfPi) * cosf(u12 * kHalfPi),
                    sinf(u12 * kHalfPi) * cosf(u23 * kHalfPi),
                    sinf(u23 * kHalfPi)
                };
                float wSum = 0.0f;
                for (int b = 0; b < 4; b++) {
                    if (!bank[b].pcm || bank[b].len < 2) w[b] = 0.0f;
                    wSum += w[b];
                }
                if (wSum > 0.0001f) {
                    const float invW = 1.0f / wSum;
                    for (int b = 0; b < 4; b++) {
                        const float wb = w[b] * invW;
                        if (wb > 0.001f) {
                            const EngineBand& eb = bank[b];
                            float ratio = rpm / eb.baseRpm;
                            if (ratio < 0.32f) ratio = 0.32f;
                            else if (ratio > 1.85f) ratio = 1.85f;
                            const float step = ratio * ((float)eb.rate / (float)kRate);
                            float p = s_engBandPos[b];
                            if (p >= (float)eb.len || p < 0.0f) p = fmodf(p, (float)eb.len);
                            if (p < 0.0f) p += (float)eb.len;
                            const size_t i0 = (size_t)p;
                            const size_t i1 = (i0 + 1 < eb.len) ? (i0 + 1) : 0;
                            const float frac = p - (float)i0;
                            const float samp = ((float)eb.pcm[i0] * (1.0f - frac) + (float)eb.pcm[i1] * frac) / 32768.0f;
                            sig += wb * samp;
                            p += step;
                            if (p >= (float)eb.len) p -= (float)eb.len;
                            s_engBandPos[b] = p;
                        }
                    }
                    if (k == kDuckBank) {
                        int lead = 0;
                        for (int b = 1; b < 4; b++) if (w[b] > w[lead]) lead = b;
                        const float phase = s_engBandPos[lead] / (float)bank[lead].len;
                        for (int b = 0; b < 4; b++) if (w[b] * invW <= 0.001f) s_engBandPos[b] = phase * (float)bank[b].len;
                    }
                }
                const float drv = (k == 0 || k == 1) ? (0.94f + 0.25f * load + 0.15f * boost)
                                : (k == 3)           ? (0.96f + 0.28f * load + 0.16f * boost)
                                                     : (0.95f + 0.26f * load + 0.16f * boost);
                sig = tanhf(sig * drv);
            } else {
                const float f = 48.0f + rpm * 110.0f;
                s_engFbPh += f / (float)kRate;
                if (s_engFbPh >= 1.0f) s_engFbPh -= floorf(s_engFbPh);
                const float ww = kTwoPi * s_engFbPh;
                sig = tanhf((0.35f * sinf(ww) + 0.18f * sinf(2.0f * ww)) * (0.9f + 0.5f * load)) * 0.45f;
            }

            // Offener 1-Pol-Filter (F1 V10 10500 Hz, GT 6-Zyl 10200 Hz, Karton-Moped 10000 Hz, Buggy V8 9800 Hz)
            const float fcBase = (k == 0) ? (1800.0f + rpm * 4200.0f + load * 4500.0f + boost * 1200.0f)
                               : (k == 1) ? (1600.0f + rpm * 3800.0f + load * 4400.0f + boost * 1200.0f)
                               : (k == 3) ? (1400.0f + rpm * 3600.0f + load * 4200.0f + boost * 1400.0f)
                                          : (1500.0f + rpm * 3700.0f + load * 4200.0f + boost * 1300.0f);
            const float fcMax  = (k == 0) ? 10500.0f : ((k == 1) ? 10200.0f : ((k == 3) ? 9800.0f : 10000.0f));
            const bool  duck  = (k == kDuckBank);
            const float fcMin = duck ? 260.0f : 650.0f;
            float fc = fcBase * (1.0f - (duck ? 0.96f : 0.56f) * shift);
            if (fc < fcMin) fc = fcMin;
            if (fc > fcMax)  fc = fcMax;
            const float a = (kTwoPi * fc) / (kTwoPi * fc + (float)kRate);
            s_engLp1 += a * (sig - s_engLp1);

            // Drehzahlbegrenzer (15.5 Hz Rat-tat-tat)
            float limGain = 1.0f;
            if (lim > 0.05f) {
                s_engLimPh += 15.5f / (float)kRate;
                if (s_engLimPh >= 1.0f) s_engLimPh -= 1.0f;
                limGain = 1.0f - lim * ((s_engLimPh < 0.38f) ? 0.72f : 0.0f);
            } else {
                s_engLimPh = 0.0f;
            }

            s_engCurAir += (s_engTargetAir - s_engCurAir) * 0.0020f;
            const float env = (0.64f + 0.32f * load + 0.16f * boost) * (1.0f - (duck ? 0.96f : 0.62f) * shift) * limGain * (1.0f - AIR_ENGINE_CUT * s_engCurAir);
            float out = s_engLp1 * env;

            // Fahrtwind im Flug, staerker im Sturzflug. Zwei Tiefpaesse nacheinander: ein tiefes Wehen, kein Zischen wie Regen
            if (s_engCurAir > 0.01f) {
                s_engWindRng = s_engWindRng * 1664525u + 1013904223u;
                const float wn = ((float)((int32_t)(s_engWindRng >> 16) - 32768)) / 32768.0f;
                const float wFc = 260.0f + s_engCurAir * 420.0f;
                const float wA  = (kTwoPi * wFc) / (kTwoPi * wFc + (float)kRate);
                s_engWindLp1 += wA * (wn - s_engWindLp1);
                s_engWindLp2 += wA * (s_engWindLp1 - s_engWindLp2);
                out += s_engWindLp2 * (WIND_GAIN * s_engCurAir);
            }

            // Alle 4 Karts nutzen echte Aufnahmen — kein synthetisches Kompressor-Brummen mehr.
            (void)s_engTurboPh;

            // Tunnel-Slapback-Echo (~35 ms)
            const float delayed = s_tunBuf[s_tunIdx];
            if (tun > 0.01f) {
                const float sMix = out + delayed * (0.34f * tun);
                float fb = out + delayed * 0.22f;
                if (fb > 0.95f) fb = 0.95f; else if (fb < -0.95f) fb = -0.95f;
                s_tunBuf[s_tunIdx] = fb;
                out = sMix;
            } else {
                s_tunBuf[s_tunIdx] = 0.0f;
            }
            if (++s_tunIdx >= kTunBufLen) s_tunIdx = 0;

            s_engMix += (s_engMixTarget - s_engMix) * 0.0035f;
            out *= s_engMix;

            const float engAmp = kEngineAmp * s_engLevel;
            float rivalSum = 0.0f;
            for (int ri = 0; ri < kMaxRivals; ri++) {
                RivalVoice& rv = s_rivals[ri];
                if (!rv.active && rv.curGain < 0.002f) continue;
                rv.curRpm  += (rv.tgtRpm  - rv.curRpm)  * 0.0040f;
                rv.curGain += (rv.tgtGain - rv.curGain) * 0.0035f;
                rv.curDop  += (rv.tgtDop  - rv.curDop)  * 0.0035f;
                if (rv.curGain < 0.002f) continue;
                const int rk = (rv.kart < 1) ? 0 : ((rv.kart > kMaxEngBanks) ? (kMaxEngBanks - 1) : (rv.kart - 1));
                const EngineBand* rbank = s_engBank[rk];
                const bool rHas = (rbank[0].pcm && rbank[0].len > 1) ||
                                  (rbank[1].pcm && rbank[1].len > 1) ||
                                  (rbank[2].pcm && rbank[2].len > 1) ||
                                  (rbank[3].pcm && rbank[3].len > 1);
                float rRpm = rv.curRpm;
                if (rRpm < 0.12f) rRpm = 0.12f;
                if (rRpm > 1.15f) rRpm = 1.15f;
                float rSig = 0.0f;
                if (rHas) {
                    int bestA = -1, bestB = -1;
                    float dA = 9.0f, dB = 9.0f;
                    for (int b = 0; b < 4; b++) {
                        if (!rbank[b].pcm || rbank[b].len < 2) continue;
                        const float db = fabsf(rRpm - rbank[b].baseRpm);
                        if (db < dA) { bestB = bestA; dB = dA; bestA = b; dA = db; }
                        else if (db < dB) { bestB = b; dB = db; }
                    }
                    if (bestA >= 0) {
                        const float wA = (bestB >= 0) ? (dB / fmaxf(0.001f, dA + dB)) : 1.0f;
                        const float wB = (bestB >= 0) ? (1.0f - wA) : 0.0f;
                        const int idxs[2] = { bestA, bestB };
                        const float ws[2] = { wA, wB };
                        for (int h = 0; h < 2; h++) {
                            const int b = idxs[h];
                            if (b < 0 || ws[h] < 0.02f) continue;
                            const EngineBand& eb = rbank[b];
                            float ratio = (rRpm / eb.baseRpm) * rv.curDop;
                            if (ratio < 0.28f) ratio = 0.28f;
                            else if (ratio > 2.05f) ratio = 2.05f;
                            const float step = ratio * ((float)eb.rate / (float)kRate);
                            float p = rv.bandPos[b];
                            if (p >= (float)eb.len || p < 0.0f) p = fmodf(p, (float)eb.len);
                            if (p < 0.0f) p += (float)eb.len;
                            const size_t i0 = (size_t)p;
                            const size_t i1 = (i0 + 1 < eb.len) ? (i0 + 1) : 0;
                            const float frac = p - (float)i0;
                            const float samp = ((float)eb.pcm[i0] * (1.0f - frac) + (float)eb.pcm[i1] * frac) / 32768.0f;
                            rSig += ws[h] * samp;
                            p += step;
                            if (p >= (float)eb.len) p -= (float)eb.len;
                            rv.bandPos[b] = p;
                        }
                    }
                } else {
                    const float f = (46.0f + rRpm * 106.0f) * rv.curDop;
                    rv.fbPh += f / (float)kRate;
                    if (rv.fbPh >= 1.0f) rv.fbPh -= floorf(rv.fbPh);
                    rSig = sinf(kTwoPi * rv.fbPh) * 0.28f;
                }
                const float rFc = 1150.0f + rv.curGain * 5200.0f;
                const float rA  = (kTwoPi * rFc) / (kTwoPi * rFc + (float)kRate);
                rv.lp1 += rA * (rSig - rv.lp1);
                rivalSum += rv.lp1 * rv.curGain;
            }
            if (rivalSum != 0.0f) {
                out = tanhf((out + rivalSum * 1.15f) * 0.96f);
            }
            acc += (int32_t)lrintf(out * engAmp);
        }
        if (acc > 32767) acc = 32767;
        else if (acc < -32768) acc = -32768;
        out[i] = (int16_t)acc;
    }
}

} // namespace LelaHostAudio
