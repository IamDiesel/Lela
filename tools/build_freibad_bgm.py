#!/usr/bin/env python3
"""Rennmusik der Strecke 15 (Freibad Wasserscheu): sonniger Ska-Surf, selbst komponiert, kein fremdes Stueck.

Braucht fluidsynth, mido, numpy und die freie Klangsammlung FluidR3 GM (MIT-Lizenz, Frank Wen).
Ausgabe wie die anderen Stuecke: 22050 Hz, mono, 16 Bit, 32,5 s, laeuft ohne Naht im Kreis.
    python tools/build_freibad_bgm.py [Klangsammlung.sf2]
"""
import os
import random
import subprocess
import sys
import tempfile
import wave

import mido
import numpy as np

SF2 = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/sounds/sf2/FluidR3_GM.sf2"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sd_games_examples", "lola_kart", "audio", "bgm_freibad.wav")
RATE, FRAMES, BARS = 22050, 716625, 20
LOOP = BARS * 4                                   # Schlaege
SPB = FRAMES / RATE / LOOP                        # Sekunden je Schlag, rund 148 BPM
RMS_DB = -16.6
random.seed(15)

NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def p(s):
    return NOTE[s[:-1].replace("Eb", "D#").replace("Bb", "A#")] + 12 * (int(s[-1]) + 1)


CH = {"G": "G B D", "Em": "E G B", "C": "C E G", "D": "D F# A", "Cm": "C Eb G", "E7": "E G# D", "A7": "A C# G", "D7": "D F# C"}
A = ["G", "Em", "C", "D", "G", "Em", "C D", "G"]
B = ["C", "Cm", "G E7", "A7 D7"]
FORM = A + B + A

THEME = [
    "B4 .75 D5 .75 G5 .5 E5 .5 D5 1.5", "B4 .75 E5 .75 G5 .5 F#5 .5 E5 1.5", "G5 .5 E5 .5 G5 .5 A5 1 G5 .5 E5 1", "F#5 1.5 D5 .5 A4 .5 C5 .5 D5 1",
    "B4 .75 D5 .75 G5 .5 E5 .5 D5 1.5", "B4 .75 E5 .75 G5 .5 F#5 .5 E5 1.5", "E5 .5 G5 .5 A5 .5 G5 .5 F#5 .5 A5 .5 C6 .5 A5 .5", "B5 1 G5 .5 D5 .5 G5 1 r 1",
]
BRIDGE = ["E5 .5 G5 .5 C6 1 B5 .5 A5 .5 G5 1", "Eb5 .5 G5 .5 C6 1 Bb5 .5 A5 .5 G5 1", "B5 1.5 A5 .5 G#5 1 B5 1", "A5 .5 G5 .5 E5 .5 C#5 .5 D5 .5 E5 .5 F#5 .5 A5 .5"]
SCALE = [p(n + "4") for n in ("G", "A", "B", "C", "D", "E", "F#")]

ev = []                                           # Kanal, Schlag, Dauer, Ton, Staerke


def add(ch, t, d, n, v):
    ev.append((ch, t, d, n, max(1, min(127, int(v + random.uniform(-5, 5))))))


def tune(ch, bar, lines, vel, shift=0, short=.92, third=False):
    for k, line in enumerate(lines):
        t, w = (bar + k) * 4, line.split()
        for n, d in zip(w[::2], w[1::2]):
            d = float(d)
            if n != "r":
                q = p(n)
                if third:                         # Terz darunter, in der Tonleiter
                    while True:
                        q -= 1
                        if p(n) - q >= 3 and q % 12 in {s % 12 for s in SCALE}:
                            break
                add(ch, t, d * short, q + shift, vel)
            t += d


# Melodie: erst Surfgitarre, im Mittelteil Steeldrum, dann Blaeser mit zweiter Stimme
tune(0, 0, THEME, 104)
tune(1, 8, BRIDGE, 108)
tune(5, 8, BRIDGE, 62, 12, .5)
tune(2, 12, THEME, 100)
tune(3, 12, THEME, 84, 0, .88, True)
tune(0, 12, THEME, 70, -12)
for bar, run in ((3, "A5 F#5 D5"), (7, "D6 B5 G5 D6"), (15, "D6 A5 F#5"), (19, "G5 B5 D6 G6")):       # Einwuerfe der Steeldrum
    for k, n in enumerate(run.split()):
        add(1, bar * 4 + 2 + k * .5, .4, p(n), 88)

for bar, names in enumerate(FORM):
    names = names.split()
    for h in range(2):
        tones = [NOTE[x.replace("Eb", "D#")] for x in CH[names[h % len(names)]].split()]
        t0 = bar * 4 + h * 2
        for b in range(2):                        # Ska: Akkord auf jedem "und"
            for tone in tones:
                q = 60 + tone - (12 if tone > 6 else 0)
                add(4, t0 + b + .5, .2, q, 86)
                add(6, t0 + b + .5, .28, q + 12 if bar >= 8 else q, 62)
        root = 36 + tones[0] - (12 if tones[0] > 7 else 0)
        walk = [root, root + (tones[1] - tones[0]) % 12, root + (tones[2] - tones[0]) % 12, root + 12]
        line = [walk[0], walk[1], walk[2], walk[1]] if h == 0 else [walk[3], walk[2], walk[1], walk[2]]
        for k, n in enumerate(line):
            add(7, t0 + k * .5, .42, n, 104 if k == 0 else 90)

# Schlagzeug
KICK, SNARE, RIM, HAT, OPEN, CRASH, TAMB, CLAP, WH1, WH2, TOMS = 36, 38, 37, 42, 46, 49, 54, 39, 71, 72, (50, 48, 45, 43)
for bar in range(BARS):
    t, fill = bar * 4, bar in (7, 11, 19)
    for b in range(4):
        add(9, t + b, .1, KICK, 104 if b % 2 == 0 else 78)
        add(9, t + b + .5, .1, OPEN if b == 3 and not fill else HAT, 74)
        add(9, t + b, .1, HAT, 52)
        if bar >= 12:
            add(9, t + b + .5, .1, TAMB, 66)
        if b % 2 == 1 and not (fill and b == 3):
            add(9, t + b, .1, SNARE, 102)
            if 8 <= bar < 12:
                add(9, t + b, .1, CLAP, 92)
    if fill:
        for k in range(6):
            add(9, t + 2.5 + k * .25, .1, TOMS[k // 2] if k < 6 else SNARE, 92 + k * 4)
    if bar in (0, 8, 12):
        add(9, t, .5, CRASH, 92)
add(9, 7 * 4 + 1.5, .2, WH1, 96)                   # Bademeister Kralle pfeift
add(9, 7 * 4 + 2, .6, WH2, 100)
add(9, 11 * 4 + 3.5, .3, WH1, 90)

PROG = {0: 27, 1: 114, 2: 56, 3: 66, 4: 28, 5: 11, 6: 16, 7: 33}            # Gitarre, Steeldrum, Trompete, Saxofon, Daempfgitarre, Vibrafon, Orgel, Bass
VOL = {0: 100, 1: 104, 2: 88, 3: 74, 4: 74, 5: 60, 6: 58, 7: 122, 9: 104}


def render():
    ticks = 480
    mid, tr = mido.MidiFile(ticks_per_beat=ticks), mido.MidiTrack()
    mid.tracks.append(tr)
    msgs = [(0, 0, mido.MetaMessage("set_tempo", tempo=round(SPB * 1e6)))]
    for ch, v in VOL.items():
        if ch in PROG:
            msgs.append((0, 1, mido.Message("program_change", channel=ch, program=PROG[ch])))
        msgs += [(0, 1, mido.Message("control_change", channel=ch, control=7, value=v)), (0, 1, mido.Message("control_change", channel=ch, control=91, value=70 if ch < 4 else 30))]
    for turn in range(3):                          # dreimal spielen, die mittlere Runde hat Nachhall von der davor
        for ch, t, d, n, v in ev:
            a = round((t + turn * LOOP) * ticks)
            msgs += [(a, 3, mido.Message("note_on", channel=ch, note=n, velocity=v)), (a + max(20, round(d * ticks)), 2, mido.Message("note_off", channel=ch, note=n))]
    msgs.sort(key=lambda m: (m[0], m[1]))
    last = 0
    for t, _, m in msgs:
        tr.append(m.copy(time=t - last))
        last = t
    with tempfile.TemporaryDirectory() as d:
        mid.save(d + "/a.mid")
        subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.5", "-r", "44100", "-F", d + "/a.wav", SF2, d + "/a.mid"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        with wave.open(d + "/a.wav") as w:
            x = np.frombuffer(w.readframes(w.getnframes()), np.int16).reshape(-1, 2).astype(float).mean(1) / 32768
    return x


def main():
    x = render()
    n = FRAMES * 2
    f = np.fft.rfft(x[n:2 * n])                    # mittlere Runde, auf 22050 Hz gebracht (im Kreis gerechnet: keine Naht)
    fr = np.fft.rfftfreq(n, 1 / 44100)
    f *= 1 / (1 + np.exp((fr - 9800) / 250))
    f[fr < 35] = 0
    y = np.fft.irfft(f[:FRAMES // 2 + 1], FRAMES) / 2
    y *= 10 ** (RMS_DB / 20) / np.sqrt((y ** 2).mean())
    y = np.tanh(y * 1.05) / np.tanh(1.05) * .97
    y *= min(1, .97 / np.abs(y).max())
    print("RMS %.1f dB, Spitze %.2f, Naht %.4f, Tempo %.1f" % (20 * np.log10(np.sqrt((y ** 2).mean())), np.abs(y).max(), abs(y[0] - y[-1]), 60 / SPB))
    with wave.open(OUT, "w") as w:
        w.setparams((1, 2, RATE, 0, "NONE", ""))
        w.writeframes((y * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
