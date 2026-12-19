#!/usr/bin/env python3
"""
Slice 4 seamless, pitch-flattened, phase-locked RPM loops for Kart 2 (Zoomie-GT)
directly from the user's real 6-cylinder onboard recording.

Output (mono 16-bit PCM, 22050 Hz) in sd_games_examples/lola_kart/audio/:
  - eng_k2_low.wav   (210.0 Hz firing = 4,200 RPM, t= 0.72.. 1.82s)
  - eng_k2_mid.wav   (316.0 Hz firing = 6,320 RPM, t= 2.35.. 3.50s)
  - eng_k2_high.wav  (378.0 Hz firing = 7,560 RPM, t=15.00..16.40s)
  - eng_k2_red.wav   (424.0 Hz firing = 8,480 RPM, t=19.75..21.15s)
"""
import argparse
import subprocess
import wave
from pathlib import Path
import numpy as np

RATE = 22050
SRC_DEFAULT = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
    r"\.user_uploaded\uploaded_media_1797642305489.wav"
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


def quad_interp(mag: np.ndarray, idx: int) -> float:
    if idx <= 0 or idx >= len(mag) - 1:
        return float(idx)
    a, b, c = float(mag[idx - 1]), float(mag[idx]), float(mag[idx + 1])
    denom = a - 2.0 * b + c
    if abs(denom) < 1e-12:
        return float(idx)
    return float(idx) + 0.5 * (a - c) / denom


def track_firing_hz(seg: np.ndarray, expected_hz: float, sr: int = RATE) -> tuple[np.ndarray, np.ndarray]:
    nfft = 16384
    df = sr / nfft
    win_len = int(0.14 * sr)
    hop = int(0.02 * sr)
    hann = np.hanning(win_len).astype(np.float32)
    centers, ests = [], []
    lo_c = expected_hz * 0.84
    hi_c = expected_hz * 1.16

    for start in range(0, max(1, len(seg) - win_len + 1), hop):
        frame = seg[start:start + win_len]
        if len(frame) < win_len:
            break
        mag = np.abs(np.fft.rfft(frame * hann, n=nfft))
        sub_ests, sub_wts = [], []
        for mult, wt in ((1.0, 2.0), (0.5, 0.9)):
            flo = int(max(1, (lo_c * mult) / df))
            fhi = int(min(len(mag) - 2, (hi_c * mult) / df))
            if fhi <= flo + 2:
                continue
            sub = mag[flo:fhi]
            pk_rel = int(np.argmax(sub))
            pk_idx = flo + pk_rel
            snr = float(sub[pk_rel]) / (float(np.median(sub)) + 1e-9)
            if snr > 2.0:
                f_est = quad_interp(mag, pk_idx) * df / mult
                sub_ests.append(f_est)
                sub_wts.append(snr * wt)
        if sub_ests:
            arr_e = np.array(sub_ests, dtype=np.float64)
            arr_w = np.array(sub_wts, dtype=np.float64)
            med_e = float(np.median(arr_e))
            keep = np.abs(arr_e - med_e) / max(med_e, 1.0) < 0.05
            f_frame = float(np.sum(arr_e[keep] * arr_w[keep]) / np.sum(arr_w[keep])) if np.any(keep) else med_e
        else:
            f_frame = expected_hz
        centers.append(start + 0.5 * win_len)
        ests.append(f_frame)

    if not ests:
        return np.array([0.0, float(len(seg) - 1)]), np.array([expected_hz, expected_hz])
    ests = np.array(ests, dtype=np.float64)
    med = np.copy(ests)
    for i in range(len(ests)):
        med[i] = np.median(ests[max(0, i - 2):min(len(ests), i + 3)])
    pad = np.pad(med, (2, 2), mode="edge")
    smooth = np.convolve(pad, np.ones(5, dtype=np.float64) / 5.0, mode="valid")
    return np.array(centers, dtype=np.float64), smooth


def flatten_pitch(seg: np.ndarray, expected_hz: float, target_hz: float, sr: int = RATE):
    centers, f_smooth = track_firing_hz(seg, expected_hz, sr)
    sample_idx = np.arange(len(seg), dtype=np.float64)
    f_inst = np.interp(sample_idx, centers, f_smooth)
    pos_list = []
    p = 0.0
    n_max = len(seg) - 2.0
    while p < n_max:
        pos_list.append(p)
        fi = f_inst[int(p)]
        if fi < 40.0:
            fi = target_hz
        pos_step = np.clip(target_hz / fi, 0.78, 1.28)
        p += pos_step
    flat = catmull_rom_resample(seg, np.array(pos_list, dtype=np.float64))
    return flat, f_smooth


def phase_locked_loop(clip: np.ndarray, target_hz: float, desired_dur: float = 0.65, xfade_ms: float = 90.0, sr: int = RATE) -> np.ndarray:
    xf = int(xfade_ms * 0.001 * sr)
    period = sr / target_hz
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

    u = np.linspace(0.0, 1.0, xf, endpoint=False, dtype=np.float64)
    fade_in = np.sin(u * (0.5 * np.pi))
    fade_out = np.cos(u * (0.5 * np.pi))
    loop = clip[:best_len].astype(np.float64).copy()
    loop[:xf] = clip[best_len:best_len + xf].astype(np.float64) * fade_out + clip[:xf].astype(np.float64) * fade_in
    loop -= np.mean(loop)
    print(f"    loop_len={best_len} ({best_len/sr:.3f}s), seam_corr={best_corr:.4f}")
    return loop.astype(np.float32)


def normalize_rms(sig: np.ndarray, target_rms: float = TARGET_RMS, peak_ceil: float = PEAK_CEIL) -> np.ndarray:
    x = sig.astype(np.float64).copy()
    x -= np.mean(x)
    rms = float(np.sqrt(np.mean(x * x))) + 1e-12
    x *= (target_rms / rms)
    pk = float(np.max(np.abs(x)))
    if pk > peak_ceil:
        x = np.tanh(x * (1.0 / peak_ceil)) * peak_ceil
    return x.astype(np.float32)


def save_wav_i16(path: Path, sig: np.ndarray, sr: int = RATE):
    pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def measure_stats(sig: np.ndarray, expected_f3: float, sr: int = RATE):
    x = sig.astype(np.float64)
    rms = float(np.sqrt(np.mean(x * x)))
    pk = float(np.max(np.abs(x)))
    nfft = 32768
    df = sr / nfft
    mag = np.abs(np.fft.rfft(x * np.hanning(len(x)), n=nfft)) + 1e-12
    freqs = np.fft.rfftfreq(nfft, 1.0 / sr)
    pwr = mag * mag
    tot = float(np.sum(pwr))

    def peak_near(tf: float, tol: float = 0.08):
        idxs = np.where((freqs >= tf * (1.0 - tol)) & (freqs <= tf * (1.0 + tol)))[0]
        if len(idxs) == 0:
            return 0.0
        return quad_interp(mag, int(idxs[int(np.argmax(mag[idxs]))])) * df

    f3 = peak_near(expected_f3)
    f15 = peak_near(expected_f3 * 0.5)
    cent = float(np.sum(freqs * pwr) / tot)
    return {"dur": len(x) / sr, "rms": rms, "peak": pk, "f3": f3, "f15": f15, "cent": cent}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", type=Path, default=SRC_DEFAULT)
    ap.add_argument("--out", type=Path, default=OUT_DIR)
    args = ap.parse_args()

    args.out.mkdir(parents=True, exist_ok=True)
    full = decode_mono_f32(args.src, RATE)
    print(f"Decoding {args.src.name}: {len(full)/RATE:.2f}s ({len(full)} samples)")

    specs = [
        ("low",   0.72,  1.82, 210.0, 0.65),
        ("mid",   2.35,  3.50, 316.0, 0.65),
        ("high", 15.00, 16.40, 378.0, 0.65),
        ("red",  19.75, 21.15, 424.0, 0.65),
    ]

    stats = {}
    for name, t0, t1, target_hz, dur in specs:
        print(f"\n[{name}] slicing {t0:.2f}..{t1:.2f}s -> target 3x={target_hz:.1f} Hz ({target_hz*20:.0f} RPM)")
        seg = full[int(t0 * RATE):int(t1 * RATE)]
        flat, f_trk = flatten_pitch(seg, target_hz, target_hz, RATE)
        print(f"    tracked 3x: min={f_trk.min():.1f} max={f_trk.max():.1f} mean={f_trk.mean():.1f} Hz")
        loop = normalize_rms(phase_locked_loop(flat, target_hz, desired_dur=dur, xfade_ms=90.0, sr=RATE))
        out_path = args.out / f"eng_k2_{name}.wav"
        save_wav_i16(out_path, loop, RATE)
        st = measure_stats(loop, target_hz, RATE)
        stats[name] = st
        print(
            f"  SAVED {out_path.name}: dur={st['dur']:.3f}s rms={st['rms']:.3f} pk={st['peak']:.3f} "
            f"3x={st['f3']:.2f}Hz ({st['f3']*20:.0f} RPM) 1.5x={st['f15']:.1f}Hz cent={st['cent']:.0f}Hz"
        )

    max_f3 = stats["red"]["f3"]
    base_rpms = [stats[n]["f3"] / max_f3 for n in ("low", "mid", "high", "red")]
    print("\nMeasured BASE_RPM_MAP[2]:", ", ".join(f"{r:.3f}" for r in base_rpms))


if __name__ == "__main__":
    main()
