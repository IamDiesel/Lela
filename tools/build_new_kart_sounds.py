#!/usr/bin/env python3
"""
Generate 5 characterful kart sound proposals (20 seamless 4-band loops + 5 10s
in-game acceleration/boost preview WAVs) using pure numpy + wave.

Outputs:
  scratch/kart_sound_proposals/
    preview_k5_gokart.wav      (125cc 2-stroke kart derived from real eng_k3_*.wav)
    preview_k6_lachswagen.wav  (shopping-cart caster clicks + basket shimmer + hub motor)
    preview_k7_saugjet.wav     (vacuum impeller + suction airflow + brushed motor hum)
    preview_k8_kufen.wav       (snow runner carving + organic brass sleigh bells + wind)
    preview_k9_rakete.wav      (rocket nozzle rumble + smooth turbine spool + jet wash)
    bands/eng_k{5..9}_{low,mid,high,red}.wav
"""
import math
import wave
from pathlib import Path
import numpy as np

RATE = 22050
LOOP_S = 0.72
TARGET_RMS = 0.21
PEAK_CEIL = 0.90
BASE_RPMS = [0.42, 0.68, 0.86, 1.00]
SUFFIXES = ["low", "mid", "high", "red"]

AUDIO_DIR = Path(r"C:\Users\Lenovo\Documents\PlatformIO\Lela\sd_games_examples\lola_kart\audio")
OUT_ROOT = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
    r"\scratch\kart_sound_proposals"
)
BANDS_DIR = OUT_ROOT / "bands"


def read_wav_mono_f32(path: Path) -> tuple[np.ndarray, int]:
    with wave.open(str(path), "rb") as wf:
        sr = wf.getframerate()
        n = wf.getnframes()
        raw = wf.readframes(n)
        ch = wf.getnchannels()
    data = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    if ch > 1:
        data = data.reshape(-1, ch).mean(axis=1)
    return data, sr


def write_wav_mono_i16(path: Path, sig: np.ndarray, sr: int = RATE) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def normalize_rms(sig: np.ndarray, target_rms: float = TARGET_RMS, peak_ceil: float = PEAK_CEIL) -> np.ndarray:
    sig = sig.astype(np.float64)
    sig -= np.mean(sig)
    rms = float(np.sqrt(np.mean(sig * sig))) + 1e-9
    out = sig * (target_rms / rms)
    pk = float(np.max(np.abs(out))) + 1e-9
    if pk > peak_ceil:
        out = out * (peak_ceil / pk)
    return out.astype(np.float32)


def make_seamless_loop(sig: np.ndarray, xfade_s: float = 0.08) -> np.ndarray:
    """Overlap-add crossfade tail into head so loop wrap is seamless."""
    n = len(sig)
    xf = min(int(xfade_s * RATE), n // 4)
    core_len = n - xf
    out = sig[:core_len].astype(np.float64).copy()
    tail = sig[core_len:core_len + xf].astype(np.float64)
    t = np.linspace(0.0, 1.0, xf, endpoint=False)
    fade_out = np.cos(0.5 * math.pi * t)
    fade_in = np.sin(0.5 * math.pi * t)
    out[:xf] = out[:xf] * fade_in + tail * fade_out
    out -= np.mean(out)
    return out.astype(np.float32)


def fft_bandpass(sig: np.ndarray, lo_hz: float, hi_hz: float, roll_hz: float = 0.0, sr: int = RATE) -> np.ndarray:
    """Smooth zero-phase circular FFT bandpass (preserves seamless loop periodicity!)."""
    n = len(sig)
    spec = np.fft.rfft(sig.astype(np.float64))
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    gain = np.ones_like(freqs)
    if lo_hz > 0.0:
        w_lo = max(25.0, roll_hz if roll_hz > 0 else lo_hz * 0.35)
        gain *= np.clip((freqs - (lo_hz - w_lo)) / w_lo, 0.0, 1.0) ** 1.5
    if hi_hz < sr * 0.49:
        w_hi = max(80.0, roll_hz if roll_hz > 0 else hi_hz * 0.35)
        gain *= np.clip(((hi_hz + w_hi) - freqs) / w_hi, 0.0, 1.0) ** 1.5
    return np.fft.irfft(spec * gain, n=n).astype(np.float32)


def fft_shelf_boost(sig: np.ndarray, f_center: float, f_width: float, db_gain: float, sr: int = RATE) -> np.ndarray:
    n = len(sig)
    spec = np.fft.rfft(sig.astype(np.float64))
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    lin = 10.0 ** (db_gain / 20.0) - 1.0
    bell = np.exp(-0.5 * ((freqs - f_center) / max(30.0, f_width)) ** 2)
    return np.fft.irfft(spec * (1.0 + lin * bell), n=n).astype(np.float32)


def periodic_pink_noise(n: int, rng: np.random.Generator, slope: float = 0.55) -> np.ndarray:
    """Strictly periodic colored noise (zero discontinuity on loop wrap!)."""
    spec = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / RATE)
    scale = np.where(freqs > 0, (np.maximum(freqs, 20.0) / 100.0) ** (-slope), 0.0)
    out = np.fft.irfft(spec * scale, n=n).astype(np.float64)
    out /= (np.std(out) + 1e-9)
    return out.astype(np.float32)


def resample_periodic(sig: np.ndarray, ratio: float) -> np.ndarray:
    """Circular linear+cubic-style resampling preserving loop wrap."""
    n = len(sig)
    out_n = max(128, int(round(n / ratio)))
    pos = np.arange(out_n, dtype=np.float64) * ratio
    i1 = np.floor(pos).astype(np.int64) % n
    t = pos - np.floor(pos)
    i0 = (i1 - 1) % n
    i2 = (i1 + 1) % n
    i3 = (i1 + 2) % n
    p0, p1, p2, p3 = sig[i0], sig[i1], sig[i2], sig[i3]
    a = -0.5 * p0 + 1.5 * p1 - 1.5 * p2 + 0.5 * p3
    b = p0 - 2.5 * p1 + 2.0 * p2 - 0.5 * p3
    c = -0.5 * p0 + 0.5 * p2
    return (((a * t + b) * t + c) * t + p1).astype(np.float32)


def modal_ping_periodic(out: np.ndarray, start_s: float, modes: list[tuple[float, float, float]], rng: np.random.Generator | None = None):
    """Add decaying multi-mode metallic/click impulse wrapped circularly into out."""
    n = len(out)
    dur = n / RATE
    s0 = int((start_s % dur) * RATE)
    max_len = min(n, int(0.14 * RATE))
    t = np.arange(max_len, dtype=np.float64) / RATE
    burst = np.zeros(max_len, dtype=np.float64)
    for freq, amp, decay_s in modes:
        ph = rng.uniform(0.0, 2.0 * math.pi) if rng is not None else 0.0
        # Slight soft attack to avoid aliasing click
        env = np.minimum(1.0, t / 0.0008) * np.exp(-t / max(0.001, decay_s))
        burst += amp * env * np.sin(2.0 * math.pi * freq * t + ph)
    idx = (s0 + np.arange(max_len)) % n
    out[idx] += burst


# ---------------------------------------------------------------------------
# 1) Kart 5: Turbo-Gokart (125cc 2-stroke kart from REAL eng_k3_*.wav!)
# ---------------------------------------------------------------------------
def build_k5_gokart() -> list[np.ndarray]:
    pitch_muls = [1.40, 1.48, 1.56, 1.66]
    bands = []
    for sfx, pm in zip(SUFFIXES, pitch_muls):
        raw, sr = read_wav_mono_f32(AUDIO_DIR / f"eng_k3_{sfx}.wav")
        if sr != RATE:
            raw = resample_periodic(raw, sr / RATE)
        # Tile up slightly so loop stays rich & long enough (~0.55..0.85s) after pitch shift
        up = resample_periodic(raw, pm)
        while len(up) < int(0.42 * RATE):
            up = np.concatenate([up, up])
        # Expansion-chamber 2-stroke bark + crisp intake reed saturation
        bark = fft_bandpass(up, 72.0, 4600.0, roll_hz=120.0)
        bark = fft_shelf_boost(bark, 920.0, 420.0, 7.0)
        bark = fft_shelf_boost(bark, 1650.0, 380.0, 4.5)
        bark = fft_shelf_boost(bark, 140.0, 80.0, -3.0)
        # Gentle asymmetric reed grit
        drive = 1.65 + 0.25 * (pm - 1.40) / 0.26
        sat = np.tanh((bark + 0.06 * bark * bark) * drive).astype(np.float32)
        loop = make_seamless_loop(sat, xfade_s=0.045)
        bands.append(normalize_rms(loop, TARGET_RMS, PEAK_CEIL))
    return bands


# ---------------------------------------------------------------------------
# 2) Kart 6: Lachs-Wagen (Supermarkt-Einkaufswagen-Sprinter)
# ---------------------------------------------------------------------------
def build_k6_lachswagen() -> list[np.ndarray]:
    rng = np.random.default_rng(606)
    bands = []
    # Fixed loop length = exact integer number of tile-joint clicks for clean rhythm!
    tile_rates = [9.5, 14.5, 19.0, 23.0]
    hub_hzs = [115.0, 178.0, 240.0, 296.0]
    for bi, (br, tr_hz, motor_hz) in enumerate(zip(BASE_RPMS, tile_rates, hub_hzs)):
        n = int(round(LOOP_S * RATE))
        t = np.arange(n, dtype=np.float64) / RATE
        dur = n / RATE
        out = np.zeros(n, dtype=np.float64)

        # Layer 1: Softer supermarket tile-joint caster clacks (less machine-gunny!)
        n_clacks = max(4, int(round(tr_hz * dur)))
        step = dur / n_clacks
        for ci in range(n_clacks):
            jitter = rng.uniform(-0.10, 0.10) * step
            for w_off, amp_w in ((0.0, 0.28), (0.34 * step, 0.19)):
                s_t = ci * step + w_off + jitter
                f_fork = 540.0 + rng.uniform(-45.0, 55.0)
                f_ring = 1520.0 + rng.uniform(-160.0, 180.0)
                modal_ping_periodic(out, s_t, [
                    (f_fork, amp_w * 0.65, 0.012),
                    (f_ring, amp_w * 0.34, 0.008),
                    (2550.0 + rng.uniform(-180, 220), amp_w * 0.12, 0.014),
                ], rng)

        # Layer 2: Smooth polyurethane wheel rolling rumble on supermarket tiles
        pink = periodic_pink_noise(n, rng, slope=0.68)
        rumble = fft_bandpass(pink, 95.0, 620.0 + 340.0 * br)
        wobble_cyc = max(2, int(round((3.8 + 4.8 * br) * dur)))
        wobble = 0.78 + 0.22 * np.sin(2.0 * math.pi * wobble_cyc * t / dur)
        out += rumble * wobble * (0.72 + 0.34 * br)

        # Layer 3: Gentle chrome wire-basket metallic shimmer on bumps
        rattle_n = periodic_pink_noise(n, rng, slope=0.25)
        rattle = fft_bandpass(rattle_n, 2350.0, 3850.0, roll_hz=260.0)
        mod_cyc = max(3, int(round(tr_hz * dur)))
        gate = np.maximum(0.0, np.sin(2.0 * math.pi * mod_cyc * t / dur)) ** 2.2
        out += rattle * gate * (0.14 + 0.10 * br)

        # Layer 4: Warm compact electric hub-motor whir (stronger pitch cue!)
        m_cyc = max(4, int(round(motor_hz * dur)))
        m_f = m_cyc / dur
        ph = 2.0 * math.pi * m_f * t
        hub = (0.58 * np.sin(ph) + 0.26 * np.sin(2.0 * ph + 0.4) + 0.12 * np.sin(3.0 * ph + 1.1))
        out += hub * (0.34 + 0.22 * br)

        # Warm master roll-off so headphones feel comfy
        out_f = fft_bandpass(out.astype(np.float32), 65.0, 4400.0, roll_hz=350.0)
        bands.append(normalize_rms(out_f, TARGET_RMS, PEAK_CEIL))
    return bands


# ---------------------------------------------------------------------------
# 3) Kart 7: Saug-Jet (Dobby-Staubsauger-Jet)
# ---------------------------------------------------------------------------
def build_k7_saugjet() -> list[np.ndarray]:
    rng = np.random.default_rng(707)
    bands = []
    imp_hzs = [250.0, 385.0, 495.0, 585.0]
    for bi, (br, imp_hz) in enumerate(zip(BASE_RPMS, imp_hzs)):
        n = int(round(LOOP_S * RATE))
        t = np.arange(n, dtype=np.float64) / RATE
        dur = n / RATE
        out = np.zeros(n, dtype=np.float64)

        # Layer 1: Brushed-motor housing hum (warm low-mid weight, zero UFO hollowness)
        h_cyc = max(2, int(round((imp_hz * 0.5) * dur)))
        ph_h = 2.0 * math.pi * (h_cyc / dur) * t
        hum = 0.62 * np.sin(ph_h) + 0.30 * np.sin(2.0 * ph_h + 0.3) + 0.14 * np.sin(3.0 * ph_h + 0.7)
        out += hum * (0.34 + 0.10 * br)

        # Layer 2: Centrifugal impeller whine (tamed harmonics so boost stays silky!)
        i_cyc = max(4, int(round(imp_hz * dur)))
        ph_i = 2.0 * math.pi * (i_cyc / dur) * t
        flut_cyc = max(2, int(round(5.5 * dur)))
        flutter = 0.18 * np.sin(2.0 * math.pi * flut_cyc * t / dur)
        imp = (
            0.55 * np.sin(ph_i + flutter)
            + 0.22 * np.sin(2.0 * ph_i + 0.5 + 1.5 * flutter)
            + 0.08 * np.sin(3.0 * ph_i + 1.2)
        )
        out += imp * (0.19 + 0.13 * br)

        # Layer 3: Thick rushing suction airflow roar (dual-band pink noise, front & center!)
        air_a = periodic_pink_noise(n, rng, slope=0.45)
        air_b = periodic_pink_noise(n, rng, slope=0.35)
        whoosh_lo = fft_bandpass(air_a, 340.0 + 180.0 * br, 1300.0 + 620.0 * br, roll_hz=180.0)
        whoosh_hi = fft_bandpass(air_b, 1300.0 + 420.0 * br, 2900.0 + 650.0 * br, roll_hz=320.0)
        pulse = 0.88 + 0.12 * np.sin(2.0 * math.pi * 6 * t / dur)
        out += whoosh_lo * pulse * (0.98 + 0.58 * br)
        out += whoosh_hi * (0.48 + 0.34 * br)

        # Gentle headphone-safe roll-off above 3.2 kHz
        out_f = fft_bandpass(out.astype(np.float32), 70.0, 3400.0, roll_hz=450.0)
        out_f = fft_shelf_boost(out_f, 1100.0, 480.0, 2.5)
        bands.append(normalize_rms(out_f, TARGET_RMS, PEAK_CEIL))
    return bands


# ---------------------------------------------------------------------------
# 4) Kart 8: Kufen-Express (Weihnachts-Schlitten)
# ---------------------------------------------------------------------------
def build_k8_kufen() -> list[np.ndarray]:
    rng = np.random.default_rng(808)
    bands = []
    bell_rates = [3.0, 4.5, 6.0, 7.5]
    for bi, (br, b_rate) in enumerate(zip(BASE_RPMS, bell_rates)):
        n = int(round(LOOP_S * RATE))
        t = np.arange(n, dtype=np.float64) / RATE
        dur = n / RATE
        out = np.zeros(n, dtype=np.float64)

        # Layer 1: Steel runners carving crisp packed snow (softer so bells shine!)
        snow_lo = fft_bandpass(periodic_pink_noise(n, rng, slope=0.58), 180.0, 780.0 + 320.0 * br, roll_hz=150.0)
        snow_hi = fft_bandpass(periodic_pink_noise(n, rng, slope=0.18), 2200.0, 4600.0, roll_hz=350.0)
        carve_cyc = max(2, int(round((2.6 + 3.0 * br) * dur)))
        carve_mod = 0.72 + 0.28 * np.sin(2.0 * math.pi * carve_cyc * t / dur)
        out += snow_lo * carve_mod * (0.44 + 0.22 * br)
        out += snow_hi * (0.20 + 0.16 * br)

        # Layer 2: Cold alpine rushing wind (gentle backdrop)
        wind_n = periodic_pink_noise(n, rng, slope=0.52)
        wind = fft_bandpass(wind_n, 240.0 + 260.0 * br, 920.0 + 860.0 * br, roll_hz=220.0)
        out += wind * (0.32 + 0.28 * br)

        # Layer 3: Prominent joyful brass sleigh-bell jingle cluster!
        n_shakes = max(2, int(round(b_rate * dur)))
        step = dur / n_shakes
        for si in range(n_shakes):
            base_t = si * step + rng.uniform(-0.04, 0.04) * step
            for sub_off, amp_s in ((0.0, 0.78), (0.28 * step, 0.52)):
                st = base_t + sub_off
                det = rng.uniform(0.96, 1.04)
                modal_ping_periodic(out, st, [
                    (2080.0 * det, amp_s * 0.44, 0.055),
                    (2690.0 * det, amp_s * 0.38, 0.046),
                    (3340.0 * det, amp_s * 0.28, 0.036),
                    (4120.0 * det, amp_s * 0.18, 0.026),
                ], rng)

        # Subtle low wooden-sleigh resonance so it has warm weight on headphones
        wood_n = periodic_pink_noise(n, rng, slope=0.80)
        wood = fft_bandpass(wood_n, 65.0, 190.0, roll_hz=50.0)
        out += wood * (0.42 + 0.20 * br)

        out_f = fft_bandpass(out.astype(np.float32), 55.0, 5200.0, roll_hz=400.0)
        bands.append(normalize_rms(out_f, TARGET_RMS, PEAK_CEIL))
    return bands


# ---------------------------------------------------------------------------
# 5) Kart 9: Traum-Rakete (Weltraum-Rakete / Jet-Nachbrenner)
# ---------------------------------------------------------------------------
def build_k9_rakete() -> list[np.ndarray]:
    rng = np.random.default_rng(909)
    bands = []
    turb_hzs = [215.0, 340.0, 455.0, 565.0]
    for bi, (br, t_hz) in enumerate(zip(BASE_RPMS, turb_hzs)):
        n = int(round(LOOP_S * RATE))
        t = np.arange(n, dtype=np.float64) / RATE
        dur = n / RATE
        out = np.zeros(n, dtype=np.float64)

        # Layer 1: Deep rocket-nozzle combustion rumble & crackle (warm & thunderous!)
        sub_n = periodic_pink_noise(n, rng, slope=0.85)
        rumble = fft_bandpass(sub_n, 48.0, 290.0 + 130.0 * br, roll_hz=70.0)
        # Asymmetric rocket roar crackle (gentle soft-clipping texture)
        crackle_n = periodic_pink_noise(n, rng, slope=0.55)
        crackle = np.tanh(crackle_n * (1.2 + 0.8 * br)) * 0.45
        crackle = fft_bandpass(crackle.astype(np.float32), 90.0, 480.0 + 220.0 * br, roll_hz=90.0)
        out += rumble * (0.95 + 0.35 * br)
        out += crackle * (0.52 + 0.32 * br)

        # Layer 2: Smooth jet-turbine compressor spool (warm & silky, zero laser/UFO sweep)
        cy = max(4, int(round(t_hz * dur)))
        ph = 2.0 * math.pi * (cy / dur) * t
        turb = (
            0.52 * np.sin(ph)
            + 0.24 * np.sin(2.0 * ph + 0.6)
            + 0.10 * np.sin(3.0 * ph + 1.1)
        )
        # Soft breathy modulation so it breathes like real turbine air
        bm = 0.86 + 0.14 * np.sin(2.0 * math.pi * 4 * t / dur)
        out += turb * bm * (0.14 + 0.20 * br)

        # Layer 3: High-velocity jet-wash exhaust roar (swells dynamically on high RPM!)
        wash_n = periodic_pink_noise(n, rng, slope=0.40)
        wash = fft_bandpass(wash_n, 460.0 + 220.0 * br, 2050.0 + 1050.0 * br, roll_hz=260.0)
        out += wash * (0.48 + 0.56 * br)

        # Gentle low-end saturation for punchy rocket weight
        sat = np.tanh(out * 1.18).astype(np.float32)
        out_f = fft_bandpass(sat, 42.0, 3900.0, roll_hz=450.0)
        bands.append(normalize_rms(out_f, TARGET_RMS, PEAK_CEIL))
    return bands


# ---------------------------------------------------------------------------
# Simulate exact C++ LelaHostAudio.cpp 2-band crossfade + RPM playback!
# ---------------------------------------------------------------------------
def render_ingame_preview(bands: list[np.ndarray], base_rpms: list[float], style: str) -> np.ndarray:
    dur_s = 10.0
    total = int(dur_s * RATE)
    out = np.zeros(total, dtype=np.float32)
    pos = [0.0, 0.0, 0.0, 0.0]
    lp1 = 0.0
    cur_rpm = 0.30
    cur_load = 0.25
    cur_boost = 0.0
    cur_shift = 0.0
    two_pi = 2.0 * math.pi

    is_geared = (style == "gokart")
    for i in range(total):
        t = i / RATE
        shift_tgt = 0.0
        boost_tgt = 0.0
        if t < 0.8:
            # Idle / grid launch
            rpm_tgt = 0.28 + 0.04 * math.sin(2.0 * math.pi * 1.8 * t)
            load_tgt = 0.20
        elif t < 6.8:
            u = (t - 0.8) / 6.0
            if is_geared:
                # 4 crisp shifter-kart gears
                if u < 0.20:
                    g = u / 0.20
                    rpm_tgt = 0.38 + 0.56 * g
                elif u < 0.42:
                    g = (u - 0.20) / 0.22
                    rpm_tgt = 0.56 + 0.40 * g
                    if g < 0.06:
                        shift_tgt = 1.0
                elif u < 0.68:
                    g = (u - 0.42) / 0.26
                    rpm_tgt = 0.66 + 0.32 * g
                    if g < 0.05:
                        shift_tgt = 1.0
                else:
                    g = (u - 0.68) / 0.32
                    rpm_tgt = 0.72 + 0.28 * g
                    if g < 0.04:
                        shift_tgt = 1.0
                load_tgt = 0.92
            else:
                # Smooth non-linear continuous ramp (electric/vacuum/sled/rocket)
                rpm_tgt = 0.30 + 0.70 * (1.0 - (1.0 - u) ** 1.75)
                load_tgt = 0.65 + 0.30 * u
        elif t < 8.8:
            # Turbo boost surge!
            bu = (t - 6.8) / 2.0
            rpm_tgt = 1.00 + 0.14 * min(1.0, bu * 3.0)
            load_tgt = 1.0
            boost_tgt = 1.0
        else:
            # Lift-off coast down
            cu = (t - 8.8) / 1.2
            rpm_tgt = max(0.28, 1.08 - 0.78 * cu)
            load_tgt = 0.15

        cur_rpm += (rpm_tgt - cur_rpm) * 0.0022
        cur_load += (load_tgt - cur_load) * 0.0020
        cur_boost += (boost_tgt - cur_boost) * 0.0030
        cur_shift += (shift_tgt - cur_shift) * 0.015

        # Find closest 2 bands (mirrors LelaHostAudio.cpp)
        dists = [(abs(cur_rpm - base_rpms[b]), b) for b in range(4)]
        dists.sort()
        dA, bA = dists[0]
        dB, bB = dists[1]
        wA = dB / max(0.001, dA + dB)
        wB = 1.0 - wA

        sig = 0.0
        for b, w in ((bA, wA), (bB, wB)):
            if w < 0.02:
                continue
            buf = bands[b]
            blen = len(buf)
            ratio = max(0.28, min(2.05, cur_rpm / base_rpms[b]))
            p = pos[b]
            i0 = int(p) % blen
            i1 = (i0 + 1) % blen
            frac = p - math.floor(p)
            sig += w * (float(buf[i0]) * (1.0 - frac) + float(buf[i1]) * frac)
            p += ratio
            if p >= blen:
                p -= blen
            pos[b] = p

        # Load-dependent warm lowpass filter (mirrors C++)
        fc = 1600.0 + cur_load * 4200.0 + cur_boost * 1400.0
        a = (two_pi * fc) / (two_pi * fc + RATE)
        lp1 += a * (sig - lp1)

        env = (0.64 + 0.30 * cur_load + 0.18 * cur_boost) * (1.0 - 0.62 * cur_shift)
        out[i] = lp1 * env

    # Gentle 40ms fade in/out on preview clip
    fn = int(0.04 * RATE)
    fade = np.linspace(0.0, 1.0, fn, dtype=np.float32)
    out[:fn] *= fade
    out[-fn:] *= fade[::-1]
    return normalize_rms(out, 0.21, 0.90)


def check_metrics(label: str, sig: np.ndarray) -> str:
    rms = float(np.sqrt(np.mean(sig * sig)))
    pk = float(np.max(np.abs(sig)))
    seam = float(abs(float(sig[-1]) - float(sig[0])))
    return f"{label:26s} len={len(sig)/RATE:.2f}s  rms={rms:.3f}  peak={pk:.3f}  seam={seam:.4f}"


def main():
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    BANDS_DIR.mkdir(parents=True, exist_ok=True)

    specs = [
        (5, "gokart",     "preview_k5_gokart.wav",     build_k5_gokart),
        (6, "lachswagen", "preview_k6_lachswagen.wav", build_k6_lachswagen),
        (7, "saugjet",    "preview_k7_saugjet.wav",    build_k7_saugjet),
        (8, "kufen",      "preview_k8_kufen.wav",      build_k8_kufen),
        (9, "rakete",     "preview_k9_rakete.wav",     build_k9_rakete),
    ]

    for kidx, style, prev_name, builder in specs:
        bands = builder()
        print(f"=== Kart {kidx} ({style}) ===")
        for sfx, b in zip(SUFFIXES, bands):
            bpath = BANDS_DIR / f"eng_k{kidx}_{sfx}.wav"
            write_wav_mono_i16(bpath, b, RATE)
            print("  " + check_metrics(bpath.name, b))
        prev = render_ingame_preview(bands, BASE_RPMS, style)
        ppath = OUT_ROOT / prev_name
        write_wav_mono_i16(ppath, prev, RATE)
        print("  -> " + check_metrics(ppath.name, prev))

    print(f"OK all 5 kart previews written to {OUT_ROOT}")


if __name__ == "__main__":
    main()
