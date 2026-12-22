"""Generiert 6 nahtlos loopbare, rein instrumentale Strecken-/Menue-Soundtracks
fuer Lola-Kart 3D mit Google Lyria (Gemini API, v1beta).

Verwendung:
    set GEMINI_API_KEY=...
    python tools/build_lyria_bgm.py                       # 6x 30s Clips (lyria-3-clip-preview)
    python tools/build_lyria_bgm.py --model lyria-4       # 6x ~45s Flaggschiff-WAV (lyria-4)
    python tools/build_lyria_bgm.py --tracks retro,xmas   # nur ausgewaehlte Themen

Ausgabe (22050 Hz Mono 16-bit PCM, Crossfade-Loop, normalisiert):
    sd_games_examples/lola_kart/audio/bgm_<name>.wav
"""
from __future__ import annotations

import argparse
import base64
import io
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import wave

import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "audio"
TARGET_RATE = 22050
TARGET_RMS_DBFS = -14.5
CROSSFADE_S = 1.5

PROMPTS: dict[str, str] = {
    "menu": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Warm, charming, relaxed playful game lobby theme at 108 BPM in C major. "
        "Light brushed drums, bouncy upright bass, mellow electric piano Rhodes chords, "
        "soft marimba counter-melody, subtle whistling flute lead. Cozy Nintendo kart menu vibe, "
        "seamless groove with gentle dynamics, never harsh or fatiguing."
    ),
    "podium": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Joyful, uplifting cartoon racing victory ceremony theme at 124 BPM in F major. "
        "Warm celebratory brass section, sparkling glockenspiel chimes, buoyant bassline, "
        "crisp tambourine and upbeat pop-jazz drums. Cute, funny, triumphant trophy presentation mood."
    ),
    "retro": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Upbeat, cheerful classic arcade kart racing music at 136 BPM in G major. "
        "Punchy retro-modern synth brass lead, funky slap bass, bright electric piano stabs, "
        "tight energetic drums with shaker, playful melody with varied B-section. Sunny happy vibe."
    ),
    "home": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Playful, cozy living-room funk and nu-jazz kart racing theme at 126 BPM in D major. "
        "Groovy clavinet, warm Fender Rhodes chords, bouncy fingerstyle bass, light muted guitar riffs, "
        "crisp tight acoustic drums and handclaps. Mischievous happy house-cat zoomies energy."
    ),
    "shop": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Lighthearted, bouncy bossa-nova swing kart racing music at 128 BPM in Bb major. "
        "Nylon acoustic guitar comping, cheerful vibraphone lead, walking bass, playful woodblock and "
        "brushed Latin percussion, quirky upbeat brass accents. Funny supermarket & vet clinic chase vibe."
    ),
    "xmas": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Festive, cozy alpine Christmas swing kart racing theme at 132 BPM in Eb major. "
        "Sparkling sleigh bells, pizzicato strings, jaunty accordion and glockenspiel melody, "
        "warm big-band walking bass and cheerful jazz drums. Snowy mountain cabin holiday joy."
    ),
    "gp": (
        "Purely instrumental, no vocals, no lyrics, no speech. "
        "Exciting, melodic hero kart racing championship theme at 142 BPM in A major. "
        "Driving synthwave-meets-arcade brass melody, energetic bass guitar, shimmering arpeggios, "
        "dynamic live-feeling drums with uplifting chord progression and memorable chorus hook."
    ),
}


def decode_audio_bytes_to_mono_f32(data: bytes, mime_type: str) -> tuple[np.ndarray, int]:
    """Dekodiert WAV (nativ) oder MP3 (per ffmpeg) zu Mono float32 in [-1, 1]."""
    if "wav" in mime_type.lower() or data[:4] == b"RIFF":
        with wave.open(io.BytesIO(data), "rb") as wf:
            ch = wf.getnchannels()
            sw = wf.getsampwidth()
            sr = wf.getframerate()
            raw = wf.readframes(wf.getnframes())
        if sw == 2:
            arr = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
        elif sw == 4:
            arr = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2147483648.0
        else:
            raise ValueError(f"Nicht unterstuetzte WAV-Bittiefe: {sw * 8} bit")
        if ch > 1:
            arr = arr.reshape(-1, ch).mean(axis=1)
        return arr, sr

    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError(f"MIME-Typ '{mime_type}' benoetigt ffmpeg im PATH zur WAV-Konvertierung.")
    with tempfile.TemporaryDirectory() as td:
        in_p = Path(td) / "in.mp3"
        out_p = Path(td) / "out.wav"
        in_p.write_bytes(data)
        subprocess.run(
            [ffmpeg, "-y", "-i", str(in_p), "-ac", "1", "-ar", str(TARGET_RATE), "-sample_fmt", "s16", str(out_p)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        return decode_audio_bytes_to_mono_f32(out_p.read_bytes(), "audio/wav")


def resample_linear(x: np.ndarray, src_rate: int, dst_rate: int) -> np.ndarray:
    if src_rate == dst_rate or len(x) < 2:
        return x
    dst_len = max(1, int(round(len(x) * dst_rate / src_rate)))
    pos = np.linspace(0.0, len(x) - 1, dst_len, dtype=np.float64)
    return np.interp(pos, np.arange(len(x), dtype=np.float64), x).astype(np.float32)


def trim_silence(x: np.ndarray, thr: float = 0.008) -> np.ndarray:
    idx = np.where(np.abs(x) > thr)[0]
    if len(idx) == 0:
        return x
    return x[max(0, int(idx[0])) : min(len(x), int(idx[-1]) + 1)]


def make_seamless_loop(x: np.ndarray, rate: int, max_s: float = 36.0, xfade_s: float = CROSSFADE_S) -> np.ndarray:
    x = trim_silence(x)
    x = resample_linear(x, rate, TARGET_RATE)
    max_n = int(max_s * TARGET_RATE)
    if len(x) > max_n:
        x = x[:max_n]
    xf = min(int(xfade_s * TARGET_RATE), len(x) // 6)
    if xf > 32:
        t = np.linspace(0.0, np.pi * 0.5, xf, dtype=np.float32)
        fade_in = np.sin(t)
        fade_out = np.cos(t)
        tail = x[-xf:]
        body = x[:-xf].copy()
        body[:xf] = body[:xf] * fade_in + tail * fade_out
        x = body
    # RMS-Normalisierung + weiches Peak-Limiting
    rms = float(np.sqrt(np.mean(x * x)) + 1e-9)
    tgt_rms = 10.0 ** (TARGET_RMS_DBFS / 20.0)
    x = x * (tgt_rms / rms)
    x = np.tanh(x * 1.08) * 0.89
    return x.astype(np.float32)


def write_wav_mono16(path: Path, x: np.ndarray, rate: int = TARGET_RATE) -> None:
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        wf.writeframes(pcm.tobytes())


def _extract_audio(turn) -> tuple[bytes | None, str]:
    out_audio = getattr(turn, "output_audio", None)
    if out_audio and getattr(out_audio, "data", None):
        raw = out_audio.data
        data = base64.b64decode(raw) if isinstance(raw, str) else bytes(raw)
        return data, getattr(out_audio, "mime_type", None) or "audio/mpeg"
    for attr in ("outputs", "steps"):
        items = getattr(turn, attr, None) or []
        for it in items:
            if getattr(it, "type", None) == "audio" and getattr(it, "data", None):
                raw = it.data
                data = base64.b64decode(raw) if isinstance(raw, str) else bytes(raw)
                return data, getattr(it, "mime_type", None) or "audio/mpeg"
            for c in getattr(it, "content", None) or []:
                if getattr(c, "type", None) == "audio" and getattr(c, "data", None):
                    raw = c.data
                    data = base64.b64decode(raw) if isinstance(raw, str) else bytes(raw)
                    return data, getattr(c, "mime_type", None) or "audio/mpeg"
    return None, ""


def generate_tracks(model: str, tracks: list[str], api_key: str | None, max_s: float) -> int:
    key = api_key or os.environ.get("GEMINI_API_KEY")
    if not key:
        print("FEHLER: GEMINI_API_KEY ist nicht gesetzt (oder --api-key uebergeben).", file=sys.stderr)
        return 2

    from google import genai  # noqa: PLC0415

    client = genai.Client(api_key=key, http_options={"api_version": "v1beta", "timeout": 300_000})
    for name in tracks:
        prompt = PROMPTS[name]
        print(f"[Lyria:{model}] Generiere bgm_{name}.wav ...", flush=True)
        kwargs: dict = {"model": model, "input": prompt}
        if model.startswith("lyria-4"):
            kwargs["response_format"] = {"type": "audio", "mime_type": "audio/wav"}
        turn = client.interactions.create(**kwargs)
        raw, mime = _extract_audio(turn)
        if not raw:
            print(f"  WARNUNG: Keine Audiodaten fuer '{name}' erhalten. status={getattr(turn, 'status', '?')}", file=sys.stderr)
            return 1
        print(f"  Empfangen: {len(raw) / 1024.0:.0f} KB, mime={mime}", flush=True)
        mono, sr = decode_audio_bytes_to_mono_f32(raw, mime)
        print(f"  Roh-Audio: {len(mono) / sr:.1f}s @ {sr} Hz", flush=True)
        looped = make_seamless_loop(mono, sr, max_s=max_s)
        # DC-Offset entfernen
        looped = looped - float(np.mean(looped))
        out_path = OUT_DIR / f"bgm_{name}.wav"
        write_wav_mono16(out_path, looped, TARGET_RATE)
        dur = len(looped) / TARGET_RATE
        kb = out_path.stat().st_size / 1024.0
        rms_db = 20.0 * np.log10(float(np.sqrt(np.mean(looped * looped)) + 1e-9))
        pk_db = 20.0 * np.log10(float(np.max(np.abs(looped)) + 1e-9))
        print(f"  OK -> {out_path.name} ({dur:.1f}s, {kb:.0f} KB, 22050 Hz Mono, RMS={rms_db:.1f} dBFS, Peak={pk_db:.1f} dBFS)", flush=True)
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Generiert Lola-Kart BGM-Loops mit Google Lyria")
    ap.add_argument("--model", default="lyria-3-clip-preview", choices=["lyria-3-clip-preview", "lyria-4"])
    ap.add_argument("--tracks", default="menu,retro,home,shop,xmas,gp,podium")
    ap.add_argument("--max-sec", type=float, default=32.0)
    ap.add_argument("--api-key", default=None)
    args = ap.parse_args()
    selected = [t.strip() for t in args.tracks.split(",") if t.strip()]
    unknown = [t for t in selected if t not in PROMPTS]
    if unknown:
        print(f"Unbekannte Tracks: {unknown} (erlaubt: {list(PROMPTS.keys())})", file=sys.stderr)
        return 2
    return generate_tracks(args.model, selected, args.api_key, args.max_sec)


if __name__ == "__main__":
    raise SystemExit(main())
