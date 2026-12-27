#pragma once
// Portable 22050 Hz PCM Synthesizer & WAV Mixer (BGM Loop + 24 SFX + Tone)
#include <stddef.h>
#include <stdint.h>

namespace LelaHostAudio {

void init();
void shutdown();

void setBgm(bool on);
void setCustomBgm(const int16_t* pcm, size_t samples, uint32_t rate);
void clearCustomBgm();
void setBgmTempo(float tempoMul);
void setEnabled(bool enabled);
void playByName(const char* name);
//! Geraeusch eines Mitspielers: klingt neben den eigenen, statt sie abzuschneiden.
void playOther(const char* name, float gain);
void playTone(uint16_t freqHz, uint32_t durMs);
void playRawPcm(const int16_t* data, size_t samples, uint32_t rate, bool loop);
void setLevels(float bgmGain, float engGain, float sfxGain = 1.0f);
void setEngineSample(int kartIdx, int bandIdx, const int16_t* pcm, size_t samples, uint32_t rate, float baseRpm01);
void clearEngineSamples();
void setEngine(int kartIdx, float rpm01, float load01, float drift01, float boost01, float shiftCut01, float tunnel01, float limiter01, bool active, float air01 = 0.0f);
void setRivalEngine(int slot, int kartIdx, float rpm01, float gain01, float doppler, bool active);
//! Anteil des eigenen Motors an der Mischung (1 = normal, 0 = lautlos), z. B. im geteilten Bild.
void setEngineMix(float ownGain);
//! Regen: Staerke 0..1, roof01 = unter Dach, dann dumpf und leiser. Klingt aus, wenn der Aufruf eine halbe Sekunde ausbleibt.
void setRain(float level01, float roof01);
void stopAll();

// Thread-safe audio mix callback (22050 Hz Mono 16-bit PCM)
void mix(int16_t* out, size_t numSamples);

} // namespace LelaHostAudio
