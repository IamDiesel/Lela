#pragma once
// Portable 22050 Hz PCM Synthesizer & WAV Mixer (BGM Loop + 24 SFX + Tone)
#include <stddef.h>
#include <stdint.h>

namespace LelaHostAudio {

void init();
void shutdown();

void setBgm(bool on);
void setEnabled(bool enabled);
void playByName(const char* name);
void playTone(uint16_t freqHz, uint32_t durMs);
void playRawPcm(const int16_t* data, size_t samples, uint32_t rate, bool loop);
void stopAll();

// Thread-safe audio mix callback (22050 Hz Mono 16-bit PCM)
void mix(int16_t* out, size_t numSamples);

} // namespace LelaHostAudio
