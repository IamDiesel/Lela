#!/usr/bin/env python3
"""
Slice 4 seamless, pitch-flattened, phase-locked RPM loops for Kart 1 (Klassik-Flitzer)
directly from the user's real F1 V10 onboard cockpit recording.

Output (mono 16-bit PCM, 22050 Hz) in sd_games_examples/lola_kart/audio/:
  - eng_k1_low.wav   (108.0 Hz crank =  6,480 RPM, derived from flattened mid loop)
  - eng_k1_mid.wav   (204.0 Hz crank = 12,240 RPM, t=26.35..27.35s)
  - eng_k1_high.wav  (255.0 Hz crank = 15,300 RPM, t=41.10..42.35s)
  - eng_k1_red.wav   (300.0 Hz crank = 18,000 RPM, t=45.70..46.85s)
"""
import argparse
import subprocess
import wave
from pathlib import Path
import numpy as np

RATE = 22050
SRC_DEFAULT = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
    r"\.user_uploaded\uploaded_media_1797638862214.wav"
)
OUT_DIR = Path(r"C:\Users\Lenovo\Documents\PlatformIO\Lela\sd_games_examples\lola_kart\audio")
FFMPEG = Path(
    r"C:\Users\Lenovo\AppData\Local\Microsoft\WinGet\Packages"
    r"\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe"
    r"\ffmpeg-9.0.2-full_build\bin\ffmpeg.exe"
)

TARGET_RMS = 0.21
PEAK_CEIL = 0.90


def decode_mono_f32(path: Path, sr: int = RATE) -> np.ndarray:
    cmd = [str(FFMPEG), "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"]
    p = subprocess.run(cmd, capture_output=True)
    if p.returncode != 0:
        raise RuntimeError(f"ffmpeg failed: {p.stderr.decode('utf-8', 'ignore')}")
    return np.frombuffer(p.stdout, dtype=np.float32).copy()


def catmull_rom_resample(sig: np.ndarray, pos: np.ndarray) -> np.ndarray:
    n = len(sig)
    i1 = np.floor(pos).astype(np.int64)
    t = (pos - i1).astype(np.float64)
    i0 = np.clip(i1 - 1, 0, n - 1)
    i1c = np.clip(i1, 0, n - 1)
    i2 = np.clip(i1 + 1, 0, n - 1)
    i3 = np.clip(i1 + 2, 0, n - 1)
    p0, p1, p2, p3 = sig[i0], sig[i1c], sig[i2], sig[i3]
    a = -0.5 * p0 + 1.5 * p1 - 1.5 * p2 + 0.5 * p3
    b = p0 - 2.5 * p1 + 2.0 * p2 - 0.5 * p3
    c = -0.5 * p0 + 0.5 * p2
    d = p1
    return (((a * t + b) * t + c) * t + d).astype(np.float32)


def catmull_rom_periodic(sig: np.ndarray, pos: np.ndarray) -> np.ndarray:
    n = len(sig)
    i1 = np.floor(pos).astype(np.int64)
    t = (pos - i1).astype(np.float64)
    p0 = sig[(i1 - 1) % n]
    p1 = sig[i1 % n]
    p2 = sig[(i1 + 1) % n]
    p3 = sig[(i1 + 2) % n]
    a = -0.5 * p0 + 1.5 * p1 - 1.5 * p2 + 0.5 * p3
    b = p0 - 2.5 * p1 + 2.0 * p2 - 0.5 * p3
    c = -0.5 * p0 + 0.5 * p2
    d = p1
    return (((a * t + b) * t + c) * t + d).astype(np.float32)


def quad_interp(mag: np.ndarray, idx: int) -> float:
    if idx <= 0 or idx >= len(mag) - 1:
        return float(idx)
    a, b, c = float(mag[idx - 1]), float(mag[idx]), float(mag[idx + 1])
    denom = a - 2.0 * b + c
    if abs(denom) < 1e-12:
        return float(idx)
    return float(idx) + 0.5 * (a - c) / denom


def track_crank_hz(seg: np.ndarray, expected_hz: float, sr: int = RATE) -> tuple[np.ndarray, np.ndarray]:
    nfft = 16384
    df = sr / nfft
    win_len = int(0.12 * sr)
    hop = int(0.02 * sr)
    hann = np.hanning(win_len).astype(np.float32)
    centers = []
    ests = []
    lo_c = expected_hz * 0.82
    hi_c = expected_hz * 1.18
    for start in range(0, max(1, len(seg) - win_len + 1), hop):
        frame = seg[start:start + win_len]
        if len(frame) < win_len:
            break
        mag = np.abs(np.fft.rfft(frame * hann, n=nfft))
        # Estimate using strongest peak near 5.0x and 7.5x, weighted by SNR/energy
        sub_ests = []
        sub_wts = []
        for mult in (2.5, 5.0, 7.5):
            flo = int(max(1, (lo_c * mult) / df))
            fhi = int(min(len(mag) - 2, (hi_c * mult) / df))
            if fhi <= flo + 2:
                continue
            sub = mag[flo:fhi]
            pk_rel = int(np.argmax(sub))
            pk_idx = flo + pk_rel
            pk_val = float(sub[pk_rel])
            med_val = float(np.median(sub)) + 1e-9
            snr = pk_val / med_val
            if snr > 2.2:
                f_est = quad_interp(mag, pk_idx) * df / mult
                sub_ests.append(f_est)
                sub_wts.append(snr * (1.5 if mult == 5.0 else (1.2 if mult == 7.5 else 0.7)))
        if sub_ests:
            # Reject outliers far from weighted median
            arr_e = np.array(sub_ests, dtype=np.float64)
            arr_w = np.array(sub_wts, dtype=np.float64)
            med_e = float(np.median(arr_e))
            keep = np.abs(arr_e - med_e) / max(med_e, 1.0) < 0.04
            f_frame = float(np.sum(arr_e[keep] * arr_w[keep]) / np.sum(arr_w[keep])) if np.any(keep) else med_e
        else:
            f_frame = expected_hz
        centers.append(start + 0.5 * win_len)
        ests.append(f_frame)
    if not ests:
        return np.array([0.0, float(len(seg) - 1)]), np.array([expected_hz, expected_hz])
    ests = np.array(ests, dtype=np.float64)
    # 5-point moving median then 5-point moving average
    med = np.copy(ests)
    for i in range(len(ests)):
        a = max(0, i - 2)
        b = min(len(ests), i + 3)
        med[i] = np.median(ests[a:b])
    kernel = np.ones(5, dtype=np.float64) / 5.0
    pad = np.pad(med, (2, 2), mode="edge")
    smooth = np.convolve(pad, kernel, mode="valid")
    return np.array(centers, dtype=np.float64), smooth


def flatten_pitch(seg: np.ndarray, expected_hz: float, target_hz: float, sr: int = RATE) -> tuple[np.ndarray, np.ndarray]:
    centers, f_smooth = track_crank_hz(seg, expected_hz, sr)
    # Interpolate instantaneous frequency at every source sample
    sample_idx = np.arange(len(seg), dtype=np.float64)
    f_inst = np.interp(sample_idx, centers, f_smooth)
    # Integrate dt_src = target_hz / f_inst(t_src)
    pos_list = []
    p = 0.0
    n_max = len(seg) - 2.0
    while p < n_max:
        pos_list.append(p)
        fi = f_inst[int(p)]
        if fi < 40.0:
            fi = target_hz
        step = target_hz / fi
        p += np.clip(step, 0.72, 1.38)
    pos = np.array(pos_list, dtype=np.float64)
    flat = catmull_rom_resample(seg, pos)
    return flat, f_smooth


def phase_locked_loop(clip: np.ndarray, target_hz: float, desired_dur: float = 0.65, xfade_ms: float = 90.0, sr: int = RATE) -> np.ndarray:
    xf = int(xfade_ms * 0.001 * sr)
    period = sr / target_hz
    # Ensure desired_dur fits comfortably with xfade tail
    max_loop = len(clip) - xf - int(0.02 * sr)
    if max_loop < int(0.25 * sr):
        raise ValueError(f"Clip too short for loop: {len(clip) / sr:.3f}s")
    base_len = int(min(desired_dur * sr, max_loop - int(2.0 * period)))
    search_rad = int(round(1.5 * period))
    lo = max(int(0.22 * sr), base_len - search_rad)
    hi = min(max_loop, base_len + search_rad)

    head = clip[:xf].astype(np.float64)
    head_norm = np.linalg.norm(head) + 1e-12
    best_len = base_len
    best_corr = -1e9
    for L in range(lo, hi + 1):
        tail = clip[L:L + xf].astype(np.float64)
        corr = float(np.dot(head, tail) / (head_norm * (np.linalg.norm(tail) + 1e-12)))
        if corr > best_corr:
            best_corr = corr
            best_len = L

    # Equal-power crossfade tail into head
    u = np.linspace(0.0, 1.0, xf, endpoint=False, dtype=np.float64)
    fade_in = np.sin(u * (0.5 * np.pi))
    fade_out = np.cos(u * (0.5 * np.pi))
    loop = clip[:best_len].astype(np.float64).copy()
    loop[:xf] = clip[best_len:best_len + xf].astype(np.float64) * fade_out + clip[:xf].astype(np.float64) * fade_in
    loop -= np.mean(loop)
    print(f"    loop_len={best_len} ({best_len/sr:.3f}s), seam_corr={best_corr:.4f}")
    return loop.astype(np.float32)


def build_low_from_mid(mid_loop: np.ndarray, mid_hz: float, low_hz: float, sr: int = RATE) -> np.ndarray:
    ratio = low_hz / mid_hz  # < 1.0 => slows down and lowers pitch
    # Choose integer number of mid cycles so output is ~0.65..0.95s and strictly periodic
    mid_dur = len(mid_loop) / sr
    # Output duration for 1 mid cycle is mid_dur / ratio
    out_one_cycle = mid_dur / ratio
    if out_one_cycle <= 1.25:
        n_cycles = 1
    else:
        n_cycles = 1
    # Exact sample count representing n_cycles of mid_loop at ratio
    src_len = n_cycles * len(mid_loop)
    out_len = int(round(src_len / ratio))
    # Map uniformly around the periodic mid loop so seam matches exactly!
    pos = np.arange(out_len, dtype=np.float64) * (src_len / out_len)
    low = catmull_rom_periodic(mid_loop, pos)

    # Gentle FFT-domain low-mid exhaust body warmth (+2.5 dB bell centered at 260 Hz)
    spec = np.fft.rfft(low.astype(np.float64))
    freqs = np.fft.rfftfreq(len(low), 1.0 / sr)
    # Log-frequency Gaussian bell centered at 260 Hz
    log_dist = np.log2(np.maximum(freqs, 20.0) / 260.0)
    gain_db = 2.5 * np.exp(-0.5 * (log_dist / 0.72) ** 2)
    # Slight smooth attenuation above 3.8 kHz so pitch-down doesn't sound overly thin/hissy
    gain_db -= 1.5 * (1.0 / (1.0 + np.exp(-(freqs - 4200.0) / 600.0)))
    gain_lin = 10.0 ** (gain_db / 20.0)
    low_eq = np.fft.irfft(spec * gain_lin, n=len(low))
    low_eq -= np.mean(low_eq)
    return low_eq.astype(np.float32)


def normalize_rms(sig: np.ndarray, target_rms: float = TARGET_RMS, peak_ceil: float = PEAK_CEIL) -> np.ndarray:
    x = sig.astype(np.float64).copy()
    x -= np.mean(x)
    rms = float(np.sqrt(np.mean(x * x))) + 1e-12
    x *= (target_rms / rms)
    pk = float(np.max(np.abs(x)))
    if pk > peak_ceil:
        # Gentle soft clip only on peaks above ceiling
        x = np.tanh(x * (1.0 / peak_ceil)) * peak_ceil
    return x.astype(np.float32)


def save_wav_i16(path: Path, sig: np.ndarray, sr: int = RATE):
    pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def measure_stats(sig: np.ndarray, expected_crank_hz: float, sr: int = RATE):
    x = sig.astype(np.float64)
    rms = float(np.sqrt(np.mean(x * x)))
    pk = float(np.max(np.abs(x)))
    nfft = 32768
    df = sr / nfft
    w = x * np.hanning(len(x))
    mag = np.abs(np.fft.rfft(w, n=nfft)) + 1e-12
    freqs = np.fft.rfftfreq(nfft, 1.0 / sr)
    pwr = mag * mag
    tot = float(np.sum(pwr))

    def peak_near(target_f: float, tol: float = 0.08):
        m = (freqs >= target_f * (1.0 - tol)) & (freqs <= target_f * (1.0 + tol))
        idxs = np.where(m)[0]
        if len(idxs) == 0:
            return 0.0
        pk_i = idxs[int(np.argmax(mag[idxs]))]
        return quad_interp(mag, int(pk_i)) * df

    f1 = peak_near(expected_crank_hz)
    f5 = peak_near(expected_crank_hz * 5.0)
    f75 = peak_near(expected_crank_hz * 7.5)
    meas_crank = f5 / 5.0 if f5 > 0 else f1

    cent = float(np.sum(freqs * pwr) / tot)
    m_flat = (freqs >= 150.0) & (freqs <= 8000.0)
    flat = float(np.exp(np.mean(np.log(pwr[m_flat]))) / np.mean(pwr[m_flat]))
    e_12_50 = 100.0 * float(np.sum(pwr[(freqs >= 1200.0) & (freqs < 5000.0)]) / tot)
    return {
        "dur": len(x) / sr,
        "rms": rms,
        "peak": pk,
        "f1": f1,
        "f5": f5,
        "f75": f75,
        "crank": meas_crank,
        "cent": cent,
        "flat": flat,
        "e_12_50": e_12_50,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", type=Path, default=SRC_DEFAULT)
    ap.add_argument("--out", type=Path, default=OUT_DIR)
    ap.add_argument("--mid-start", type=float, default=26.35)
    ap.add_argument("--mid-end", type=float, default=27.35)
    ap.add_argument("--mid-hz", type=float, default=204.0)
    ap.add_argument("--high-start", type=float, default=41.10)
    ap.add_argument("--high-end", type=float, default=42.35)
    ap.add_argument("--high-hz", type=float, default=255.0)
    ap.add_argument("--red-start", type=float, default=45.70)
    ap.add_argument("--red-end", type=float, default=46.85)
    ap.add_argument("--red-hz", type=float, default=300.0)
    ap.add_argument("--low-hz", type=float, default=108.0)
    args = ap.parse_args()

    args.out.mkdir(parents=True, exist_ok=True)
    print(f"Decoding: {args.src}")
    full = decode_mono_f32(args.src, RATE)
    print(f"Source duration: {len(full)/RATE:.2f}s ({len(full)} samples)")

    specs = [
        ("mid",  args.mid_start,  args.mid_end,  args.mid_hz,  0.65),
        ("high", args.high_start, args.high_end, args.high_hz, 0.65),
        ("red",  args.red_start,  args.red_end,  args.red_hz,  0.65),
    ]

    loops = {}
    for name, t0, t1, target_hz, dur in specs:
        print(f"\n[{name}] slicing {t0:.2f}..{t1:.2f}s -> target crank {target_hz:.1f} Hz ({target_hz*60:.0f} RPM)")
        seg = full[int(t0 * RATE):int(t1 * RATE)]
        flat, f_trk = flatten_pitch(seg, target_hz, target_hz, RATE)
        print(f"    tracked crank: min={f_trk.min():.1f} max={f_trk.max():.1f} mean={f_trk.mean():.1f} Hz")
        loop = phase_locked_loop(flat, target_hz, desired_dur=dur, xfade_ms=90.0, sr=RATE)
        loops[name] = normalize_rms(loop)

    print(f"\n[low] deriving from mid ({args.mid_hz:.1f} Hz -> {args.low_hz:.1f} Hz, +2.5dB @ 260Hz)")
    low_raw = build_low_from_mid(loops["mid"], args.mid_hz, args.low_hz, RATE)
    loops["low"] = normalize_rms(low_raw)

    target_hz_map = {
        "low": args.low_hz,
        "mid": args.mid_hz,
        "high": args.high_hz,
        "red": args.red_hz,
    }
    stats = {}
    for name in ("low", "mid", "high", "red"):
        out_path = args.out / f"eng_k1_{name}.wav"
        save_wav_i16(out_path, loops[name], RATE)
        st = measure_stats(loops[name], target_hz_map[name], RATE)
        stats[name] = st
        print(
            f"  SAVED {out_path.name}: dur={st['dur']:.3f}s rms={st['rms']:.3f} pk={st['peak']:.3f} "
            f"crank={st['crank']:.2f}Hz (1x={st['f1']:.1f} 5x={st['f5']:.1f} 7.5x={st['f75']:.1f}) "
            f"cent={st['cent']:.0f}Hz flat={st['flat']:.4f} 1.2-5k={st['e_12_50']:.1f}%"
        )

    max_crank = stats["red"]["crank"]
    base_rpms = [stats[n]["crank"] / max_crank for n in ("low", "mid", "high", "red")]
    print("\nMeasured BASE_RPM_MAP[1]:", ", ".join(f"{r:.3f}" for r in base_rpms))


if __name__ == "__main__":
    main()
