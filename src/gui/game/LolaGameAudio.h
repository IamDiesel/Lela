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
    Count
};

static constexpr uint32_t kRate   = 22050;
static constexpr int      kBgmCh  = 2;
static constexpr int      kSfxCh  = 3;

struct Clip {
    int16_t* data = nullptr;
    size_t   len  = 0;
};

static Clip     s_bgm;
static Clip     s_sfx[(size_t)SfxId::Count];
static bool     s_inited       = false;
static bool     s_bgmPlaying   = false;
static int      s_lastMaster   = -1;
static bool     s_lastMuteM    = false;
static bool     s_lastEnabled  = true;
static uint32_t s_lastSfxLogMs = 0;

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

// Gemuetlicher, verspielter C-Dur Spieluhr-/Katzen-Loop (~6.4 s bei 150 BPM Achtel)
static void buildBgm() {
    // 32 Achtelnoten zu je 0.20 s = 6.40 s nahtloser Loop
    static constexpr float STEP_S = 0.20f;
    static constexpr int   STEPS  = 32;
    static constexpr float MEL[STEPS] = {
        523.25f, 659.25f, 783.99f, 659.25f,  880.00f, 783.99f, 659.25f, 587.33f,
        523.25f, 587.33f, 659.25f, 783.99f,  659.25f, 587.33f, 523.25f, 0.0f,
        659.25f, 783.99f, 880.00f, 1046.50f, 880.00f, 783.99f, 659.25f, 587.33f,
        698.46f, 659.25f, 587.33f, 659.25f,  523.25f, 0.0f,    392.00f, 0.0f,
    };
    static constexpr float BASS[8] = {
        130.81f, 196.00f, 164.81f, 196.00f, // C3 G3 E3 G3
        174.61f, 196.00f, 130.81f, 196.00f, // F3 G3 C3 G3
    };

    const size_t total = (size_t)(STEPS * STEP_S * kRate);
    int16_t* buf = allocPcm(total);
    if (!buf) return;

    const size_t stepSam = (size_t)(STEP_S * kRate);
    const size_t barSam  = stepSam * 4;
    float phMel = 0.0f;
    float phBass = 0.0f;

    for (size_t i = 0; i < total; i++) {
        const size_t st = i / stepSam;
        const size_t si = i % stepSam;
        const float  lt = (float)si / (float)kRate;

        float out = 0.0f;
        const float mf = (st < STEPS) ? MEL[st] : 0.0f;
        if (mf > 1.0f) {
            const float env = fminf(1.0f, lt / 0.008f) * expf(-lt * 6.8f);
            phMel += mf / (float)kRate;
            if (phMel >= 1.0f) phMel -= floorf(phMel);
            const float w = 6.2831853f * phMel;
            out += 0.42f * env * (sinf(w) + 0.28f * sinf(2.0f * w) * expf(-lt * 8.0f));
        } else {
            phMel = 0.0f;
        }

        const size_t bi = (i / barSam) % 8;
        const float  bt = (float)(i % barSam) / (float)kRate;
        const float  bf = BASS[bi];
        const float  benv = fminf(1.0f, bt / 0.015f) * expf(-bt * 2.1f);
        phBass += bf / (float)kRate;
        if (phBass >= 1.0f) phBass -= floorf(phBass);
        out += 0.24f * benv * triWave(phBass);

        buf[i] = clamp16(out * 0.72f);
    }
    edgeFade(buf, total, 8.0f);
    s_bgm.data = buf;
    s_bgm.len  = total;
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

static void init() {
    if (s_inited) return;
    s_inited = true;

    buildBgm();
    buildSweep(SfxId::Click,        920.0f, 1280.0f, 0.045f, 0.0f, 0.55f);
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
    buildSweep(SfxId::Countdown, 440.0f,  440.0f, 0.11f,  0.0f, 0.60f);
    buildSweep(SfxId::Go,        880.0f, 1320.0f, 0.24f,  0.0f, 0.68f);
    buildSweep(SfxId::Hop,       320.0f,  760.0f, 0.095f, 0.0f, 0.62f);
    buildSweep(SfxId::Boost,     480.0f, 1480.0f, 0.28f, 28.0f, 0.68f);
    buildSweep(SfxId::SpinOut,   680.0f,  180.0f, 0.32f, 22.0f, 0.66f);
    static constexpr float kLapN[]    = { 587.33f, 739.99f, 880.00f, 1174.66f };
    buildNotes(SfxId::Lap, kLapN, 4, 0.080f, 7.5f, 0.64f);
    buildGlider();

    Serial.printf("[LolaAudio] Synthese fertig (BGM=%u Samples)\n", (unsigned)s_bgm.len);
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

static void syncMixerVolumesLocked(int sfxVol) {
    const int bgmVol = (sfxVol > 0) ? max(12, (sfxVol * 34) / 100) : 0;
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kBgmCh, bgmVol);
    M5.Speaker.setChannelVolume(kSfxCh, sfxVol);
}

static void stopAll() {
    s_bgmPlaying = false;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(25)) return;
    M5.Speaker.stop(kBgmCh);
    M5.Speaker.stop(kSfxCh);
    AudioHw_Unlock();
}

static void startBgm(bool enabled) {
    init();
    if (!enabled) {
        stopAll();
        return;
    }
    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0 || !s_bgm.data || s_bgm.len == 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(30)) return;

    syncMixerVolumesLocked(sfxVol);
    M5.Speaker.playRaw(s_bgm.data, s_bgm.len, kRate, false, UINT32_MAX, kBgmCh, true);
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

    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(15)) return;

    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kSfxCh, sfxVol);
    M5.Speaker.playRaw(cl.data, cl.len, kRate, false, 1, kSfxCh, true);
    AudioHw_Unlock();

    const uint32_t now = millis();
    if (now - s_lastSfxLogMs > 1200) {
        s_lastSfxLogMs = now;
        Serial.printf("[LolaAudio] SFX=%u vol=%d master=%d%%\n", (unsigned)idx, sfxVol, volMaster);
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
        return;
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
    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(20)) return;
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kSfxCh, sfxVol);
    M5.Speaker.playRaw(data, samples, rate, stereo, loop ? UINT32_MAX : 1u, kSfxCh, true);
    AudioHw_Unlock();
}

static inline void playToneDirect(uint16_t freq, uint32_t durMs, bool enabled) {
    if (!enabled || freq < 40 || durMs == 0) return;
    const int sfxVol = calcSfxVol();
    if (sfxVol <= 0) return;
    if (!AudioHw_SpeakerUsable()) return;
    if (!AudioHw_Lock(10)) return;
    M5.Speaker.setVolume(255);
    M5.Speaker.setChannelVolume(kSfxCh, sfxVol);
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
    else if (strcasecmp(name, "bump") == 0)     play(SfxId::Stomp, true);
    else if (strcasecmp(name, "horn") == 0)     play(SfxId::Meow, true);
    else if (strcasecmp(name, "shield") == 0)   play(SfxId::Milk, true);
    else if (strcasecmp(name, "trick") == 0)    play(SfxId::Purr, true);
}

} // namespace LolaAudio
