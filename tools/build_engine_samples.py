#!/usr/bin/env python3
"""
Builds 12 seamless mono 16-bit PCM WAV loops (22050 Hz) for Lola Kart's
Multi-RPM Sample Engine:
  k1: Klassik-Flitzer (V10, 6-Gang)
  k2: Zoomie-GT       (V6, 5-Gang)
  k3: Karton-Racer    (2-Takter, 4-Gang)
  k4: Kratzbaum-Buggy (Cross-Plane V8, 4-Gang)

Uses:
  - DasEtwas/enginesound v1.5.0 physical digital-waveguide combustion simulator
  - OpenGameArt CC0 "domasx2" racing car engine loops (for V6 A/B comparison)
  - ffmpeg for resampling/filtering + numpy for seamless seam crossfade & RMS norm
"""
import argparse
import math
import os
import subprocess
import sys
import wave
from pathlib import Path
import numpy as np

SCRATCH = Path(r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad\scratch")
SRC_DIR = SCRATCH / "engine_src"
CLI_EXE = SRC_DIR / "enginesound-cli.exe"
FFMPEG = Path(r"C:\Users\Lenovo\AppData\Local\Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.0.2-full_build\bin\ffmpeg.exe")
REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "audio"

TARGET_RATE = 22050
TARGET_RMS_DB = -13.0
PEAK_CEIL_DB = -1.5


def make_cyl_block(crank_offset, exh_delay, int_delay, ext_delay,
                   exh_alpha=0.82, exh_beta=0.05, int_alpha=0.78, int_beta=-0.25,
                   ext_beta=0.012, int_open=0.010, int_closed=0.78,
                   exh_open=-0.010, exh_closed=0.82,
                   piston_fac=2.4, ign_fac=3.2, ign_time=0.11):
    return f"""        (
            crank_offset: {crank_offset:.6f},
            exhaust_waveguide: (
                chamber0: (
                    samples: (delay:{exh_delay:.8f},),
                ),
                chamber1: (
                    samples: (delay:{exh_delay:.8f},),
                ),
                alpha: {exh_alpha:.6f},
                beta: {exh_beta:.6f},
            ),
            intake_waveguide: (
                chamber0: (
                    samples: (delay:{int_delay:.8f},),
                ),
                chamber1: (
                    samples: (delay:{int_delay:.8f},),
                ),
                alpha: {int_alpha:.6f},
                beta: {int_beta:.6f},
            ),
            extractor_waveguide: (
                chamber0: (
                    samples: (delay:{ext_delay:.8f},),
                ),
                chamber1: (
                    samples: (delay:{ext_delay:.8f},),
                ),
                alpha: 0,
                beta: {ext_beta:.6f},
            ),
            intake_open_refl: {int_open:.6f},
            intake_closed_refl: {int_closed:.6f},
            exhaust_open_refl: {exh_open:.6f},
            exhaust_closed_refl: {exh_closed:.6f},
            piston_motion_factor: {piston_fac:.6f},
            ignition_factor: {ign_fac:.6f},
            ignition_time: {ign_time:.6f},
        ),"""


def make_esc(rpm, intake_vol, exhaust_vol, vib_vol, cylinders,
             intake_noise_fac, intake_noise_lp, vib_lp,
             pipe_delay, pipe_alpha, pipe_beta,
             muffler_delays, muffler_beta,
             int_shift, exh_shift, crank_fluct, crank_lp):
    cyl_txt = "\n".join(cylinders)
    muf_txt = "\n".join(
        f"""            (
                chamber0: (
                    samples: (delay:{d:.8f},),
                ),
                chamber1: (
                    samples: (delay:{d:.8f},),
                ),
                alpha: 0,
                beta: {muffler_beta:.6f},
            ),"""
        for d in muffler_delays
    )
    return f"""(
    rpm: {rpm:.2f},
    intake_volume: {intake_vol:.6f},
    exhaust_volume: {exhaust_vol:.6f},
    engine_vibrations_volume: {vib_vol:.6f},
    cylinders: [
{cyl_txt}
    ],
    intake_noise_factor: {intake_noise_fac:.6f},
    intake_noise_lp: (
        delay: {intake_noise_lp:.8f},
    ),
    engine_vibration_filter: (
        delay: {vib_lp:.8f},
    ),
    muffler: (
        straight_pipe: (
            chamber0: (
                samples: (
                    delay: {pipe_delay:.8f},
                ),
            ),
            chamber1: (
                samples: (
                    delay: {pipe_delay:.8f},
                ),
            ),
            alpha: {pipe_alpha:.6f},
            beta: {pipe_beta:.6f},
        ),
        muffler_elements: [
{muf_txt}
        ],
    ),
    intake_valve_shift: {int_shift:.6f},
    exhaust_valve_shift: {exh_shift:.6f},
    crankshaft_fluctuation: {crank_fluct:.6f},
    crankshaft_fluctuation_lp: (
        delay: {crank_lp:.8f},
    ),
)
"""


def write_esc_configs():
    # k1: Raw 90-deg Ferrari Tipo 051/053 F1 V10 (ferocious twin-bank rasp + airbox roar!)
    v10_offs = [0.000, 0.088, 0.200, 0.288, 0.400, 0.488, 0.600, 0.688, 0.800, 0.888]
    v10_exh = [0.00016, 0.00024, 0.00018, 0.00027, 0.00017, 0.00022, 0.00025, 0.00019, 0.00026, 0.00021]
    v10_int = [0.00026, 0.00033, 0.00024, 0.00036, 0.00028, 0.00031, 0.00035, 0.00025, 0.00034, 0.00029]
    v10_ext = [0.00042, 0.00078, 0.00048, 0.00084, 0.00045, 0.00072, 0.00086, 0.00050, 0.00079, 0.00055]
    v10_cyls = [
        make_cyl_block(
            v10_offs[i], v10_exh[i], v10_int[i], v10_ext[i],
            exh_alpha=0.86, exh_beta=0.056,
            int_alpha=0.80, int_beta=-0.26,
            ext_beta=0.018, int_open=0.012, int_closed=0.78,
            exh_open=-0.012, exh_closed=0.86,
            piston_fac=3.5, ign_fac=4.2, ign_time=0.082
        )
        for i in range(10)
    ]
    v10_cfg = make_esc(
        rpm=4200, intake_vol=0.34, exhaust_vol=0.66, vib_vol=0.03,
        cylinders=v10_cyls,
        intake_noise_fac=0.25, intake_noise_lp=0.000090, vib_lp=0.0095,
        pipe_delay=0.0018, pipe_alpha=0.05, pipe_beta=-0.014,
        muffler_delays=[0.00012, 0.00017, 0.00024, 0.00031], muffler_beta=-0.035,
        int_shift=-0.012, exh_shift=0.024, crank_fluct=0.14, crank_lp=0.013
    )
    (SRC_DIR / "v10_k1.esc").write_text(v10_cfg, encoding="utf-8")

    # k2: V6 Twin-Turbo Sport (60-deg bank offsets, punchy bark & open high-end muffler up to 8600 RPM)
    v6_offs = [0.000, 0.163, 0.338, 0.497, 0.672, 0.831]
    v6_exh = [0.00034, 0.00042, 0.00031, 0.00040, 0.00036, 0.00044]
    v6_int = [0.00046, 0.00040, 0.00054, 0.00043, 0.00050, 0.00038]
    v6_ext = [0.0012, 0.0018, 0.0014, 0.0020, 0.0013, 0.0019]
    v6_cyls = [
        make_cyl_block(
            v6_offs[i], v6_exh[i], v6_int[i], v6_ext[i],
            exh_alpha=0.84, exh_beta=0.058,
            int_alpha=0.76, int_beta=-0.24,
            ext_beta=0.016, int_open=0.012, int_closed=0.78,
            exh_open=-0.012, exh_closed=0.84,
            piston_fac=2.9, ign_fac=3.1, ign_time=0.108
        )
        for i in range(6)
    ]
    v6_cfg = make_esc(
        rpm=2200, intake_vol=0.35, exhaust_vol=0.60, vib_vol=0.06,
        cylinders=v6_cyls,
        intake_noise_fac=0.17, intake_noise_lp=0.000095, vib_lp=0.010,
        pipe_delay=0.0032, pipe_alpha=0.08, pipe_beta=-0.016,
        muffler_delays=[0.00025, 0.00035, 0.00046, 0.00058], muffler_beta=-0.055,
        int_shift=-0.014, exh_shift=0.032, crank_fluct=0.14, crank_lp=0.015
    )
    (SRC_DIR / "v6_k2.esc").write_text(v6_cfg, encoding="utf-8")

    # k3: 2-Stroke single-cyl kart (modeled as 2 cyls at 0.0 / 0.502 = 1 firing/rev)
    # Short resonant expansion chamber & crisp punchy ignition!
    t2_cyls = [
        make_cyl_block(
            0.000, 0.00034, 0.00019, 0.00145,
            exh_alpha=0.68, exh_beta=0.068,
            int_alpha=0.88, int_beta=-0.34,
            ext_beta=-0.024, int_open=0.008, int_closed=0.90,
            exh_open=0.018, exh_closed=0.68,
            piston_fac=2.8, ign_fac=5.0, ign_time=0.145
        ),
        make_cyl_block(
            0.502, 0.00038, 0.00022, 0.00158,
            exh_alpha=0.68, exh_beta=0.068,
            int_alpha=0.88, int_beta=-0.34,
            ext_beta=-0.024, int_open=0.008, int_closed=0.90,
            exh_open=0.018, exh_closed=0.68,
            piston_fac=2.8, ign_fac=5.0, ign_time=0.145
        ),
    ]
    t2_cfg = make_esc(
        rpm=2200, intake_vol=0.40, exhaust_vol=0.48, vib_vol=0.12,
        cylinders=t2_cyls,
        intake_noise_fac=0.22, intake_noise_lp=0.000095, vib_lp=0.0095,
        pipe_delay=0.0046, pipe_alpha=0.04, pipe_beta=0.032,
        muffler_delays=[0.00012, 0.00018, 0.00026, 0.00034], muffler_beta=-0.105,
        int_shift=-0.010, exh_shift=0.005, crank_fluct=0.24, crank_lp=0.014
    )
    (SRC_DIR / "2t_k3.esc").write_text(t2_cfg, encoding="utf-8")

    # k4: Cross-Plane V8 (classic asymmetric bank firing/exhaust delays -> throaty V8 lope)
    v8_offs = [0.000, 0.118, 0.258, 0.369, 0.500, 0.631, 0.741, 0.884]
    v8_exh = [0.00062, 0.00098, 0.00068, 0.00105, 0.00059, 0.00092, 0.00072, 0.00108]
    v8_int = [0.00072, 0.00058, 0.00080, 0.00064, 0.00075, 0.00061, 0.00082, 0.00068]
    v8_ext = [0.0019, 0.0036, 0.0021, 0.0039, 0.0018, 0.0034, 0.0023, 0.0041]
    v8_cyls = [
        make_cyl_block(
            v8_offs[i], v8_exh[i], v8_int[i], v8_ext[i],
            exh_alpha=0.88, exh_beta=0.048,
            int_alpha=0.76, int_beta=-0.20,
            ext_beta=0.018, int_open=0.014, int_closed=0.78,
            exh_open=-0.014, exh_closed=0.86,
            piston_fac=3.1, ign_fac=3.8, ign_time=0.125
        )
        for i in range(8)
    ]
    v8_cfg = make_esc(
        rpm=1400, intake_vol=0.30, exhaust_vol=0.60, vib_vol=0.10,
        cylinders=v8_cyls,
        intake_noise_fac=0.16, intake_noise_lp=0.00014, vib_lp=0.014,
        pipe_delay=0.0068, pipe_alpha=0.10, pipe_beta=-0.030,
        muffler_delays=[0.00055, 0.00072, 0.00090, 0.00110], muffler_beta=-0.068,
        int_shift=-0.018, exh_shift=0.042, crank_fluct=0.28, crank_lp=0.022
    )
    (SRC_DIR / "v8_k4.esc").write_text(v8_cfg, encoding="utf-8")


def render_waveguide(cfg_path, rpm, out_raw, target_len=1.25, warmup=1.4, vol=0.12, sample_rate=48000):
    # Follow enginesound-cli's exact seamless-loop formula
    wavelength = 120.0 / rpm
    crossfade = max(wavelength * 3.0, 0.08)
    # Round target_len up to an integer multiple of wavelength for phase-matched seam
    cycles = max(8, round(target_len / wavelength))
    loop_len = cycles * wavelength
    reclen = loop_len + crossfade * 0.5
    cmd = [
        str(CLI_EXE), "-h",
        "-c", str(cfg_path),
        "-r", f"{rpm:.1f}",
        "-q", str(sample_rate),
        "-w", f"{warmup:.2f}",
        "-l", f"{reclen:.4f}",
        "-f", f"{crossfade:.4f}",
        "-v", f"{vol:.3f}",
        "-o", str(out_raw),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not out_raw.exists() or out_raw.stat().st_size < 1000:
        raise RuntimeError(f"enginesound-cli failed for {cfg_path}@{rpm}: {res.stderr}\n{res.stdout}")


def read_wav_f32(path):
    with wave.open(str(path), "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        raw = w.readframes(w.getnframes())
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return x, sr


def write_wav_s16(path, x, sr=TARGET_RATE):
    x = np.clip(x, -0.99, 0.99)
    pcm = (x * 32767.0).round().astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def postprocess_loop(in_wav, out_wav, highpass_hz=35.0, lowpass_hz=6800.0, seam_ms=28.0, rms_db=TARGET_RMS_DB, extra_af=""):
    tmp = SCRATCH / "_tmp_pp.wav"
    af = f"highpass=f={highpass_hz:.0f},lowpass=f={lowpass_hz:.0f}"
    if extra_af:
        af = af + "," + extra_af
    cmd = [
        str(FFMPEG), "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(in_wav),
        "-ac", "1", "-ar", str(TARGET_RATE),
        "-af", af,
        "-c:a", "pcm_s16le",
        str(tmp),
    ]
    subprocess.run(cmd, check=True)
    x, sr = read_wav_f32(tmp)
    # Remove any DC bias
    x = x - np.mean(x)

    # Smooth equal-power seam crossfade (overlap tail into head) so zero click on loop wrap
    fade = int(sr * seam_ms / 1000.0)
    if len(x) > fade * 4:
        t = np.linspace(0.0, math.pi * 0.5, fade, dtype=np.float32)
        a = np.cos(t)
        b = np.sin(t)
        head = x[:fade].copy()
        tail = x[-fade:].copy()
        x = x[:-fade].copy()
        # Crossfade: end of loop blends smoothly into start
        x[:fade] = head * b + tail * a

    # Consistent RMS normalization with soft peak ceiling
    rms = float(np.sqrt(np.mean(x * x) + 1e-12))
    target_rms = 10.0 ** (rms_db / 20.0)
    x = x * (target_rms / rms)
    peak_ceil = 10.0 ** (PEAK_CEIL_DB / 20.0)
    # Soft tanh ceiling only if needed
    peak = float(np.max(np.abs(x)))
    if peak > peak_ceil:
        x = np.tanh(x * (1.25 / peak)) * peak_ceil
        rms2 = float(np.sqrt(np.mean(x * x) + 1e-12))
        if rms2 > target_rms * 1.15:
            x = x * (target_rms / rms2)
    write_wav_s16(out_wav, x, sr)
    dur = len(x) / sr
    pk_db = 20.0 * math.log10(max(1e-6, float(np.max(np.abs(x)))))
    rm_db = 20.0 * math.log10(max(1e-6, float(np.sqrt(np.mean(x * x)))))
    print(f"  -> {out_wav.name:20s} {dur:.2f}s  {out_wav.stat().st_size//1024:3d} KB  rms={rm_db:+.1f}dB  peak={pk_db:+.1f}dB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--v6-source", choices=["waveguide", "oga", "both"], default="both")
    ap.add_argument("--only-k1", action="store_true")
    args = ap.parse_args()

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    raw_dir = SRC_DIR / "rendered_raw"
    raw_dir.mkdir(parents=True, exist_ok=True)

    write_esc_configs()

    f1_eq = "highshelf=f=6800:g=-2.5"
    k1_jobs = [
        # Klassik-Flitzer: Raw 90-deg Ferrari F1 V10 (exact proportional anchors for RPM_max=16200)
        ("v10_k1.esc", "eng_k1_low.wav",   4200, 55,  9600, f1_eq),
        ("v10_k1.esc", "eng_k1_mid.wav",   6800, 68, 10000, f1_eq),
        ("v10_k1.esc", "eng_k1_high.wav", 10600, 82, 10200, f1_eq),
        ("v10_k1.esc", "eng_k1_red.wav",  15800, 95, 10400, f1_eq),
    ]

    if args.only_k1:
        jobs = k1_jobs
    else:
        jobs = k1_jobs + [
            # Karton-Racer 2-Takter 125cc Shifter (up to 10600 RPM powerband!)
            ("2t_k3.esc",  "eng_k3_low.wav",  1700, 45, 6800, ""),
            ("2t_k3.esc",  "eng_k3_mid.wav",  4300, 50, 7400, ""),
            ("2t_k3.esc",  "eng_k3_high.wav", 7400, 55, 8200, ""),
            ("2t_k3.esc",  "eng_k3_red.wav", 10600, 60, 8200, ""),

            # Kratzbaum-Buggy Cross-Plane V8 (deep burble + 6600 RPM roar!)
            ("v8_k4.esc",  "eng_k4_low.wav",  1050, 32, 5800, ""),
            ("v8_k4.esc",  "eng_k4_mid.wav",  2500, 35, 6500, ""),
            ("v8_k4.esc",  "eng_k4_high.wav", 4400, 38, 7000, ""),
            ("v8_k4.esc",  "eng_k4_red.wav",  6600, 42, 7200, ""),
        ]
        if args.v6_source in ("waveguide", "both"):
            jobs += [
                # Zoomie-GT V6 Sport (up to 8600 RPM!)
                ("v6_k2.esc", "eng_k2_low.wav",  1500, 38, 6600, ""),
                ("v6_k2.esc", "eng_k2_mid.wav",  3800, 42, 7400, ""),
                ("v6_k2.esc", "eng_k2_high.wav", 6200, 48, 8200, ""),
                ("v6_k2.esc", "eng_k2_red.wav",  8600, 52, 8200, ""),
            ]

    print("=== Rendering physical waveguide engine loops ===")
    for cfg_name, out_name, rpm, hp, lp, extra_af in jobs:
        cfg_path = SRC_DIR / cfg_name
        raw_out = raw_dir / f"raw_{out_name}"
        print(f"Rendering {out_name} ({cfg_name} @ {rpm} RPM)...")
        render_waveguide(cfg_path, rpm, raw_out, target_len=1.20, warmup=1.4, vol=0.14, sample_rate=48000)
        postprocess_loop(raw_out, OUT_DIR / out_name, highpass_hz=hp, lowpass_hz=lp, extra_af=extra_af)

    if (not args.only_k1) and args.v6_source in ("oga", "both"):
        print("=== Processing OpenGameArt CC0 domasx2 loops (for V6 GT) ===")
        oga_map = [
            ("oga_loop_0.wav",   "eng_k2_oga_low.wav",  38, 5800),
            ("oga_loop_2_0.wav", "eng_k2_oga_mid.wav",  40, 6400),
            ("oga_loop_5_0.wav", "eng_k2_oga_high.wav", 42, 6800),
        ]
        for src_name, dst_name, hp, lp in oga_map:
            dst = (OUT_DIR / "eng_k2_" + dst_name.split("_")[-1]) if args.v6_source == "oga" else (SCRATCH / dst_name)
            postprocess_loop(SRC_DIR / src_name, dst, highpass_hz=hp, lowpass_hz=lp, seam_ms=24.0)

    total_kb = sum(p.stat().st_size for p in OUT_DIR.glob("eng_k*.wav")) // 1024
    print(f"=== Total in {OUT_DIR}: {total_kb} KB ===")


if __name__ == "__main__":
    main()
