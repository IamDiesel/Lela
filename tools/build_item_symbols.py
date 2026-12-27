#!/usr/bin/env python3
"""Zeichnet die Symbole aller Lola-Kart-Items (64 x 64, klare Silhouette, dicke dunkle Kontur).

Aufruf:  python tools/build_item_symbols.py [zielordner]
Braucht: Pillow und ein installiertes Chrome oder Edge (rechnet die SVG-Vorlagen in Bilder um)
Ziel:    sd_games_examples/lola_kart/sprites/item_<name>.png

Die Symbole muessen auch im Vierer-Splitscreen auf einen Blick zu erkennen sein:
je Item eine eigene Form UND eine eigene Hauptfarbe, keine feinen Details.
"""
import math
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "sd_games_examples" / "lola_kart" / "sprites"
SIZE, SCALE = 64, 4
INK = "#1b1f44"


def star(cx, cy, r1, r2, n=5, rot=-90):
    pts = []
    for i in range(n * 2):
        a = math.radians(rot + i * 180 / n)
        r = r1 if i % 2 == 0 else r2
        pts.append(f"{cx + r * math.cos(a):.1f},{cy + r * math.sin(a):.1f}")
    return " ".join(pts)


def paw(cx, cy, k, col):
    toes = "".join(f'<ellipse cx="{cx + dx * k}" cy="{cy + dy * k}" rx="{2.6 * k}" ry="{3.3 * k}"/>'
                   for dx, dy in ((-7.5, -2), (-2.8, -6.5), (2.8, -6.5), (7.5, -2)))
    return f'<g fill="{col}" stroke="none"><ellipse cx="{cx}" cy="{cy + 4 * k}" rx="{6 * k}" ry="{4.8 * k}"/>{toes}</g>'


FLAKE = "".join(f'<g transform="rotate({a} 32 32)"><path d="M32 32V8M32 16l-6-5M32 16l6-5"/></g>' for a in range(0, 360, 60))

SYMBOLS = {
    # Rakete mit Feuerstrahl
    "boost": '''<g transform="translate(-3 3) rotate(45 32 32) translate(32 30) scale(1.14) translate(-32 -30)"><path d="M25 47q7 20 14 0z" fill="#ff9d1e"/><path d="M29 47q3 10 6 0z" fill="#ffe45c" stroke="none"/>
        <path d="M21 32l-9 14 10-1zM43 32l9 14-10-1z" fill="#ff4f5e"/><path d="M32 2q14 14 11 45H21Q18 16 32 2z" fill="#4aa8ff"/>
        <path d="M32 5q8 8 9.500 17h-19Q24 13 32 5z" fill="#fff" stroke="none"/><path d="M22 21h20"/><circle cx="32" cy="31" r="5" fill="#ffe45c"/></g>''',
    "star": f'''<polygon points="{star(32, 34, 30, 14.5)}" fill="#ffd21f"/><path d="M32 9l5 12" stroke="#fff6b8" stroke-width="4"/>
        <g fill="{INK}" stroke="none"><ellipse cx="26" cy="32" rx="2.700" ry="4.500"/><ellipse cx="38" cy="32" rx="2.700" ry="4.500"/></g><path d="M27 41q5 5 10 0" stroke-width="3"/>''',
    # Wollknaeuel mit losem Faden
    "yarn": '''<path d="M40 52q10 9 20 2" stroke-width="9"/><path d="M40 52q10 9 20 2" stroke="#ff6fb5" stroke-width="4"/><circle cx="29" cy="31" r="25" fill="#ff6fb5"/>
        <g stroke="#a81f66" stroke-width="3.200"><path d="M8 22q20-9 42 6M6 33q22-9 45 8M11 45q14-8 32 6M20 9q18 8 20 44M34 8q14 14 13 36"/></g><path d="M14 18q5-7 12-8" stroke="#ffd0e8" stroke-width="4"/>''',
    # Voller Futternapf
    "napf": '''<g fill="#a8622a"><circle cx="20" cy="24" r="7"/><circle cx="44" cy="24" r="7"/><circle cx="32" cy="18" r="8"/><circle cx="32" cy="27" r="7"/></g>
        <path d="M8 29h48l7 25q-31 8-62 0z" fill="#ff8a2b"/><path d="M8 29h48" stroke-width="5"/>''' + paw(32, 43, 1.0, "#fff3da"),
    "horn": '''<path d="M22 36L54 12v40L26 46z" fill="#ffc928"/><ellipse cx="54" cy="32" rx="6" ry="20" fill="#ffe886"/><circle cx="15" cy="42" r="13" fill="#f0364a"/>
        <path d="M8 38q3-5 8-5" stroke="#ffb3ba" stroke-width="4"/><path d="M34 6l-3-5M24 12l-5-3M42 3l0-3" stroke-width="3.500"/>''',
    "shield": '''<path d="M32 3q12 8 25 8 3 36-25 50Q4 47 7 11q13 0 25-8z" fill="#ffb01f"/><path d="M32 10q9 5 18 6 1 26-18 37z" fill="#ffd468" stroke="none"/>''' + paw(32, 31, 1.35, "#7a3c00"),
    # Goldene Druckwelle
    "chi_wave": '''<g fill="none"><circle cx="32" cy="32" r="27" stroke-width="9"/><circle cx="32" cy="32" r="27" stroke="#ffb01f" stroke-width="4"/>
        <circle cx="32" cy="32" r="17" stroke-width="9"/><circle cx="32" cy="32" r="17" stroke="#ffe45c" stroke-width="4"/></g><circle cx="32" cy="32" r="8" fill="#fff" />''',
    # Aufgeschlagenes Zauberbuch
    "book_turbo": f'''<path d="M32 28Q18 18 3 23v34q15-5 29 5 14-10 29-5V23q-15-5-29 5z" fill="#7a48e0"/><path d="M32 27Q20 18 8 21v30q13-3 24 6 11-9 24-6V21q-12-3-24 6z" fill="#fff8e4"/>
        <path d="M32 27v30"/><path d="M14 31q7-1 12 3M14 40q7-1 12 3M50 31q-7-1-12 3M50 40q-7-1-12 3" stroke="#a9a0d0" stroke-width="3"/><polygon points="{star(32, 13, 12, 5.5)}" fill="#35d6ff"/>''',
    # Baustein mit Noppen
    "brick_trap": '''<path d="M4 27l28-11 28 11v22L32 62 4 49z" fill="#e8323f"/><path d="M4 27l28 12 28-12-28-11z" fill="#ff6b6f"/><path d="M32 39v23"/>
        <g fill="#ff8f92"><path d="M11 19v7q7 5 14 0v-7z"/><ellipse cx="18" cy="19" rx="7" ry="4"/><path d="M39 19v7q7 5 14 0v-7z"/><ellipse cx="46" cy="19" rx="7" ry="4"/>
        <path d="M25 9v7q7 5 14 0V9z"/><ellipse cx="32" cy="9" rx="7" ry="4"/><path d="M25 25v7q7 5 14 0v-7z"/><ellipse cx="32" cy="25" rx="7" ry="4"/></g>''',
    "soccer_shot": f'''<circle cx="32" cy="32" r="28" fill="#fff"/><path d="M12 47q18 14 38 4 10-9 9-24-6 16-22 20-14 3-25 0z" fill="#cfd8ec" stroke="none"/>
        <path d="M32 24V11M39.500 29.500L52 26M36.700 38.500L44 49M27.300 38.500L20 49M24.500 29.500L12 26" stroke-width="3"/>
        <g fill="{INK}" stroke-width="2"><polygon points="{star(32, 32, 8.5, 6.9)}"/><path d="M25 5l7 6 7-6q-7-2-14 0zM59 24l-7 2 1 8 7 1q1-6-1-11zM5 24l7 2-1 8-7 1q-1-6 1-11zM14 53l6-4 6 5-1 5q-7-2-11-6zM50 53l-6-4-6 5 1 5q7-2 11-6z"/></g>
        <circle cx="32" cy="32" r="28"/>''',
    # Schnuller
    "paci_wave": '''<circle cx="32" cy="46" r="12" fill="none" stroke-width="10"/><circle cx="32" cy="46" r="12" fill="none" stroke="#ffd21f" stroke-width="4.500"/>
        <path d="M24 24q-3-22 8-22t8 22z" fill="#ffd9b0"/><path d="M4 30q0-10 12-9 16 4 32 0 12-1 12 9t-12 9q-16-4-32 0Q4 40 4 30z" fill="#a45cf0"/><circle cx="32" cy="30" r="6" fill="#dcbcff"/>''',
    # Nuckelflasche
    "bottle_boost": '''<g transform="rotate(20 32 32)"><path d="M27 11q-1-10 5-10t5 10z" fill="#ffcf9b"/><rect x="20" y="10" width="24" height="9" rx="3" fill="#ff6fb5"/>
        <path d="M21 19h22q5 5 5 12v24q0 7-7 7H23q-7 0-7-7V31q0-7 5-12z" fill="#e6f6ff"/><path d="M18 36h28v18q0 6-6 6H24q-6 0-6-6z" fill="#ffc37a" stroke="none"/>
        <path d="M16 36h32" stroke-width="3"/><path d="M38 28h9M38 44h9M38 52h9" stroke-width="3"/><path d="M23 27v24" stroke="#fff" stroke-width="4"/></g>''',
    # Katzenminze
    "catnip_rush": '''<path d="M32 62V26" stroke-width="8"/><path d="M32 62V26" stroke="#1d8a3c" stroke-width="3"/><path d="M31 50Q8 52 3 30q24-3 28 20z" fill="#3ecf5f"/><path d="M33 50q23 2 28-20-24-3-28 20z" fill="#3ecf5f"/>
        <path d="M32 34Q15 20 32 2q17 18 0 32z" fill="#7bee7f"/><path d="M12 36l13 9M52 36l-13 9M32 10v16" stroke="#14692f" stroke-width="3"/>''',
    # Flauschkugel mit Herz
    "fluff_shield": '''<path d="M32 3q7 0 9 6 8-2 11 4 4 5 1 10 8 3 8 10t-8 9q2 7-4 11-5 4-10 1-2 7-8 7t-8-7q-6 3-11-1-5-5-3-11-7-2-7-9t8-10q-3-6 1-10 4-5 11-4 3-6 10-6z" fill="#d6f8ff"/>
        <path d="M17 19q3-5 8-5" stroke="#fff" stroke-width="5"/><path d="M32 48Q14 36 18 27q6-9 14 0 8-9 14 0 4 9-14 21z" fill="#ff6fb5"/>''',
    # Gemeine Koederbox: sieht aus wie eine Item-Box, guckt aber fies
    "fake_box": f'''<rect x="5" y="8" width="54" height="50" rx="9" fill="#ff7a1f"/><rect x="11" y="14" width="42" height="38" rx="5" fill="#ffb347" stroke="none"/>
        <path d="M15 21l13 7M49 21l-13 7" stroke-width="5"/><g fill="#fff" stroke-width="3"><path d="M16 29l12 4q-2 6-7 6t-5-10zM48 29l-12 4q2 6 7 6t5-10z"/></g>
        <path d="M17 45l6-3 5 4 4-4 4 4 5-4 6 3" stroke-width="4"/>''',
    "storm_cloud": '''<path d="M15 40Q2 39 3 28t13-11Q19 3 34 4t18 14q10 1 9 12T49 40z" fill="#66709c"/><path d="M16 23q4-12 15-12" stroke="#a9b3da" stroke-width="4"/>
        <path d="M34 30L20 47h9l-5 16 20-22H34l8-11z" fill="#ffe02e"/>''',
    # Lasagne-Stueck
    "lasagna_turbo": '''<path d="M4 26h56v29q-28 8-56 0z" fill="#f5b94a"/><path d="M5 34q14 6 27 0t27 0v5q-13 6-27 0T5 39zM5 46q14 6 27 0t27 0v5q-13 6-27 0T5 51z" fill="#d8322c" stroke="none"/>
        <path d="M4 27Q8 12 32 11t28 16v6q-4 8-8 0-5-3-8 3-4 9-9 0-4-7-9-1-4 8-9 0-4-5-8 0-4 4-5-3z" fill="#ffe06a"/><path d="M4 26v29q28 8 56 0V26" fill="none"/>
        <g fill="#2fae4d" stroke-width="2.500"><ellipse cx="25" cy="20" rx="6" ry="3.500" transform="rotate(-20 25 20)"/><ellipse cx="38" cy="19" rx="6" ry="3.500" transform="rotate(25 38 19)"/></g>''',
    # Saugwirbel
    "suck_vortex": '''<path d="M4 9q28-12 56 0 2 6-5 9 1 6-6 9 1 6-6 9 0 6-5 8 0 8-10 18-1-8-4-13-6-3-5-10-7-3-6-9-9-4-9-21z" fill="#25c3ea"/>
        <g stroke="#e4fbff" stroke-width="4"><path d="M12 13q20 6 40-1M17 25q14 5 29-1M24 36q8 3 16-1M29 46q3 1 6 0"/></g>''',
    # Eisspur: Schneeflocke
    "ice_trail": f'<g stroke-width="11">{FLAKE}</g><g stroke="#7fe3ff" stroke-width="5">{FLAKE}</g><circle cx="32" cy="32" r="5" fill="#fff" stroke="none"/>',
    # Schneeball im Flug
    "snow_burst": '''<path d="M4 58l14-12M3 42l10-7M22 61l7-9" stroke-width="9"/><path d="M4 58l14-12M3 42l10-7M22 61l7-9" stroke="#9fdcff" stroke-width="4"/>
        <circle cx="38" cy="26" r="23" fill="#fff"/><path d="M58 20q4 20-14 27-9 2-16-2 24-2 30-25z" fill="#b9d8f5" stroke="none"/><circle cx="30" cy="18" r="3" fill="#cfe6fa" stroke="none"/><circle cx="38" cy="27" r="2.500" fill="#cfe6fa" stroke="none"/><circle cx="38" cy="26" r="23"/>''',
    # Strand-Items: Kneif-Krabbe
    "crab_trap": f'''<path d="M14 42l-9 8M18 48l-6 9M50 42l9 8M46 48l6 9M16 34L9 24M48 34l7-10" stroke-width="5"/>
        <path d="M3 8q-4 14 7 17 10-1 8-13l-6 5zM61 8q4 14-7 17-10-1-8-13l6 5z" fill="#ff5a4a"/><ellipse cx="32" cy="42" rx="20" ry="14" fill="#ff4438"/>
        <path d="M25 30v-7M39 30v-7"/><circle cx="25" cy="21" r="6" fill="#fff"/><circle cx="39" cy="21" r="6" fill="#fff"/><g fill="{INK}" stroke="none"><circle cx="26" cy="22" r="2.500"/><circle cx="38" cy="22" r="2.500"/></g>
        <path d="M24 44q8 7 16 0" stroke-width="3"/>''',
    "beach_ball": '''<circle cx="32" cy="32" r="29" fill="#fff"/><path d="M32 12Q18 12 8 17 16 4 32 3zM32 12q20 4 27 20 1-18-13-26-6-3-14-3zM32 12q6 22-4 48 20 2 29-15Q50 22 32 12zM32 12Q12 26 14 54 2 44 3 28q14-14 29-16z" stroke-width="3"/>
        <path d="M32 12q20 4 27 20 1-18-13-26-6-3-14-3z" fill="#ff4f5e" stroke-width="3"/><path d="M32 12q6 22-4 48 20 2 29-15Q50 22 32 12z" fill="#2fb4ff" stroke-width="3"/><path d="M32 12Q12 26 14 54 2 44 3 28q14-14 29-16z" fill="#ffc928" stroke-width="3"/>
        <circle cx="32" cy="12" r="5" fill="#fff" stroke-width="3"/><circle cx="32" cy="32" r="29"/>''',
    "tidal_wave": '''<path d="M2 60Q2 8 38 5q22 0 24 18-6-8-14-5-10 5-6 17 5 13 20 11v14z" fill="#1f9be0"/><path d="M10 56Q10 18 34 13M20 56q-2-22 10-32M31 56q-5-12-2-19" stroke="#8fe0ff" stroke-width="4"/>
        <g fill="#fff"><circle cx="38" cy="8" r="6"/><circle cx="50" cy="10" r="7"/><circle cx="59" cy="19" r="5"/></g>''',
    "swim_ring": f'''<ellipse cx="29" cy="46" rx="27" ry="14" fill="#ff78b4"/><ellipse cx="29" cy="42" rx="13" ry="5" fill="#2fb4ff"/>
        <path d="M46 44q12-10 4-20-7-6-3-12" stroke-width="16"/><path d="M46 44q12-10 4-20-7-6-3-12" stroke="#ff78b4" stroke-width="9"/><circle cx="48" cy="11" r="8" fill="#ff78b4"/>
        <path d="M42 9q-10 0-11 9 7 1 13-4z" fill="{INK}" stroke-width="3"/><circle cx="50" cy="9" r="2.500" fill="{INK}" stroke="none"/><path d="M9 45q2-6 9-8" stroke="#ffd0e4" stroke-width="4"/>''',
    # Cowboyhut im Wolllasso
    "lasso": '''<ellipse cx="32" cy="44" rx="28" ry="15" fill="none" stroke-width="11"/><path d="M14 40Q15 8 26 11q6 4 12 0 11-3 12 29z" fill="#b5713a"/>
        <path d="M14 38q18 8 36 0" stroke="#ffd21f" stroke-width="6"/><ellipse cx="32" cy="44" rx="28" ry="15" fill="none" stroke="#35d6c0" stroke-width="5.500"/>
        <path d="M50 56q6 6 11 4" stroke-width="10"/><path d="M50 56q6 6 11 4" stroke="#35d6c0" stroke-width="5"/>''',
    # Item-Box waehrend der Auslosung
    "roulette": '''<rect x="5" y="5" width="54" height="54" rx="11" fill="#a45cf0"/><path d="M12 16q1-4 6-4h26" stroke="#e3caff" stroke-width="4"/>
        <path d="M22 25q0-10 10-10t10 9q0 6-6 9-4 2-4 7" stroke-width="12"/><path d="M22 25q0-10 10-10t10 9q0 6-6 9-4 2-4 7" stroke="#ffe45c" stroke-width="6"/><circle cx="32" cy="50" r="5" fill="#ffe45c" stroke-width="3"/>''',
}


def find_browser():
    names = ["google-chrome", "chromium", "chrome", "msedge"]
    places = [r"C:\Program Files\Google\Chrome\Application\chrome.exe",
              r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"]
    for hit in [shutil.which(n) for n in names] + [p for p in places if Path(p).exists()]:
        if hit:
            return hit
    sys.exit("Kein Chrome oder Edge gefunden")


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    cell = SIZE * SCALE
    names = list(SYMBOLS)
    # 1,5 Einheiten Rand, damit die Kontur nicht am Bildrand abgeschnitten wird
    svgs = "".join(
        f'<svg style="left:{i * cell}px" width="{cell}" height="{cell}" viewBox="-2 -2 68 68" fill="none" stroke="{INK}" '
        f'stroke-width="4" stroke-linejoin="round" stroke-linecap="round">{SYMBOLS[n]}</svg>' for i, n in enumerate(names))
    page = f"<style>body{{margin:0;background:transparent}}svg{{position:absolute;top:0}}</style>{svgs}"
    with tempfile.TemporaryDirectory() as tmp:
        html, shot = Path(tmp) / "symbols.html", Path(tmp) / "symbols.png"
        html.write_text(page, encoding="utf-8")
        subprocess.run([find_browser(), "--headless=new", "--no-sandbox", "--hide-scrollbars",
                        "--default-background-color=00000000", f"--window-size={cell * len(names)},{cell}",
                        f"--screenshot={shot}", html.as_uri()], check=True, capture_output=True)
        sheet = Image.open(shot).convert("RGBA")
    for i, name in enumerate(names):
        cut = sheet.crop((i * cell, 0, (i + 1) * cell, cell)).resize((SIZE, SIZE), Image.LANCZOS)
        cut.save(out / f"item_{name}.png")
    print(f"{len(names)} Symbole nach {out}")


if __name__ == "__main__":
    main()
