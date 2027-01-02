#pragma once
// ==============================================================================
// LolaGameAudio - Eigener PSRAM-PCM-Synthesizer (BGM-Loop + 11 Comic-SFX)
// ==============================================================================
// Nutzt die dedizierten M5.Speaker-Kanaele 2 (BGM-Loop) und 3 (Comic-SFX),
// komplett entkoppelt von UI-Klick-Drosselung (playToneI2S) und muteUI.
// Lautstaerke folgt direkt dem Master-Regler (volMaster / muteMaster) und
// dem In-Game-Mute-Schalter.
// ==============================================================================

#include "AudioStreamLogic.h"
#include "GameMem.h"
#include "SharedData.h"
#include <Arduino.h>
#include <M5Unified.h>
#include <esp_heap_caps.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

namespace LolaAudio {

enum class SfxId : uint8_t {
    Click = 0,
    Jump,
    Meow,
    Salmon,
    KibbleSnooty,
    Milk,
    Splash,
    Purr,
    Hurt,
    LevelClear,
    Victory,
    Hiss,
    DuckQuack,
    DryOff,
    Stomp,
    WormCatch,
    RopeGrab,
    Snuggles,
    Countdown,
    Go,
    Hop,
    Boost,
    SpinOut,
    Lap,
    Glider,
    EngineBlow,
    CdRed,
    CdYellow,
    Cheer,
    Boo,
    Applause,
    Backfire,
    ShiftPop,
    Bov,
    NosHit,
    HomingLaunch,
    HomingWarn,
    HomingTrack,
    Count
};

static constexpr uint32_t kRate   = 22050;
static constexpr int      kBgmCh  = 2;
static constexpr int      kSfxCh  = 3;
static constexpr int      kEngCh  = 4;
static constexpr float    ENG_CH_VOL = 66.0f;   // Anteil des Motorkanals an der Gesamtlautstaerke (%)
static constexpr size_t   kEngBufSamples = 1024;
static constexpr int      kEngBufCount   = 3;      // Motorpuffer im Wechsel (M5.Speaker haelt bis zu zwei in der Schlange)

struct Clip {
    int16_t* data = nullptr;
    size_t   len  = 0;
};

static Clip     s_bgm;
static const int16_t* s_bgmCustPcm  = nullptr;   // eigene Musik des Spiels: entweder mit 16 Bit ...
static const int8_t*  s_bgmCustPcm8 = nullptr;   // ... oder mit 8 Bit (GameBgm8.h)
static size_t         s_bgmCustLen  = 0;
static uint32_t       s_bgmCustRate = kRate;
static float          s_bgmTempo    = 1.0f;
static Clip     s_sfx[(size_t)SfxId::Count];
static bool     s_inited       = false;
static bool     s_bgmPlaying   = false;
static int      s_lastMaster   = -1;
static bool     s_lastMuteM    = false;
static bool     s_lastEnabled  = true;
static uint32_t s_lastSfxLogMs = 0;

// Continuous 4-Band Multi-RPM sample-based combustion engine synth (channel kEngCh = 4, 3-buffer ring)
struct EngineBand {
    const int16_t* pcm     = nullptr;
    size_t         len     = 0;
    uint32_t       rate    = 22050;
    float          baseRpm = 0.5f;
    float          gain    = 1.0f;   // gleicht die Lautheit an (loudnessGain)
};
static constexpr size_t kTunBufLen = 768; // ~35 ms slapback echo @ 22050 Hz
static constexpr int    kMaxRivals = 2;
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
static uint64_t   s_engLastUs      = 0;
static bool       s_engHasUs       = false;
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
static float      s_engWindLp1     = 0.0f;
static float      s_engWindLp2     = 0.0f;
static uint32_t   s_engWindRng     = 0xA1B2C3D4u;
static float      s_engFbPh        = 0.0f;
static float      s_engTurboPh     = 0.0f;
static float      s_engLimPh       = 0.0f;
static float      s_engLp1         = 0.0f;
// Die beiden Puffer unten werden erst in init() angelegt (PSRAM, siehe GameMem.h):
// als feste Felder kosteten sie 9,2 KB internes SRAM - und das doppelt, weil
// diese Datei in zwei Uebersetzungseinheiten eingebunden ist.
static float*     s_tunBuf         = nullptr;   // kTunBufLen Werte (Tunnel-Echo)
static size_t     s_tunIdx         = 0;
static float      s_bgmLevel       = 0.70f;
static float      s_engLevel       = 0.70f;
static float      s_sfxLevel       = 0.70f;
static int16_t  (*s_engBuf)[kEngBufSamples] = nullptr;   // kEngBufCount Puffer im Wechsel
static int        s_engFlip        = 0;

static inline int16_t clamp16(float v) {
    if (v >  0.98f) v =  0.98f;
    if (v < -0.98f) v = -0.98f;
    return (int16_t)lrintf(v * 32767.0f);
}

static inline int16_t* allocPcm(size_t samples) {
    const size_t bytes = samples * sizeof(int16_t);
    int16_t* p = (int16_t*)heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!p) p = (int16_t*)malloc(bytes);
    if (p) memset(p, 0, bytes);
    return p;
}

static inline void edgeFade(int16_t* buf, size_t len, float fadeMs = 6.0f) {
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

        lp += 0.22f * (out - lp);
        buf[i] = clamp16(lp * 0.85f);
    }
    edgeFade(buf, total, 14.0f);
    s_bgm.data = buf;
    s_bgm.len  = total;
}

static void buildWarmClick() {
    static constexpr float durS = 0.038f;
    const size_t n = (size_t)(durS * kRate);
    int16_t* buf = allocPcm(n);
    if (!buf) return;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        ph += (520.0f - 180.0f * u) / (float)kRate;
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
        ph1 += (240.0f + 380.0f * (1.0f - (1.0f - u) * (1.0f - u))) / (float)kRate;
        if (ph1 >= 1.0f) ph1 -= floorf(ph1);
        ph2 += (120.0f - 45.0f * u) / (float)kRate;
        if (ph2 >= 1.0f) ph2 -= floorf(ph2);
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
        if (trillHz > 0.0f) {
            env *= 0.62f + 0.38f * sinf(6.2831853f * trillHz * ((float)i / (float)kRate));
        }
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
    // Ausdrucksstarkes Comic-"Mrrp-Miau!" inspiriert von BootJingle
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
        const float s = sinf(w) + 0.42f * sinf(2.0f * w) + 0.16f * sinf(3.0f * w);
        buf[i] = clamp16(0.55f * env * s);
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
    float lp = 0.0f;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        lp = lp * 0.78f + white * 0.22f;
        const float pf = 440.0f - 220.0f * u;
        ph += pf / (float)kRate;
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
    float prev = 0.0f;
    float ph = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float u = (float)i / (float)n;
        rng = rng * 1664525u + 1013904223u;
        const float white = ((float)((int32_t)(rng >> 16) - 32768)) / 32768.0f;
        const float hp = white - 0.82f * prev;
        prev = white;
        const float f = 420.0f - 180.0f * u;
        ph += f / (float)kRate;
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
        const float f = 190.0f - 145.0f * sqrtf(u);
        ph += f / (float)kRate;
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
        const float f1 = 235.0f - 95.0f * u + vib;
        const float f2 = 342.0f - 155.0f * u - vib * 0.7f;
        ph1 += f1 / (float)kRate;
        ph2 += f2 / (float)kRate;
        if (ph1 >= 1.0f) ph1 -= floorf(ph1);
        if (ph2 >= 1.0f) ph2 -= floorf(ph2);
        const float env = fminf(1.0f, u / 0.10f) * powf(1.0f - u, 0.55f);
        const float w1 = 6.2831853f * ph1;
        const float w2 = 6.2831853f * ph2;
        const float s1 = sinf(w1) + 0.35f * sinf(2.0f * w1) + 0.15f * sinf(3.0f * w1);
        const float s2 = sinf(w2) + 0.30f * sinf(2.0f * w2);
        buf[i] = clamp16(0.42f * env * (s1 + 0.65f * s2));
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
        const float bp = (white - 0.55f * prev);
        prev = white;
        lp = lp * 0.62f + bp * 0.38f;
        // Multiple staggered clap envelopes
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

// ------------------------------------------------------------------------------
// Motorklang. Alles, was sich nur langsam aendert (Drehzahl, Mischung der Aufnahmen,
// Filter, Huellkurven), wird je Block von 16 Werten (0,7 ms) einmal berechnet; pro Wert
// bleiben nur Auslesen, Mischen und Filtern. Vorher liefen dort je Wert sechs
// Winkelfunktionen und zwei tanh: 8 ms Rechenzeit je Puffer auf dem Tab5.
// ------------------------------------------------------------------------------
static constexpr size_t kCtl = 16;

// Glaettungsfaktor je Wert -> Faktor je Block: 1 - (1 - k)^16, fuer kleine k ausreichend genau
static constexpr float ctlSlew(float k) {
    return (float)kCtl * k * (1.0f - 7.5f * k * (1.0f - 4.67f * k));
}

static inline float clampf(float v, float lo, float hi) { return (v < lo) ? lo : ((v > hi) ? hi : v); }

// Weiche Begrenzung, sehr nah an tanh, ohne Bibliotheksaufruf
static inline float softClip(float x) {
    if (x > 3.0f) return 1.0f;
    if (x < -3.0f) return -1.0f;
    const float x2 = x * x;
    return x * (27.0f + x2) / (27.0f + 9.0f * x2);
}

static inline float lowpassCoef(float fc) {
    const float w = 6.2831853f * fc;
    return w / (w + (float)kRate);
}

// ------------------------------------------------------------------------------
// Gleiche Lautheit fuer alle Motoraufnahmen
// ------------------------------------------------------------------------------
// Die Dateien haben denselben Gesamtpegel, aber ganz verschiedene Klangfarben: der Buggy brummt,
// der Klassik-Flitzer und der Saug-Jet kreischen. Ohr und kleiner Lautsprecher geben Baesse kaum
// weiter, deshalb klangen die hellen Motoren bis zu 15 dB lauter. Gemessen wird darum nur, was
// oberhalb von etwa 500 Hz liegt (zwei Hochpaesse), und auf LOUD_TARGET gebracht.
static constexpr float LOUD_TARGET   = 0.050f;
static constexpr float RIVAL_MIX     = 0.50f;  // direkt neben uns bleibt ein Gegner rund 7 dB unter dem eigenen Motor
static constexpr float WIND_GAIN     = 0.15f;  // Fahrtwind im Flug: hoerbar, aber leiser als der Motor
static constexpr float AIR_ENGINE_CUT = 0.35f; // so viel leiser wird der eigene Motor im Flug

static float loudnessGain(const int16_t* pcm, size_t n, uint32_t rate) {
    if (!pcm || n < 64 || rate == 0) return 1.0f;
    const float a1 = 1.0f - expf(-6.2831853f * 500.0f / (float)rate);
    const float a2 = 1.0f - expf(-6.2831853f * 600.0f / (float)rate);
    float l1 = 0.0f, l2 = 0.0f, sum = 0.0f;
    for (size_t i = 0; i < n; i++) {
        const float x = (float)pcm[i] * (1.0f / 32768.0f);
        l1 += a1 * (x - l1);
        const float y = x - l1;
        l2 += a2 * (y - l2);
        sum += (y - l2) * (y - l2);
    }
    const float rms  = sqrtf(sum / (float)n);
    const float gain = LOUD_TARGET / ((rms > 0.001f) ? rms : 0.001f);
    return (gain < 0.25f) ? 0.25f : ((gain > 1.30f) ? 1.30f : gain);
}

static bool bankHasSamples(const EngineBand* bank) {
    for (int b = 0; b < 4; b++) if (bank[b].pcm && bank[b].len > 1) return true;
    return false;
}

// Addiert eine Aufnahme in Endlosschleife, Lautstaerke laeuft linear von g0 nach g1
static void addLoop(float* acc, size_t n, const EngineBand& eb, float& pos, float step, float g0, float g1) {
    const float len = (float)eb.len;
    float p = pos;
    if (!(p >= 0.0f && p < len)) p = 0.0f;
    const float dg = (g1 - g0) / (float)n;
    float g = g0;
    const int16_t* pcm = eb.pcm;
    for (size_t i = 0; i < n; i++) {
        const size_t i0 = (size_t)p;
        const size_t i1 = (i0 + 1 < eb.len) ? (i0 + 1) : 0;
        const float s0 = (float)pcm[i0];
        acc[i] += g * (s0 + ((float)pcm[i1] - s0) * (p - (float)i0));
        g += dg;
        p += step;
        if (p >= len) p -= len;
    }
    pos = p;
}

// Anteile der vier Aufnahmen bei dieser Drehzahl (gleiche Leistung beim Ueberblenden)
static void engineWeights(const EngineBand* bank, float rpm, float w[4]) {
    constexpr float kHalfPi = 1.5707963f;
    static constexpr float kDefBase[4] = { 0.18f, 0.44f, 0.72f, 1.00f };
    float base[4], u[3];
    for (int b = 0; b < 4; b++) base[b] = (bank[b].len > 1) ? bank[b].baseRpm : kDefBase[b];
    for (int b = 0; b < 3; b++) {
        const float span = base[b + 1] - base[b];
        const float width = fmaxf(0.04f, 0.70f * span);
        u[b] = clampf((rpm - (base[b] + 0.15f * span)) / width, 0.0f, 1.0f) * kHalfPi;
    }
    w[0] = cosf(u[0]);
    w[1] = sinf(u[0]) * cosf(u[1]);
    w[2] = sinf(u[1]) * cosf(u[2]);
    w[3] = sinf(u[2]);
    float sum = 0.0f;
    for (int b = 0; b < 4; b++) {
        if (!bank[b].pcm || bank[b].len < 2) w[b] = 0.0f;
        sum += w[b];
    }
    const float inv = (sum > 0.0001f) ? 1.0f / sum : 0.0f;
    for (int b = 0; b < 4; b++) w[b] *= inv;
}

// Ein Gegnermotor (Distanz-Daempfung + Doppler, nutzt dieselben Aufnahmen)
static void addRival(RivalVoice& rv, float* sum, size_t n) {
    if (!rv.active && rv.curGain < 0.002f) return;
    rv.curRpm  += (rv.tgtRpm  - rv.curRpm)  * ctlSlew(0.0040f);
    rv.curGain += (rv.tgtGain - rv.curGain) * ctlSlew(0.0035f);
    rv.curDop  += (rv.tgtDop  - rv.curDop)  * ctlSlew(0.0035f);
    if (rv.curGain < 0.002f) return;
    const int rk = (rv.kart < 1) ? 0 : ((rv.kart > kMaxEngBanks) ? (kMaxEngBanks - 1) : (rv.kart - 1));
    const EngineBand* bank = s_engBank[rk];
    const float rpm = clampf(rv.curRpm, 0.12f, 1.15f);
    float sig[kCtl] = {};
    if (bankHasSamples(bank)) {
        // Nur die zwei naechstgelegenen Aufnahmen
        int bestA = -1, bestB = -1;
        float dA = 9.0f, dB = 9.0f;
        for (int b = 0; b < 4; b++) {
            if (!bank[b].pcm || bank[b].len < 2) continue;
            const float d = fabsf(rpm - bank[b].baseRpm);
            if (d < dA)      { bestB = bestA; dB = dA; bestA = b; dA = d; }
            else if (d < dB) { bestB = b; dB = d; }
        }
        const float wA = (bestB >= 0) ? (dB / fmaxf(0.001f, dA + dB)) : 1.0f;
        const int   idx[2] = { bestA, bestB };
        const float ws[2]  = { wA, 1.0f - wA };
        for (int h = 0; h < 2; h++) {
            if (idx[h] < 0 || ws[h] < 0.02f) continue;
            const EngineBand& eb = bank[idx[h]];
            const float ratio = clampf((rpm / eb.baseRpm) * rv.curDop, 0.28f, 2.05f);
            const float g = ws[h] * eb.gain / 32768.0f;
            addLoop(sig, n, eb, rv.bandPos[idx[h]], ratio * ((float)eb.rate / (float)kRate), g, g);
        }
    } else {
        const float inc = (46.0f + rpm * 106.0f) * rv.curDop / (float)kRate;
        for (size_t i = 0; i < n; i++) {
            rv.fbPh += inc;
            if (rv.fbPh >= 1.0f) rv.fbPh -= 1.0f;
            sig[i] = sinf(6.2831853f * rv.fbPh) * 0.28f;
        }
    }
    const float a = lowpassCoef(1150.0f + rv.curGain * 5200.0f);
    for (size_t i = 0; i < n; i++) {
        rv.lp1 += a * (sig[i] - rv.lp1);
        sum[i] += rv.lp1 * rv.curGain;
    }
}

static void renderEngineSamples(int16_t* dst, size_t total) {
    const int k = (s_engKart < 1) ? 0 : ((s_engKart > kMaxEngBanks) ? (kMaxEngBanks - 1) : (s_engKart - 1));
    const EngineBand* bank = s_engBank[k];
    const bool hasSamples = bankHasSamples(bank);
    static float s_w[4]    = {};      // Anteile und Pegel des vorigen Blocks: Uebergaenge ohne Knacken
    static float s_env     = 0.0f;
    for (size_t at = 0; at < total; at += kCtl) {
        const size_t n = (total - at < kCtl) ? (total - at) : kCtl;

        // --- 1) Langsame Groessen nachfuehren ---
        s_engPredRpm = clampf(s_engPredRpm + s_engRpmRate * (float)n,
                              fmaxf(0.08f, s_engTargetRpm - 0.08f), fminf(1.16f, s_engTargetRpm + 0.09f));
        s_engRpmRate *= 1.0f - ctlSlew(0.0004f);
        const bool isShiftJump = (s_engCurShift > 0.15f) || (fabsf(s_engPredRpm - s_engCurRpm) > 0.09f);
        const float rpmSlew = isShiftJump ? ((k == 0) ? ctlSlew(0.0065f) : ctlSlew(0.0055f))
                                          : ((k == 0) ? ctlSlew(0.0020f) : ctlSlew(0.0018f));
        s_engCurRpm   += (s_engPredRpm     - s_engCurRpm)   * rpmSlew;
        s_engCurLoad  += (s_engTargetLoad  - s_engCurLoad)  * ctlSlew(0.0045f);
        s_engCurBoost += (s_engTargetBoost - s_engCurBoost) * ctlSlew(0.0035f);
        s_engCurShift += (s_engTargetShift - s_engCurShift) * ((k == 0) ? ctlSlew(0.0220f)
                         : ((k == kDuckBank && s_engTargetShift < s_engCurShift) ? ctlSlew(0.0010f) : ctlSlew(0.0180f)));   // Ente: Schnabel oeffnet sanft
        s_engCurTun   += (s_engTargetTun   - s_engCurTun)   * ctlSlew(0.0018f);
        s_engCurLim   += (s_engTargetLim   - s_engCurLim)   * ctlSlew(0.0200f);
        s_engCurAir   += (s_engTargetAir   - s_engCurAir)   * ctlSlew(0.0020f);

        const float rpm   = clampf(s_engCurRpm,   0.08f, 1.16f);
        const float load  = clampf(s_engCurLoad,  0.0f, 1.0f);
        const float boost = clampf(s_engCurBoost, 0.0f, 1.0f);
        const float shift = clampf(s_engCurShift, 0.0f, 1.0f);
        const float tun   = clampf(s_engCurTun,   0.0f, 1.0f);
        const float lim   = clampf(s_engCurLim,   0.0f, 1.0f);

        // --- 2) Aufnahmen mischen (ohne Aufnahmen: einfacher Ersatzton) ---
        float sig[kCtl] = {};
        if (hasSamples) {
            const float drv = (k == 0 || k == 1) ? (0.94f + 0.25f * load + 0.15f * boost)
                            : (k == 3)           ? (0.96f + 0.28f * load + 0.16f * boost)
                                                 : (0.95f + 0.26f * load + 0.16f * boost);
            float w[4];
            engineWeights(bank, rpm, w);
            for (int b = 0; b < 4; b++) {
                w[b] *= drv * bank[b].gain / 32768.0f;
                if (w[b] > 1e-8f || s_w[b] > 1e-8f) {
                    if (bank[b].pcm && bank[b].len > 1) {
                        const float ratio = clampf(rpm / bank[b].baseRpm, 0.32f, 1.85f);
                        addLoop(sig, n, bank[b], s_engBandPos[b], ratio * ((float)bank[b].rate / (float)kRate), s_w[b], w[b]);
                    }
                }
                s_w[b] = w[b];
            }
            if (k == kDuckBank) {
                int lead = 0;
                for (int b = 1; b < 4; b++) if (w[b] > w[lead]) lead = b;
                const float phase = (bank[lead].len > 0) ? s_engBandPos[lead] / (float)bank[lead].len : 0.0f;
                for (int b = 0; b < 4; b++) if (w[b] <= 1e-8f) s_engBandPos[b] = phase * (float)bank[b].len;
            }
            for (size_t i = 0; i < n; i++) sig[i] = softClip(sig[i]);
        } else {
            const float inc = (48.0f + rpm * 110.0f) / (float)kRate;
            for (size_t i = 0; i < n; i++) {
                s_engFbPh += inc;
                if (s_engFbPh >= 1.0f) s_engFbPh -= 1.0f;
                const float ww = 6.2831853f * s_engFbPh;
                sig[i] = softClip((0.35f * sinf(ww) + 0.18f * sinf(2.0f * ww)) * (0.9f + 0.5f * load)) * 0.45f;
            }
        }

        // --- 3) Offener 1-Pol-Filter (F1 V10 10500 Hz, GT 6-Zyl 10200 Hz, Karton-Moped 10000 Hz, Buggy V8 9800 Hz) ---
        const float fcBase = (k == 0) ? (1800.0f + rpm * 4200.0f + load * 4500.0f + boost * 1200.0f)
                           : (k == 1) ? (1600.0f + rpm * 3800.0f + load * 4400.0f + boost * 1200.0f)
                           : (k == 3) ? (1400.0f + rpm * 3600.0f + load * 4200.0f + boost * 1400.0f)
                                      : (1500.0f + rpm * 3700.0f + load * 4200.0f + boost * 1300.0f);
        const float fcMax  = (k == 0) ? 10500.0f : ((k == 1) ? 10200.0f : ((k == 3) ? 9800.0f : 10000.0f));
        const bool  duck = (k == kDuckBank);
        const float a = lowpassCoef(clampf(fcBase * (1.0f - (duck ? 0.96f : 0.56f) * shift), duck ? 260.0f : 650.0f, fcMax));

        // --- 4) Drehzahlbegrenzer (15.5 Hz Rat-tat-tat) und Huellkurve ---
        float limGain = 1.0f;
        if (lim > 0.05f) {
            s_engLimPh += 15.5f * (float)n / (float)kRate;
            if (s_engLimPh >= 1.0f) s_engLimPh -= 1.0f;
            if (s_engLimPh < 0.38f) limGain = 1.0f - lim * 0.72f;
        } else {
            s_engLimPh = 0.0f;
        }
        const float env = (0.64f + 0.32f * load + 0.16f * boost) * (1.0f - (duck ? 0.96f : 0.62f) * shift) * limGain * (1.0f - AIR_ENGINE_CUT * s_engCurAir);
        const float dEnv = (env - s_env) / (float)n;

        // --- 5) Gegner ---
        float rivals[kCtl] = {};
        for (int ri = 0; ri < kMaxRivals; ri++) addRival(s_rivals[ri], rivals, n);

        // --- 6) Ausgabe: Filter, Fahrtwind im Flug, Tunnel-Echo (~35 ms), Gegner dazu ---
        const bool  wind  = s_engCurAir > 0.01f;
        const float windA = wind ? lowpassCoef(480.0f + s_engCurAir * 1350.0f) : 0.0f;
        const float windG = WIND_GAIN * s_engCurAir;
        const float echo  = 0.34f * tun;
        for (size_t i = 0; i < n; i++) {
            s_engLp1 += a * (sig[i] - s_engLp1);
            s_env += dEnv;
            float out = s_engLp1 * s_env;
            if (wind) {
                s_engWindRng = s_engWindRng * 1664525u + 1013904223u;
                const float wn = (float)((int32_t)(s_engWindRng >> 16) - 32768) * (1.0f / 32768.0f);
                s_engWindLp1 += windA * (wn - s_engWindLp1);
                s_engWindLp2 += (windA * 0.42f) * (wn - s_engWindLp2);
                out += (s_engWindLp1 - s_engWindLp2) * windG;
            }
            if (tun > 0.01f) {
                const float delayed = s_tunBuf[s_tunIdx];
                s_tunBuf[s_tunIdx] = clampf(out + delayed * 0.22f, -0.95f, 0.95f);
                out += delayed * echo;
            } else {
                s_tunBuf[s_tunIdx] = 0.0f;
            }
            if (++s_tunIdx >= kTunBufLen) s_tunIdx = 0;
            if (rivals[i] != 0.0f) out = softClip((out + rivals[i] * RIVAL_MIX) * 0.96f);
            dst[at + i] = clamp16(out * 0.68f);
        }
        s_env = env;
    }
}

// Legt Tunnel-Echo und Motorpuffer einmalig an. false, wenn kein Speicher da ist.
static bool ensureEngineBuffers() {
    if (!s_engBuf) {
        // Ein Block fuer alle Puffer; der Zeiger auf die Zeilen haelt die Schreibweise s_engBuf[i].
        s_engBuf = reinterpret_cast<int16_t (*)[kEngBufSamples]>(
            GameMem_NewPsram<int16_t>((size_t)kEngBufCount * kEngBufSamples));
    }
    return GameMem_Ensure(s_tunBuf, kTunBufLen) && s_engBuf != nullptr;
}

// Tunnel-Echo leeren (bei Stopp und Kartwechsel).
static void clearTunnelEcho() {
    if (s_tunBuf) memset(s_tunBuf, 0, kTunBufLen * sizeof(float));
    s_tunIdx = 0;
}

// Messwerte fuer das Ruckler-Protokoll: Rechenzeit des Motorklangs und leergelaufene Warteschlangen
static uint32_t s_engRenderUs  = 0;
static uint32_t s_engUnderruns = 0;
static bool     s_engWasFed    = false;
static uint32_t takeEngineUs()  { const uint32_t v = s_engRenderUs;  s_engRenderUs  = 0; return v; }
static uint32_t takeUnderruns() { const uint32_t v = s_engUnderruns; s_engUnderruns = 0; return v; }

static void pumpEngineLocked(int sfxVol) {
    if (!s_engActive || sfxVol <= 0 || s_engLevel <= 0.01f) return;
    if (!s_engBuf || !s_tunBuf) return;   // ohne Puffer kein Motorklang (init() gescheitert)
    const int engVol = max(1, (sfxVol * (int)lrintf(ENG_CH_VOL * s_engLevel)) / 100);
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kEngCh, engVol);
    if (M5.Speaker.isPlaying(kEngCh) == 0 && s_engWasFed) s_engUnderruns++;
    while (M5.Speaker.isPlaying(kEngCh) < 2) {
        s_engWasFed = true;
        int16_t* buf = s_engBuf[s_engFlip];
        s_engFlip = (s_engFlip + 1) % kEngBufCount;
        const uint32_t t0 = micros();
        renderEngineSamples(buf, kEngBufSamples);
        s_engRenderUs += micros() - t0;
        M5.Speaker.playRaw(buf, kEngBufSamples, kRate, false, 1, kEngCh, false);
    }
}

// Eigene Aufgabe fuer den Motorklang: haengt nicht mehr an der Bildrate. Frueher fuellte die
// Spielschleife die Puffer nach; dauerte ein Bild laenger als rund 90 ms, riss der Ton ab.
static TaskHandle_t  s_engTask     = nullptr;
static volatile bool s_engTaskStop = false;
static int calcSfxVol();

static void engineTask(void*) {
    while (!s_engTaskStop) {
        // Ohne laufenden Motor schlafen, bis setEngine() weckt
        ulTaskNotifyTake(pdTRUE, s_engActive ? pdMS_TO_TICKS(12) : portMAX_DELAY);
        if (!s_engActive || !AudioHw_SpeakerUsable()) { s_engWasFed = false; continue; }
        const int sfxVol = calcSfxVol();
        if (AudioHw_Lock(10)) {
            if (s_engActive) pumpEngineLocked(sfxVol);
            AudioHw_Unlock();
        }
    }
    s_engTask = nullptr;
    vTaskDelete(nullptr);
}

static void ensureEngineTask() {
    // Kern 0, ueber der Rasterung (Prioritaet 1), unter WLAN und Tontreiber
    s_engTaskStop = false;
    if (!s_engTask) xTaskCreatePinnedToCore(engineTask, "LolaEngine", 3584, nullptr, 3, &s_engTask, 0);
}

static void init() {
    // Vor der Einmal-Sperre: scheiterte das Anlegen beim letzten Mal, wird es
    // beim naechsten Spielstart erneut versucht.
    ensureEngineBuffers();
    if (s_inited) return;
    s_inited = true;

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
    buildSweep(SfxId::Stomp, 260.0f, 860.0f, 0.13f, 0.0f, 0.70f);
    static constexpr float kWormN[]   = { 880.00f, 1318.51f, 1760.00f };
    buildNotes(SfxId::WormCatch, kWormN, 3, 0.062f, 11.5f, 0.65f);
    buildSweep(SfxId::RopeGrab, 420.0f, 640.0f, 0.075f, 0.0f, 0.58f);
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

    Serial.println("[LolaAudio] Synthese fertig");
}

static int calcSfxVol() {
    if (muteMaster || volMaster <= 0) return 0;
    float norm = (float)volMaster / 100.0f;
    if (norm > 1.0f) norm = 1.0f;
    // Sanfte Boost-Kurve, damit auch mittlere Lautstaerken (z.B. 28%) kraeftig klingen
    int v = (int)lrintf(powf(norm, 0.68f) * 235.0f);
    if (v < 28)  v = 28;
    if (v > 255) v = 255;
    return v;
}

static int calcSfxChVol(int masterSfxVol) {
    if (masterSfxVol <= 0 || s_sfxLevel <= 0.01f) return 0;
    return max(1, (masterSfxVol * (int)lrintf(100.0f * s_sfxLevel)) / 100);
}

static void syncMixerVolumesLocked(int sfxVol) {
    const int bgmVol = (sfxVol > 0 && s_bgmLevel > 0.01f) ? max(1, (sfxVol * (int)lrintf(34.0f * s_bgmLevel)) / 100) : 0;
    const int engVol = (sfxVol > 0 && s_engLevel > 0.01f) ? max(1, (sfxVol * (int)lrintf(ENG_CH_VOL * s_engLevel)) / 100) : 0;
    const int chSfxVol = calcSfxChVol(sfxVol);
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kBgmCh, bgmVol);
    M5.Speaker.setChannelVolume(kSfxCh, chSfxVol);
    M5.Speaker.setChannelVolume(kEngCh, engVol);
}

static void setLevels(float bgmGain, float engGain, float sfxGain = 1.0f) {
    s_bgmLevel = (bgmGain < 0.0f) ? 0.0f : ((bgmGain > 1.0f) ? 1.0f : bgmGain);
    s_engLevel = (engGain < 0.0f) ? 0.0f : ((engGain > 1.0f) ? 1.0f : engGain);
    s_sfxLevel = (sfxGain < 0.0f) ? 0.0f : ((sfxGain > 1.0f) ? 1.0f : sfxGain);
    if (!AudioHw_SpeakerUsable()) return;
    if (AudioHw_Lock(10)) {
        syncMixerVolumesLocked(calcSfxVol());
        if (s_bgmLevel <= 0.01f) M5.Speaker.stop(kBgmCh);
        if (s_sfxLevel <= 0.01f) M5.Speaker.stop(kSfxCh);
        if (s_engLevel <= 0.01f) {
            s_engActive = false;
            s_engPredRpm = s_engCurRpm;
            s_engRpmRate = 0.0f;
            s_engHasUs = false;
            M5.Speaker.stop(kEngCh);
        }
        AudioHw_Unlock();
    }
}

static void setEngineSample(int kartIdx, int bandIdx, const int16_t* pcm, size_t samples, uint32_t rate, float baseRpm01) {
    if (kartIdx < 1 || kartIdx > kMaxEngBanks || bandIdx < 1 || bandIdx > 4) return;
    const float gain = loudnessGain(pcm, samples, (rate >= 4000) ? rate : kRate);
    if (AudioHw_SpeakerUsable() && AudioHw_Lock(20)) {
        EngineBand& b = s_engBank[kartIdx - 1][bandIdx - 1];
        b.pcm     = pcm;
        b.len     = samples;
        b.gain    = gain;
        b.rate    = (rate >= 4000) ? rate : kRate;
        b.baseRpm = (baseRpm01 < 0.10f) ? 0.10f : ((baseRpm01 > 1.20f) ? 1.20f : baseRpm01);
        AudioHw_Unlock();
    } else {
        EngineBand& b = s_engBank[kartIdx - 1][bandIdx - 1];
        b.pcm     = pcm;
        b.len     = samples;
        b.gain    = gain;
        b.rate    = (rate >= 4000) ? rate : kRate;
        b.baseRpm = (baseRpm01 < 0.10f) ? 0.10f : ((baseRpm01 > 1.20f) ? 1.20f : baseRpm01);
    }
}

static void clearEngineSamples() {
    s_engActive = false;
    s_engPredRpm = s_engCurRpm;
    s_engRpmRate = 0.0f;
    s_engHasUs = false;
    if (AudioHw_SpeakerUsable() && AudioHw_Lock(25)) {
        M5.Speaker.stop(kEngCh);
        for (int k = 0; k < kMaxEngBanks; k++) {
            for (int b = 0; b < 4; b++) s_engBank[k][b] = EngineBand();
        }
        for (int b = 0; b < 4; b++) s_engBandPos[b] = 0.0f;
        for (int ri = 0; ri < kMaxRivals; ri++) s_rivals[ri] = RivalVoice();
        clearTunnelEcho();
        AudioHw_Unlock();
    } else {
        for (int k = 0; k < kMaxEngBanks; k++) {
            for (int b = 0; b < 4; b++) s_engBank[k][b] = EngineBand();
        }
        for (int b = 0; b < 4; b++) s_engBandPos[b] = 0.0f;
        for (int ri = 0; ri < kMaxRivals; ri++) s_rivals[ri] = RivalVoice();
        clearTunnelEcho();
    }
}

static void stopAll() {
    s_bgmPlaying = false;
    s_engActive  = false;
    s_engTargetAir = 0.0f;
    s_engCurAir = 0.0f;
    s_engPredRpm = s_engCurRpm;
    s_engRpmRate = 0.0f;
    s_engHasUs   = false;
    for (int ri = 0; ri < kMaxRivals; ri++) s_rivals[ri].active = false, s_rivals[ri].tgtGain = 0.0f, s_rivals[ri].curGain = 0.0f;
    clearTunnelEcho();
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(25)) return;
    M5.Speaker.stop(kBgmCh);
    M5.Speaker.stop(kSfxCh);
    M5.Speaker.stop(kEngCh);
    AudioHw_Unlock();
}

static void setEngine(int kartIdx, float rpm01, float load01, float drift01, float boost01, float shiftCut01, float tunnel01, float limiter01, bool active, bool enabled, float air01 = 0.0f) {
    (void)drift01;
    if (!active || !enabled || s_engLevel <= 0.01f) {
        s_engTargetAir = 0.0f;
        s_engCurAir = 0.0f;
        if (!s_engActive) return;
        s_engActive  = false;
        s_engPredRpm = s_engCurRpm;
        s_engRpmRate = 0.0f;
        s_engHasUs   = false;
        for (int ri = 0; ri < kMaxRivals; ri++) { s_rivals[ri].active = false; s_rivals[ri].tgtGain = 0.0f; s_rivals[ri].curGain = 0.0f; }
        if (!AudioHw_SpeakerUsable()) return;
        if (AudioHw_Lock(10)) {
            M5.Speaker.stop(kEngCh);
            AudioHw_Unlock();
        }
        return;
    }
    init();
    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0) {
        s_engActive  = false;
        s_engPredRpm = s_engCurRpm;
        s_engRpmRate = 0.0f;
        s_engHasUs   = false;
        return;
    }
    const bool  wasActive = s_engActive;
    const bool  hadUs     = s_engHasUs;
    const float prevTgt   = s_engTargetRpm;
    const float newTgt    = (rpm01 < 0.08f) ? 0.08f : ((rpm01 > 1.20f) ? 1.20f : rpm01);
    const uint64_t nowUs  = (uint64_t)micros();
    const float dt        = hadUs ? ((float)(nowUs - s_engLastUs) * 1e-6f) : 0.0f;
    s_engLastUs = nowUs;
    s_engHasUs  = true;

    if (!wasActive || !hadUs) {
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
    if (!wasActive) {
        Serial.printf("[LolaAudio] Engine ON kart=%d vol=%d\n",
                      s_engKart, max(1, (sfxVol * (int)lrintf(ENG_CH_VOL * s_engLevel)) / 100));
    }
    ensureEngineTask();
    if (!wasActive && s_engTask) xTaskNotifyGive(s_engTask);
}

static void setRivalEngine(int slot, int kartIdx, float rpm01, float gain01, float doppler, bool active, bool enabled) {
    if (slot < 1 || slot > kMaxRivals) return;
    RivalVoice& rv = s_rivals[slot - 1];
    if (!active || !enabled || s_engLevel <= 0.01f || gain01 <= 0.005f) {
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

//! Beim Verlassen des Spiels: Ton aus, Motor-Task beenden, alle Klaenge und Puffer zurueckgeben.
//! init() baut sie beim naechsten Start neu.
static void release() {
    // Der Klick der Zurueck-Taste darf noch ausklingen
    const uint32_t clickEnd = millis() + 120;
    while (AudioHw_SpeakerUsable() && M5.Speaker.isPlaying(kSfxCh) && (int32_t)(millis() - clickEnd) < 0) delay(2);
    stopAll();
    if (s_engTask) {
        s_engTaskStop = true;
        xTaskNotifyGive(s_engTask);
        const uint32_t dl = millis() + 300;
        while (s_engTask && (int32_t)(millis() - dl) < 0) delay(2);
        if (s_engTask) return;   // haengt noch: lieber Speicher behalten als unter ihm wegnehmen
    }
    delay(20);   // der Lautsprecher-Task kann noch den letzten Block mischen
    for (Clip& c : s_sfx) { if (c.data) heap_caps_free(c.data); c = Clip(); }
    if (s_bgm.data) heap_caps_free(s_bgm.data);
    s_bgm = Clip();
    if (s_engBuf) { heap_caps_free(s_engBuf); s_engBuf = nullptr; }
    if (s_tunBuf) { heap_caps_free(s_tunBuf); s_tunBuf = nullptr; }
    s_inited = false;
}

//! Gibt die Ersatzmelodie (564 KB) zurueck, sobald ein Spiel eigene Musik hat. startBgm() baut sie bei Bedarf neu.
static void dropFallbackBgm() {
    if (!s_bgm.data) return;
    if (s_bgmPlaying) {
        if (!AudioHw_Lock(30)) return;
        M5.Speaker.stop(kBgmCh);
        AudioHw_Unlock();
        delay(20);   // der Lautsprecher-Task kann noch den letzten Block mischen
    }
    heap_caps_free(s_bgm.data);
    s_bgm = Clip();
}

static void setCustomBgm(const int16_t* pcm, const int8_t* pcm8, size_t samples, uint32_t rate) {
    dropFallbackBgm();
    s_bgmCustPcm  = pcm;
    s_bgmCustPcm8 = pcm8;
    s_bgmCustLen  = samples;
    s_bgmCustRate = (rate >= 4000) ? rate : kRate;
}

static bool hasCustomBgm() { return (s_bgmCustPcm || s_bgmCustPcm8) && s_bgmCustLen > 1; }

static bool hasBgm() { return hasCustomBgm() || (s_bgm.data && s_bgm.len > 0); }

//! Startet die Schleife im aktuellen Tempo. Nur mit AudioHw_Lock.
static void playBgmLocked() {
    const bool     cust = hasCustomBgm();
    const uint32_t rate = (uint32_t)lrintf((float)(cust ? s_bgmCustRate : kRate) * s_bgmTempo);
    if (cust && s_bgmCustPcm8) M5.Speaker.playRaw(s_bgmCustPcm8, s_bgmCustLen, rate, false, UINT32_MAX, kBgmCh, true);
    else if (cust)             M5.Speaker.playRaw(s_bgmCustPcm, s_bgmCustLen, rate, false, UINT32_MAX, kBgmCh, true);
    else                       M5.Speaker.playRaw(s_bgm.data, s_bgm.len, rate, false, UINT32_MAX, kBgmCh, true);
}

static void clearCustomBgm() {
    s_bgmCustPcm  = nullptr;
    s_bgmCustPcm8 = nullptr;
    s_bgmCustLen  = 0;
    s_bgmCustRate = kRate;
}

static void setBgmTempo(float tempoMul) {
    if (tempoMul < 0.80f) tempoMul = 0.80f;
    if (tempoMul > 1.30f) tempoMul = 1.30f;
    const bool changed = fabsf(tempoMul - s_bgmTempo) > 0.015f;
    s_bgmTempo = tempoMul;
    if (changed && s_bgmPlaying) {
        if (hasBgm() && AudioHw_SpeakerUsable() && AudioHw_Lock(20)) {
            playBgmLocked();
            AudioHw_Unlock();
        }
    }
}

static void startBgm(bool enabled) {
    init();
    if (!enabled) {
        stopAll();
        return;
    }
    if (!hasBgm()) buildBgm();
    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0 || s_bgmLevel <= 0.01f || !hasBgm()) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(30)) return;

    syncMixerVolumesLocked(sfxVol);
    playBgmLocked();
    AudioHw_Unlock();

    s_bgmPlaying  = true;
    s_lastMaster  = volMaster;
    s_lastMuteM   = muteMaster;
    s_lastEnabled = enabled;
    Serial.printf("[LolaAudio] BGM gestartet (bgmVol=%d, sfxVol=%d, master=%d%%)\n",
                  max(12, (sfxVol * 34) / 100), sfxVol, volMaster);
}

static void setEnabled(bool enabled) {
    s_lastEnabled = enabled;
    if (!enabled) {
        stopAll();
    } else {
        startBgm(true);
    }
}

static void play(SfxId id, bool enabled) {
    if (!enabled) return;
    init();
    const size_t idx = (size_t)id;
    if (idx >= (size_t)SfxId::Count) return;
    const Clip& cl = s_sfx[idx];
    if (!cl.data || cl.len == 0) return;

    const int chVol = calcSfxChVol(calcSfxVol());
    if (chVol <= 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(15)) return;

    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kSfxCh, chVol);
    M5.Speaker.playRaw(cl.data, cl.len, kRate, false, 1, kSfxCh, true);
    AudioHw_Unlock();

    const uint32_t now = millis();
    if (now - s_lastSfxLogMs > 1200) {
        s_lastSfxLogMs = now;
        Serial.printf("[LolaAudio] SFX=%u vol=%d master=%d%%\n", (unsigned)idx, chVol, volMaster);
    }
}

static void update(bool playing, bool enabled) {
    if (!playing || !enabled) {
        if (s_bgmPlaying) stopAll();
        return;
    }
    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0) {
        if (s_bgmPlaying) stopAll();
        return;
    }
    if (!s_bgmPlaying) {
        startBgm(true);
    }
    if (s_lastMaster != volMaster || s_lastMuteM != muteMaster || s_lastEnabled != enabled) {
        s_lastMaster  = volMaster;
        s_lastMuteM   = muteMaster;
        s_lastEnabled = enabled;
        if (AudioHw_SpeakerUsable() && AudioHw_Lock(10)) {
            syncMixerVolumesLocked(sfxVol);
            AudioHw_Unlock();
        }
    }
}

static inline void playRawPcm(const int16_t* data, size_t samples, uint32_t rate, bool stereo, bool loop, bool enabled) {
    if (!enabled || !data || samples == 0 || rate == 0) return;
    const int chVol = calcSfxChVol(calcSfxVol());
    if (chVol <= 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(20)) return;
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kSfxCh, chVol);
    M5.Speaker.playRaw(data, samples, rate, stereo, loop ? UINT32_MAX : 1u, kSfxCh, true);
    AudioHw_Unlock();
}

static inline void playToneDirect(uint16_t freq, uint32_t durMs, bool enabled) {
    if (!enabled || freq < 40 || durMs == 0) return;
    const int chVol = calcSfxChVol(calcSfxVol());
    if (chVol <= 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(10)) return;
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kSfxCh, chVol);
    M5.Speaker.tone((float)freq, durMs, kSfxCh, true);
    AudioHw_Unlock();
}

static inline void playByName(const char* name, bool enabled) {
    if (!name || !enabled) return;
    if (strcasecmp(name, "click") == 0)       play(SfxId::Click, true);
    else if (strcasecmp(name, "jump") == 0)   play(SfxId::Jump, true);
    else if (strcasecmp(name, "meow") == 0)   play(SfxId::Meow, true);
    else if (strcasecmp(name, "salmon") == 0) play(SfxId::Salmon, true);
    else if (strcasecmp(name, "kibble") == 0 || strcasecmp(name, "snooty") == 0) play(SfxId::KibbleSnooty, true);
    else if (strcasecmp(name, "milk") == 0)   play(SfxId::Milk, true);
    else if (strcasecmp(name, "splash") == 0) play(SfxId::Splash, true);
    else if (strcasecmp(name, "purr") == 0)   play(SfxId::Purr, true);
    else if (strcasecmp(name, "hurt") == 0)   play(SfxId::Hurt, true);
    else if (strcasecmp(name, "clear") == 0 || strcasecmp(name, "levelclear") == 0) play(SfxId::LevelClear, true);
    else if (strcasecmp(name, "victory") == 0) play(SfxId::Victory, true);
    else if (strcasecmp(name, "hiss") == 0)    play(SfxId::Hiss, true);
    else if (strcasecmp(name, "quack") == 0)   play(SfxId::DuckQuack, true);
    else if (strcasecmp(name, "dry") == 0)     play(SfxId::DryOff, true);
    else if (strcasecmp(name, "stomp") == 0)   play(SfxId::Stomp, true);
    else if (strcasecmp(name, "worm") == 0)    play(SfxId::WormCatch, true);
    else if (strcasecmp(name, "rope") == 0)    play(SfxId::RopeGrab, true);
    else if (strcasecmp(name, "snuggles") == 0) play(SfxId::Snuggles, true);
    else if (strcasecmp(name, "countdown") == 0) play(SfxId::Countdown, true);
    else if (strcasecmp(name, "go") == 0)       play(SfxId::Go, true);
    else if (strcasecmp(name, "hop") == 0)      play(SfxId::Hop, true);
    else if (strcasecmp(name, "boost") == 0)    play(SfxId::Boost, true);
    else if (strcasecmp(name, "spin") == 0)     play(SfxId::SpinOut, true);
    else if (strcasecmp(name, "lap") == 0)      play(SfxId::Lap, true);
    else if (strcasecmp(name, "glider") == 0)   play(SfxId::Glider, true);
    else if (strcasecmp(name, "engine_blow") == 0) play(SfxId::EngineBlow, true);
    else if (strcasecmp(name, "cd_red") == 0)   play(SfxId::CdRed, true);
    else if (strcasecmp(name, "cd_yellow") == 0) play(SfxId::CdYellow, true);
    else if (strcasecmp(name, "cheer") == 0)    play(SfxId::Cheer, true);
    else if (strcasecmp(name, "boo") == 0)      play(SfxId::Boo, true);
    else if (strcasecmp(name, "applause") == 0) play(SfxId::Applause, true);
    else if (strcasecmp(name, "backfire") == 0) play(SfxId::Backfire, true);
    else if (strcasecmp(name, "shift_pop") == 0) play(SfxId::ShiftPop, true);
    else if (strcasecmp(name, "bov") == 0)      play(SfxId::Bov, true);
    else if (strcasecmp(name, "nos_hit") == 0)  play(SfxId::NosHit, true);
    else if (strcasecmp(name, "homing_launch") == 0) play(SfxId::HomingLaunch, true);
    else if (strcasecmp(name, "homing_warn") == 0)   play(SfxId::HomingWarn, true);
    else if (strcasecmp(name, "homing_track") == 0)  play(SfxId::HomingTrack, true);
    else if (strcasecmp(name, "bump") == 0)     play(SfxId::Stomp, true);
    else if (strcasecmp(name, "horn") == 0)     play(SfxId::Meow, true);
    else if (strcasecmp(name, "shield") == 0)   play(SfxId::Milk, true);
    else if (strcasecmp(name, "trick") == 0)    play(SfxId::Purr, true);
}

} // namespace LolaAudio
