"""Post-processes Nano Banana 3 award ceremony sprites into transparent game PNGs."""

import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "tools"))

from process_nb3_kart_assets import chroma_key_flood  # noqa: E402
from PIL import Image  # noqa: E402

ARTIFACTS_DIR = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
)
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"

JOBS = [
    (
        ARTIFACTS_DIR / "angry_crowned_duckling_sprite_1797629717131.jpg",
        SPR_DIR / "podium_duck_angry.png",
        "green",
        96,
        96,
        75,
        True,
    ),
    (
        ARTIFACTS_DIR / "jealous_crowned_duckling_sprite_1797629719952.jpg",
        SPR_DIR / "podium_duck_envy.png",
        "green",
        96,
        96,
        75,
        True,
    ),
    (
        ARTIFACTS_DIR / "cat_grandstand_sprite_1797629722016.jpg",
        SPR_DIR / "podium_stand_cheer.png",
        "magenta",
        320,
        132,
        62,
        True,
    ),
    (
        ARTIFACTS_DIR / "cat_grandstand_boo_sprite_1797629739015.jpg",
        SPR_DIR / "podium_stand_boo.png",
        "magenta",
        320,
        132,
        62,
        True,
    ),
]


def main():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    for src, dst, mode, w, h, inner_t, despill in JOBS:
        if not src.exists():
            raise FileNotFoundError(f"Missing source image: {src}")
        im = Image.open(src).convert("RGB")
        out = chroma_key_flood(im, mode, w, h, inner_thresh=inner_t, despill_interior=despill)
        out.save(dst, "PNG")
        print(f"Wrote {dst.name} ({out.size[0]}x{out.size[1]}, {dst.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
