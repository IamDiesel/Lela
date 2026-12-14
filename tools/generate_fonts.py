#!/usr/bin/env python3
"""
Erzeugt reproduzierbare LVGL-8-Schriftarten (Montserrat-Medium, Latin-1 +
ASCII + Grad/Punkt/Euro + eingebaute LVGL-FontAwesome-Symbole) in den
verwendeten Groessen nach src/gui/fonts/lv_font_montserrat_<size>.c.

Verwendung:
    python tools/generate_fonts.py
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LVGL_FONTS_DIR = os.path.join(
    ROOT, ".pio", "libdeps", "esp32p4_m5stack", "lvgl", "scripts", "built_in_font"
)
MONTSERRAT_TTF = os.path.join(LVGL_FONTS_DIR, "Montserrat-Medium.ttf")
FA_WOFF = os.path.join(LVGL_FONTS_DIR, "FontAwesome5-Solid+Brands+Regular.woff")
OUT_DIR = os.path.join(ROOT, "src", "gui", "fonts")

SIZES = [12, 14, 16, 20, 24, 28, 36, 48]

# ASCII + NBSP..Latin-1 Supplement (inkl. ae/oe/ue/ss/Akzente/Grad) + Bullet + Euro
LATIN_RANGE = "0x20-0x7F,0xA0-0xFF,0x2022,0x20AC"

# Identische Symbol-IDs wie LVGL scripts/built_in_font/built_in_font_gen.py
FA_SYMBOLS = (
    "61441,61448,61451,61452,61453,61457,61459,61461,61465,61468,61473,"
    "61478,61479,61480,61502,61507,61512,61515,61516,61517,61521,61522,"
    "61523,61524,61543,61544,61550,61552,61553,61556,61559,61560,61561,"
    "61563,61587,61589,61636,61637,61639,61641,61664,61671,61674,61683,"
    "61724,61732,61787,61931,62016,62017,62018,62019,62020,62087,62099,"
    "62189,62212,62810,63426,63650"
)


def patch_guard(c_path: str, size: int) -> None:
    """Ersetzt #ifndef/#define LV_FONT_MONTSERRAT_<S> durch #if !LV_FONT_MONTSERRAT_<S>."""
    with open(c_path, "r", encoding="utf-8") as f:
        text = f.read()

    macro = f"LV_FONT_MONTSERRAT_{size}"
    old_block = (
        f"#ifndef {macro}\n"
        f"#define {macro} 1\n"
        f"#endif\n\n"
        f"#if {macro}"
    )
    new_block = f"#if !{macro}"
    if old_block in text:
        text = text.replace(old_block, new_block, 1)
    else:
        text = re.sub(
            rf"#ifndef\s+{macro}\s+#define\s+{macro}\s+1\s+#endif\s+#if\s+{macro}",
            new_block,
            text,
            count=1,
        )

    # Sicherstellen, dass lvgl.h ueber LV_CONF_INCLUDE_SIMPLE sauber gefunden wird
    text = text.replace('#include "lvgl/lvgl.h"', '#include "lvgl.h"')

    with open(c_path, "w", encoding="utf-8") as f:
        f.write(text)


def main() -> int:
    for p in (MONTSERRAT_TTF, FA_WOFF):
        if not os.path.isfile(p):
            print(f"FEHLER: Quelldatei fehlt: {p}", file=sys.stderr)
            return 1

    os.makedirs(OUT_DIR, exist_ok=True)
    npx = "npx.cmd" if os.name == "nt" else "npx"

    for size in SIZES:
        out_file = os.path.join(OUT_DIR, f"lv_font_montserrat_{size}.c")
        print(f"Erzeuge {out_file} ...", flush=True)
        cmd = [
            npx, "--yes", "lv_font_conv",
            "--no-compress", "--no-prefilter",
            "--bpp", "4",
            "--size", str(size),
            "--font", MONTSERRAT_TTF, "-r", LATIN_RANGE,
            "--font", FA_WOFF, "-r", FA_SYMBOLS,
            "--format", "lvgl",
            "--lv-include", "lvgl.h",
            "--force-fast-kern-format",
            "-o", out_file,
        ]
        res = subprocess.run(cmd, cwd=ROOT)
        if res.returncode != 0:
            print(f"FEHLER bei Groesse {size}: Exit-Code {res.returncode}", file=sys.stderr)
            return res.returncode
        patch_guard(out_file, size)

    print("Alle 8 Latin-1 Schriftarten erzeugt.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
