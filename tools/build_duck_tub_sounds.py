#!/usr/bin/env python3
"""Kart 10 "Kaiserwanne": Entenstimme als Motor und Auspuff, rein synthetisch (numpy, keine Aufnahmen).

  audio/eng_k10_{low,mid,high,red}.wav   gehaltenes "aaaa" als nahtlose Schleifen. Das "Qu" am Anfang und das "k" am
                                         Ende macht core/quack.lua mit dem Schnabel (shift01): ein Quaken je Gang
  audio/snd_duck_q{1,2,3}.wav            "Quackquackquack" bei Lastwechsel und Runterschalten: langsam, mittel, schnell
  audio/snd_duck_turbo.wav               "Quaaa-AAACK!" beim Turbo: tief angesetzt, schiesst nach oben, mit Zischen
  audio/snd_duck_spin.wav                "Quackquackquack quaaaack" bei Treffer und Dreher, das letzte taumelt

Stimme: Jede Schwingung des Stimmkopfs stoesst die Resonanzen (Formanten) von Kehle und Schnabel an. Ihre Lage ist an
einem echten Quaken abgemessen. Nach "Ente" klingt vor allem, dass die staerkste Resonanz beim Oeffnen des Schnabels
schnell von 900 auf 1800 Hz steigt, dass die Stimme schnarrt (ungleiche Schwingungen) und ploetzlich abreisst.
"""
import argparse
import wave
from pathlib import Path

import numpy as np

RATE = 22050
AUDIO_DIR = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart" / "audio"
BANDS = (("low", 0.42), ("mid", 0.68), ("high", 0.86), ("red", 1.00))   # Anteil der Hoechstdrehzahl
VOICE_MAX = 290.0        # Stimmhoehe (Hz) bei Hoechstdrehzahl
LOOP_CYCLES = 96         # Schwingungen je Schleife, in allen Baendern gleich: so bleiben sie beim Ueberblenden im Takt

# Formanten: Hz bei geschlossenem und bei offenem Schnabel, Pegel in dB, Bandbreite in Hz
FORMANTS = (
    (240, 270, -9, 90),
    (560, 760, -8, 120),
    (900, 1720, 0, 130),
    (1350, 2120, -5, 170),
    (2350, 2850, -9, 230),
    (3300, 3560, -20, 300),
)


def save(path, sig, rms=0.21, peak=0.90):
    sig = sig - np.mean(sig)
    sig = sig * (rms / (np.sqrt(np.mean(sig ** 2)) + 1e-9))
    sig = np.tanh(sig / peak) * peak              # leise Spitzenbegrenzung
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes((np.clip(sig, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{path.name:24s} {len(sig) / RATE:.2f}s")


def cycle(open_, rng, frac):
    """Klang einer einzelnen Schwingung. open_ = Schnabel 0..1, frac = Versatz in Bruchteilen eines Abtastwerts."""
    t = (np.arange(int(0.022 * RATE)) + 1.0 - frac) / RATE
    out = np.zeros(len(t))
    for lo, hi, db, bw in FORMANTS:
        f = lo + (hi - lo) * open_
        level = 10 ** (db / 20) * (1.0 if f < 800 else 0.35 + 0.65 * open_)    # zu: dumpf, offen: hell und naeselnd
        out += level * np.exp(-np.pi * bw * t) * np.sin(2 * np.pi * f * t)
    breath = rng.standard_normal(len(t)) * np.exp(-t * 420) * 0.05 * open_
    return (out + breath) * np.minimum(1, t * RATE / 4)


def rasp(i, rng, amount=1.0):
    """Schnarren: jede zweite Schwingung schwaecher, dazu ein wenig Zufall."""
    return (1.0 if i % 2 == 0 else 1.0 - 0.34 * amount) * (1.0 + rng.normal(0, 0.10 * amount))


def quack(dur, hz, rng, rise=0.055, fall=0.030, drop=0.80):
    """Ein ganzes Quaken. rise = "Qu" (Schnabel geht auf), fall = "k" (klappt zu), drop = Tonhoehe am Ende."""
    n = int(dur * RATE)
    out = np.zeros(n + int(0.03 * RATE))
    at, i = 0.0, 0
    while at < n:
        u, sec = at / n, at / RATE
        open_ = np.clip(sec / rise, 0, 1) ** 0.8 * (1.0 + 0.10 * u)
        open_ *= np.clip((dur - sec) / fall, 0.25, 1)
        # Tonhoehe: springt hoch, wird gehalten und sackt ab
        f = hz * (0.84 + 0.24 * np.clip(sec / (rise * 1.3), 0, 1)) * (1.0 - (1.0 - drop) * u ** 1.6)
        amp = min(1, (sec + 0.004) / 0.012) * np.clip((dur - sec) / (fall * 0.7), 0, 1) ** 0.6 * (1.0 - 0.25 * u)
        c = cycle(open_, rng, at % 1.0) * amp * rasp(i, rng)
        k = int(at)
        out[k:k + len(c)] += c[:len(out) - k]
        at += RATE / f * (1.0 + rng.normal(0, 0.016))
        i += 1
    # "k": kurzer Knacks, wenn der Schnabel zuklappt
    t = np.arange(int(0.012 * RATE)) / RATE
    k = n - int(0.004 * RATE)
    out[k:k + len(t)] += rng.standard_normal(len(t)) * np.exp(-t * 420) * 0.12
    return out


def voice_loop(level):
    """Gehaltenes "aaaa" mit fester Zahl von Schwingungen. Gleicher Zufall in allen Baendern.

    Unten ist der Schnabel fast zu, oben weit offen: So macht jeder Gang beim Hochdrehen selbst "Qu-aaa". Oben kommt
    das Heulen eines Rennmotors dazu, im Takt der Stimme.
    """
    rng = np.random.default_rng(77)
    n = int(round(LOOP_CYCLES * RATE / (VOICE_MAX * level)))
    buf = np.zeros(n)
    for i in range(LOOP_CYCLES):
        turn = 2 * np.pi * i / LOOP_CYCLES
        at = (i + 0.10 * np.sin(2 * turn) + rng.normal(0, 0.014)) * n / LOOP_CYCLES % n
        open_ = np.clip(0.22 + 1.05 * (level - 0.42) / 0.50, 0, 1.12) + 0.04 * np.sin(3 * turn)          # der Schnabel steht nie ganz still
        c = cycle(open_, rng, at % 1.0) * rasp(i, rng, 1.25 - 0.60 * level)
        np.add.at(buf, (int(at) + np.arange(len(c))) % n, c)           # hinten hinaus geht es vorn weiter: nahtlos
    ph = 2 * np.pi * LOOP_CYCLES * np.arange(n) / n
    howl = sum(np.sin(2 * k * ph + 0.35 * np.sin(ph)) / k ** 0.8 for k in range(1, 7))
    return buf + howl * np.std(buf) * 0.42 * max(0.0, (level - 0.42) / 0.58)


def burst(gap, hz, rng):
    """Quackquackquack: das erste am hoechsten und lautesten, mit echter Luecke dazwischen."""
    total = np.zeros(int((3 * gap + 0.05) * RATE))
    for i, (pitch, amp) in enumerate(((1.10, 1.0), (1.0, 0.92), (0.90, 0.88))):
        q = quack(gap * 0.76, hz * pitch, rng, rise=gap * 0.28, fall=0.018, drop=0.84) * amp
        at = int(i * gap * RATE)
        total[at:at + len(q)] += q[:len(total) - at]
    return total


def turbo(rng):
    """Turbo: Quaken, das nach oben durchzieht und oben zittert, dazu ein aufsteigendes Zischen."""
    dur = 0.72
    n = int(dur * RATE)
    out = np.zeros(n + int(0.03 * RATE))
    at, i = 0.0, 0
    while at < n:
        sec = at / RATE
        climb = np.clip(sec / 0.34, 0, 1)
        f = 135 * (330 / 135) ** (climb ** 1.4) * (1 + 0.035 * climb * np.sin(2 * np.pi * 17 * sec))
        open_ = np.clip(sec / 0.09, 0, 1) ** 0.8 * (0.85 + 0.35 * climb)
        amp = min(1, (sec + 0.003) / 0.008) * (0.75 + 0.35 * climb) * np.clip((dur - sec) / 0.025, 0, 1) ** 0.6
        c = cycle(open_, rng, at % 1.0) * amp * rasp(i, rng, 1.2 - 0.5 * climb)
        k = int(at)
        out[k:k + len(c)] += c[:len(out) - k]
        at += RATE / f * (1.0 + rng.normal(0, 0.014))
        i += 1
    t = np.arange(len(out)) / RATE
    hiss = np.diff(rng.standard_normal(len(out)), prepend=0.0)
    swell = np.clip(t / 0.30, 0, 1) ** 2 * np.clip((dur - t) / 0.22, 0, 1)
    thump = np.sin(2 * np.pi * (62 * t + 1.6 * (1 - np.exp(-t * 30)))) * np.exp(-t * 16)
    return out + hiss * swell * np.std(out) * 0.30 + thump * np.std(out) * 1.6


def dizzy(rng):
    """Getroffen: drei empoerte Quaken, dann ein langes, das taumelnd absackt."""
    total = np.zeros(int(1.16 * RATE))
    at = 0.0
    for pitch in (205, 222, 240):
        q = quack(0.105, pitch, rng, rise=0.036, fall=0.018, drop=0.88)
        total[int(at * RATE):int(at * RATE) + len(q)] += q
        at += 0.145
    q = quack(0.62, 235, rng, rise=0.07, fall=0.05, drop=0.50)
    t = np.arange(len(q)) / RATE
    wob = t + 0.0028 * np.clip(t / 0.15, 0, 1) * np.sin(2 * np.pi * 7.5 * t)          # Eiern: Zeitachse schwankt
    total[int(at * RATE):int(at * RATE) + len(q)] += 1.1 * np.interp(wob, t, q)
    return total


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(AUDIO_DIR))
    out = Path(ap.parse_args().out)
    rng = np.random.default_rng(10)
    for name, level in BANDS:
        save(out / f"eng_k10_{name}.wav", voice_loop(level))
    for i, (gap, hz) in enumerate(((0.205, 178), (0.165, 196), (0.132, 214)), 1):
        save(out / f"snd_duck_q{i}.wav", burst(gap, hz, rng), 0.24, 0.92)
    save(out / "snd_duck_turbo.wav", turbo(rng), 0.29, 0.95)
    save(out / "snd_duck_spin.wav", dizzy(rng), 0.25, 0.92)


if __name__ == "__main__":
    main()
