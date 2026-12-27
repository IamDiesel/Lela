#!/usr/bin/env python3
"""Motorklang des Speedboots "Moewenschreck" (Bank 11): Aussenborder mit blubberndem Auspuff unter Wasser.

  python tools/build_speedboat_sounds.py      schreibt audio/eng_k11_{low,mid,high,red}.wav

Zwei Zylinder geben den Takt. Der Auspuff liegt im Wasser: unten blubbert er deutlich, mit steigender Drehzahl wird
daraus ein glattes Knattern, dazu kommen das Surren der Schraube und Gischt. Jede Schleife enthaelt ganze
Umdrehungen, damit sie ohne Knacks laeuft; die Drehzahlen stehen in BASE_RPM_MAP (core/physics.lua).
"""
import math
from pathlib import Path

import numpy as np

from build_new_kart_sounds import RATE, SUFFIXES, fft_bandpass, normalize_rms, periodic_pink_noise, write_wav_mono_i16

AUDIO = Path(__file__).resolve().parent.parent / "sd_games_examples" / "lola_kart" / "audio"
FULL_HZ = 122.0                     # Zuendungen je Sekunde bei Vollgas
RPMS = (0.42, 0.68, 0.86, 1.00)     # wie bei den Karts 5 bis 10


def band(rpm, rng):
    fire = FULL_HZ * rpm
    count = 2 * round(0.36 * fire)                      # gerade Anzahl: beide Zylinder gleich oft
    n = int(round(count / fire * RATE))
    t = np.arange(n) / n                                # 0..1 ueber die ganze Schleife
    phase = t * count
    k, u = np.floor(phase).astype(int), phase % 1.0
    # Zuendung: harter Schlag, der schnell abklingt; der zweite Zylinder klingt etwas schwaecher und heller
    amp = np.where(k % 2 == 0, 1.0, 0.78) * (1.0 + 0.10 * rng.standard_normal(count))[k % count]
    dt = u / fire
    pop = amp * np.exp(-dt * 95.0) * (np.sin(2 * math.pi * 108.0 * dt) + 0.55 * np.sin(2 * math.pi * 231.0 * dt + 0.4)
                                      + 0.35 * np.sin(2 * math.pi * 470.0 * dt) * np.exp(-dt * 160.0))
    rasp = amp * np.exp(-dt * 130.0) * fft_bandpass(periodic_pink_noise(n, rng, 0.4), 500, 2600) * 0.30
    # Blubbern: Wasser schwappt ueber das Auspuffrohr, unten stark, oben kaum
    wet = float(np.clip(1.15 - rpm, 0.12, 0.75))
    gurgle = np.zeros(n)
    for _ in range(int(26 * wet) + 4):
        start, f0, length = rng.integers(0, n), rng.uniform(240, 620), int(rng.uniform(0.018, 0.045) * RATE)
        s = np.arange(length) / RATE
        blob = np.sin(2 * math.pi * (f0 * s + f0 * 6.0 * s * s)) * np.sin(math.pi * np.arange(length) / length) ** 2
        gurgle[(start + np.arange(length)) % n] += blob * rng.uniform(0.4, 1.0)
    slosh = 1.0 - 0.45 * wet * (0.5 + 0.5 * np.sin(2 * math.pi * max(2, round(7.0 * n / RATE)) * t))
    # Schraube und Gischt
    screw = np.sin(2 * math.pi * round(count * 3) * t + 0.5 * np.sin(2 * math.pi * count * t)) * (0.05 + 0.13 * rpm)
    spray = fft_bandpass(periodic_pink_noise(n, rng, 0.2), 1500, 5200) * 0.035 * rpm
    sig = (pop + rasp) * slosh + gurgle * 0.55 * wet + screw + spray
    return normalize_rms(np.tanh(fft_bandpass(sig, 45, 7500) * 1.4))


def main():
    for i, (rpm, suffix) in enumerate(zip(RPMS, SUFFIXES)):
        sig = band(rpm, np.random.default_rng(110 + i))
        write_wav_mono_i16(AUDIO / f"eng_k11_{suffix}.wav", sig)
        jump = abs(float(sig[0] - sig[-1])) / (float(np.abs(np.diff(sig)).max()) + 1e-9)
        print(f"eng_k11_{suffix}: {len(sig) / RATE:.2f} s, {FULL_HZ * rpm:.0f} Zuendungen/s, Naht {jump:.2f} der groessten Stufe")


if __name__ == "__main__":
    main()
