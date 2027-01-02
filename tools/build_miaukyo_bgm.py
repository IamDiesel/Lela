#!/usr/bin/env python3
"""Rennmusik der Strecke 16 (Miaukyo): City-Pop mit Miau-Chor, der in Eurobeat kippt, selbst komponiert, kein fremdes Stueck.

Braucht fluidsynth, mido, numpy und die freie Klangsammlung FluidR3 GM (MIT-Lizenz, Frank Wen).
Ausgabe wie die anderen Stuecke: 22050 Hz, mono, 16 Bit, 32,5 s, laeuft ohne Naht im Kreis.
    python tools/build_miaukyo_bgm.py [Klangsammlung.sf2]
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
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sd_games_examples", "lola_kart", "audio", "bgm_miaukyo.wav")
RATE, FRAMES, BARS = 22050, 716625, 20
LOOP = BARS * 4                                   # Schlaege
SPB = FRAMES / RATE / LOOP                        # Sekunden je Schlag, rund 148 BPM
RMS_DB = -16.6
random.seed(16)

NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def p(s):
    return NOTE[s[:-1].replace("Eb", "D#").replace("Bb", "A#")] + 12 * (int(s[-1]) + 1)


CH = {"F": "F A C E", "G": "G B D", "Em": "E G B D", "Am": "A C E G", "C": "C E G B", "E7": "E G# B D", "Dm": "D F A C", "A7": "A C# E G", "Bb": "Bb D F A"}
CITY = ["F", "G", "Em", "Am", "F", "G", "C", "E7"]                 # vier, fuenf, drei, sechs: der Weg, den City-Pop am liebsten geht
TURN = ["Dm", "Em", "F", "G E7"]
EURO = ["Am", "F", "G", "Em", "Am", "F", "G E7", "Am"]
FORM = CITY + TURN + EURO

SAX = [
    "A4 .75 C5 .75 E5 1.5 D5 .5 C5 .5", "B4 1.5 D5 .5 G4 1 r 1", "G4 .75 B4 .75 E5 1 D5 .5 B4 1", "C5 1.5 B4 .5 A4 1 r 1",
    "A4 .75 C5 .75 E5 1 G5 .5 E5 1", "D5 .75 E5 .75 G5 1 D5 1.5", "E5 1.5 D5 .5 C5 1 G4 1", "G#4 1 B4 1 D5 1 E5 1",
]
LEAD = [
    "A5 .5 A5 .25 G5 .25 A5 .5 C6 .5 B5 .5 A5 .5 G5 .5 E5 .5", "F5 .5 F5 .25 E5 .25 F5 .5 A5 .5 C6 1 A5 1", "G5 .5 G5 .25 F5 .25 G5 .5 B5 .5 D6 .5 B5 .5 G5 .5 B5 .5", "E5 .5 G5 .5 B5 1 A5 .5 G5 .5 E5 1",
    "A5 .5 A5 .25 G5 .25 A5 .5 C6 .5 B5 .5 C6 .5 D6 .5 E6 .5", "F6 .5 E6 .5 C6 .5 A5 .5 C6 1 A5 1", "B5 .5 D6 .5 G6 .5 D6 .5 E6 .5 D6 .5 B5 .5 G#5 .5", "A5 1.5 E5 .5 A5 1 r 1",
]
SCALE = [p(n + "4") for n in ("C", "D", "E", "F", "G", "A", "B")]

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


tune(0, 0, SAX, 104)
tune(2, 12, LEAD, 102)
tune(3, 12, LEAD, 78, 0, .85, True)
for bar, q in ((1, "D6 B5"), (3, "E6 C6"), (5, "D6 B5"), (6, "E6 C6"), (13, "C6 A5"), (15, "B5 G5"), (19, "E6 C6")):      # der Miau-Chor: hoch ansetzen, lang herunterziehen
    hi, lo = q.split()
    for off in ((2.5, 3.5) if bar < 12 else (2.5,)):
        add(8, bar * 4 + off, .24, p(hi), 108)
        add(8, bar * 4 + off + .25, .62, p(lo), 100)
for bar, run in ((7, "E5 G#5 B5 E6"), (8, "D5 F5 A5 C6 D6 C6 A5 F5"), (9, "E5 G5 B5 D6 E6 D6 B5 G5"), (10, "F5 A5 C6 E6 F6 E6 C6 A5"), (11, "G5 B5 D6 G6 G#6 E6 D6 B5")):      # Koto
    r = run.split()
    for k, n in enumerate(r):
        add(1, bar * 4 + (4 - len(r) * .5) + k * .5, .5, p(n), 100)

for bar, names in enumerate(FORM):
    names, euro = names.split(), bar >= 12
    for h in range(2):
        tones = [NOTE[x.replace("Bb", "A#")] for x in CH[names[h % len(names)]].split()]
        t0 = bar * 4 + h * 2
        voices = [60 + x - (12 if x > 7 else 0) for x in tones]
        for q in voices:
            if euro:                              # Eurobeat: Akkorde hacken auf jedem "und"
                for b in range(2):
                    add(6, t0 + b + .5, .3, q + 12, 78)
                add(5, t0, 1.9, q, 60)
            else:                                 # City-Pop: E-Piano liegt, Gitarre zupft Sechzehntel
                add(5, t0 + (.0 if h == 0 else -.25), 1.6, q, 78)
                for x in (.5, .75, 1.5):
                    add(4, t0 + x, .14, q + 12, 74 if x != .75 else 58)
        root = 36 + tones[0] - (12 if tones[0] > 7 else 0)
        if euro:
            for k in range(4):
                add(10, t0 + k * .5, .4, root + (12 if k % 2 else 0), 108)
        else:
            for x, n, d in ((0, root, .6), (.75, root + 12, .2), (1, root, .35), (1.5, root + 7, .2), (1.75, root + 12, .2)):
                add(7, t0 + x, d, n, 108 if x == 0 else 88)

# Schlagzeug
KICK, SNARE, HAT, OPEN, CRASH, TAMB, CLAP, TOMS = 36, 38, 42, 46, 49, 54, 39, (50, 48, 45, 43)
for bar in range(BARS):
    t, fill, euro = bar * 4, bar in (7, 11, 19), bar >= 12
    for b in range(4):
        if euro or b % 2 == 0:
            add(9, t + b, .1, KICK, 110)
        if not euro and b == 2:
            add(9, t + b + .75, .1, KICK, 84)
        for k in range(4):
            add(9, t + b + k * .25, .1, OPEN if k == 2 and (euro or b == 3) else HAT, 78 if k == 2 else 60 if k == 0 else 42)
        if b % 2 == 1 and not (fill and b == 3):
            add(9, t + b, .1, SNARE, 104)
            add(9, t + b, .1, CLAP, 90 if euro else 70)
        if 8 <= bar:
            add(9, t + b + .5, .1, TAMB, 56)
    if fill:
        for k in range(6):
            add(9, t + 2.5 + k * .25, .1, TOMS[k // 2], 94 + k * 4)
    if bar in (0, 8, 12):
        add(9, t, .5, CRASH, 96)

PROG = {0: 66, 1: 107, 2: 81, 3: 80, 4: 28, 5: 5, 6: 62, 7: 36, 8: 54, 10: 38}      # Saxofon, Koto, Saegezahn, Rechteck, Daempfgitarre, E-Piano, Synthie-Blaeser, Slapbass, Stimme, Synthiebass
VOL = {0: 100, 1: 96, 2: 84, 3: 56, 4: 70, 5: 76, 6: 62, 7: 112, 8: 104, 9: 104, 10: 108}


def render():
    ticks = 480
    mid, tr = mido.MidiFile(ticks_per_beat=ticks), mido.MidiTrack()
    mid.tracks.append(tr)
    msgs = [(0, 0, mido.MetaMessage("set_tempo", tempo=round(SPB * 1e6)))]
    for ch, v in VOL.items():
        if ch in PROG:
            msgs.append((0, 1, mido.Message("program_change", channel=ch, program=PROG[ch])))
        msgs += [(0, 1, mido.Message("control_change", channel=ch, control=7, value=v)), (0, 1, mido.Message("control_change", channel=ch, control=91, value=70 if ch < 4 or ch == 8 else 30))]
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
