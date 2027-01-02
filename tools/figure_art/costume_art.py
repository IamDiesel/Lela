"""Stoffe der zwoelf Kostueme vom Dezember 2026, direkt auf die abgerollte Haut der 3D-Modelle gemalt.

Aufruf:  python tools/figure_art/costume_art.py [kostuem ...]   (braucht Chrome und die Schrift "Lilita One")
Ziel:    sprites/k3d_<figur>_skin<n>.png, Aufbau wie in tools/build_kart3d_art.py

Kopf, Fell, Gesicht und Ohren kommen unveraendert aus dem Bild der Grundfigur (k3d_<figur>.png). Nur die Kleidung liegt
darueber: Der Rumpf ist 352 x 176 Einheiten gross, Mitte (176) = Bauch, linker und rechter Rand = Rueckenmitte, oben = Hals.
Huete, Kragen und alles, was absteht, baut render/kart3d_costumes.lua.
"""
import html
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

from paint_kit import clip, e, g, line, p, shade, star

SPR = Path(__file__).resolve().parents[2] / "sd_games_examples" / "lola_kart" / "sprites"
W, H, HEAD_H, BODY_W, FINE = 512, 384, 208, 352, 3
INK = "#2b1a1c"


def T(b, x, y, k=1, rot=0): return g(b, f"translate({x} {y}) rotate({rot}) scale({k})")
def rect(x, y, w, h, f, r=0, sw=0, extra=""): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{f}" stroke="{INK if sw else "none"}" stroke-width="{sw}" {extra}/>'
def pat(i, w, h, body, tr=""): return f'<pattern id="{i}" width="{w}" height="{h}" patternUnits="userSpaceOnUse" patternTransform="{tr}">{body}</pattern>'
def txt(x, y, t, size, col, stroke=None, sw=0, font="Lilita One", rot=0):
    st = f'stroke="{stroke}" stroke-width="{sw}" paint-order="stroke" stroke-linejoin="round"' if stroke else ""
    return f'<text x="{x}" y="{y}" font-family="{font}" font-size="{size}" text-anchor="middle" fill="{col}" {st} transform="rotate({rot} {x} {y})">{t}</text>'
def pawprint(x, y, k, col): return T(e(0, 5, 9, 7.5, col) + e(-10, -4, 3.8, 5, col, rot=-20) + e(-3.8, -10, 3.8, 5.4, col) + e(3.8, -10, 3.8, 5.4, col) + e(10, -4, 3.8, 5, col, rot=20), x, y, k)


def front(b): return g(b, f"translate({BODY_W / 2} 0)")
def rear(b): return g(b, "translate(0 0)") + g(b, f"translate({BODY_W} 0)")              # Naht liegt in der Rueckenmitte
def mir(b): return b + g(b, "scale(-1 1)")
def cloth(f, x=0): return rect(x, -4, BODY_W - 2 * x, 184, f)


def salmon(k, x, y, rot=0):
    return T(p("M42,0 L64,-16 Q60,0 64,16Z", "#ef7d62", 4) + p("M-46,2 C-34,-20 6,-22 46,-3 L46,4 C6,22 -30,22 -46,2Z", "#f7937a", 4)
             + p("M-44,4 C-24,18 14,16 40,5 C10,12 -20,10 -44,4Z", "#ffe0d2", 0) + line("M-24,-12 Q-17,1 -24,14", "#c9543e", 3.2) + e(-34, -3, 3.4, 3.4, "#222")
             + p("M-4,-16 L8,-27 L18,-13Z", "#ef7d62", 3.4) + line("M-6,-6 h8 M8,-4 h8 M0,2 h8 M20,-1 h7", "#d9654c", 2.6), x, y, k, rot)


def lola():
    C, D, L = "#dcb67f", "#b98b52", "#efd6a8"
    s = rear(line("M0,0 V60", D, 0)) + cloth(C) + front(p("M-34,-4 L0,70 L34,-4Z", "#fcf7ee", 2.4))
    s += front(mir(p("M-34,-4 L-3,76 L-30,54 L-28,42 L-42,42 L-50,-4Z", L, 2.4)) + line("M0,70 V176", INK, 2.2))
    s += rect(0, 96, BODY_W, 15, D, 0, 2.4) + front(rect(-12, 91, 24, 25, "#8a5a30", 3, 2.4) + rect(-7, 96, 14, 15, D, 2, 2))
    s += front("".join(e(x, y, 4.2, 4.2, "#8a5a30", 1.8) for x in (-20, 20) for y in (84, 128, 154)))
    # Fischkeks in der Tasche, angebissen
    s += front(T(p("M-30,-2 C-18,-20 8,-20 22,-6 L36,-18 Q40,0 36,16 L22,6 C8,20 -18,18 -30,-2Z", "#e8a951", 5) + e(-14, -4, 3, 3, INK), 58, 122, .62, -62) + rect(42, 126, 34, 24, L, 3, 2.2))
    s += rear(shade("M-90,-4 H90 V8 Q0,26 -90,8Z", "#5a3510", .5) + p("M-78,-4 Q0,16 78,-4 V12 Q0,34 -78,12Z", L, 2.4) + txt(-26, 59, "UNDER-", 30, "#ffd84a", INK, 5.5) + txt(-24, 86, "COVER", 30, "#ffd84a", INK, 5.5) + line("M0,112 V176", INK, 2.2)
              + e(-34, 103, 3.6, 3.6, "#8a5a30", 1.6) + e(34, 103, 3.6, 3.6, "#8a5a30", 1.6))
    s += "".join(p(f"M{x-3},{y-1} l3,-3 4,2 -1,5 -5,0Z", "#e8a951", 1.2, "#8a5522") for x, y in ((150, 20), (196, 28), (160, 46), (204, 60), (140, 12), (290, 30), (60, 34), (24, 84), (322, 130), (100, 140)))
    return "", s


TWEED = pat("tw", 18, 18, rect(0, 0, 18, 18, "#8a6a48") + rect(0, 0, 9, 18, "#6f5238", extra='opacity=".55"') + rect(0, 0, 18, 9, "#6f5238", extra='opacity=".55"') + line("M4.5,0 V18 M0,4.5 H18", "#d98f4a", 1.1) + line("M13.5,0 V18 M0,13.5 H18", "#e6d2a8", 0.9))


def snuggles():
    s = cloth("#6b5138") + front(line("M0,0 V176", INK, 2.2) + "".join(e(x, y, 4.4, 4.4, "#d6b06a", 1.8) for x in (-12, 12) for y in (112, 136, 158)))
    s += rect(0, -4, BODY_W, 104, "url(#tw)") + shade(f"M0,92 H{BODY_W} V100 H0Z", "#1c0f06", .5) + front(line("M0,0 V100", INK, 2.4))
    s += front(mir(line("M-60,14 Q-74,60 -72,100", "#4c3524", 2))) + line(f"M0,100 H{BODY_W}", INK, 3)
    note = p("M-34,-23 L33,-25 L35,23 L-32,25Z", "#ffe97a", 2.6) + txt(0, -3, "LOLA", 18, "#33507e") + txt(0, 16, "WAR\u2019S", 18, "#c2323a") + e(0, -20, 3.8, 3.8, "#e2453f", 1.8)
    return TWEED, s + rear(T(note, -34, 66, 1.05, -5))


def duck_life():
    s = p("M88,-4 C96,50 84,80 84,176 H268 C268,80 256,50 264,-4 L230,-4 Q176,62 122,-4Z", "#e23b3b", 2.6) + rear(p("M-94,-4 V180 H94 V-4Z", "#e23b3b", 0))
    s += front(line("M-54,-4 Q0,62 54,-4", "#fff", 4) + txt(0, 92, "BADEMEISTER", 15, "#fff", "#8c1420", 3))
    s += rear(txt(0, 52, "NICHT", 34, "#fff", "#8c1420", 5) + txt(0, 86, "RENNEN!", 33, "#fff", "#8c1420", 5))
    return "", s


ORA = "#ee7a2c"


def duck_fox():
    s = cloth(ORA) + front(e(0, 100, 50, 84, "#fff4e4", 2.4) + rect(-60, -4, 120, 24, ORA))
    s += front(T(p("M-46,-22 L44,-26 L48,22 L-42,27Z", "#dcb25c", 4) + txt(0, 14, "FUX", 38, "#3b4fae", rot=-3), 0, 62, .88, 3))
    tag = p("M-34,-17 L24,-17 L38,0 L24,17 L-34,17Z", "#fffdf0", 3) + e(27, 0, 3.4, 3.4, "#7a5230") + txt(-6, -1, "ECHT", 14.5, "#c2323a") + txt(-6, 13, "KUNSTFELL", 10, "#3a211d")
    s += rear(T(tag, -44, 58, 1.35, -8) + line("M0,0 V176", "#c4541a", 2, 'stroke-dasharray="6 5"'))
    return "", s


def duck_fox_head():
    """Kapuze auf dem Kopf: Gesicht und Hinterkopf bleiben frei (512 x 208, Mitte = Schnabel). Raender wie in kart3d_costumes.lua."""
    hole = lambda x, y, a, b: f"M{x-a},{y} a{a},{b} 0 1 0 {2*a},0 a{a},{b} 0 1 0 {-2*a},0Z"
    F, R = hole(256, 121, 98, 64), hole(0, 112, 56, 64) + hole(512, 112, 56, 64)
    s = f'<path d="M0,0 H512 V208 H0Z {F} {R}" fill="{ORA}" fill-rule="evenodd"/>'
    s += f'<clipPath id="k"><path d="M0,0 H512 V208 H0Z {F} {R}" clip-rule="evenodd"/></clipPath><g clip-path="url(#k)">' + p("M60,208 Q90,150 160,150 L190,190 L256,176 L322,190 L352,150 Q422,150 452,208Z", "#fff4e4", 0) + shade("M0,186 H512 V214 H0Z", "#6a2404", .5) + "</g>"
    s += f'<path d="{hole(256, 121, 106, 71)}" fill="none" stroke="#ffb27a" stroke-width="2" stroke-dasharray="7 5"/>'
    s += line("M172,128 L196,132 M170,142 L195,142 M176,157 L198,151 M340,128 L316,132 M342,142 L317,142 M336,157 L314,151", "#3a211d", 3)      # Filzstift
    for x in (0, 512):
        s += line(f"M{x-52},92 L{x+52},132 M{x-52},132 L{x+52},92", INK, 7) + line(f"M{x-52},92 L{x+52},132 M{x-52},132 L{x+52},92", "#3f9a48", 4)
    s += T(rect(-13, -12, 26, 24, "#3f9a48", 2, 2.4) + line("M-18,-5 h9 M-18,5 h9 M9,-5 h9 M9,5 h9 M-5,-17 v9 M5,-17 v9 M-5,8 v9 M5,8 v9", "#fff1dd", 2.4), 92, 60, .8, -10)
    return "", s


def orange():
    pin = pat("pin", 11, 11, rect(0, 0, 11, 11, "#34384c") + line("M3,-1 V12", "#9aa3bd", 1.3))
    s = cloth("url(#pin)") + front(p("M-36,-4 L0,88 L36,-4Z", "#fff", 2.2) + mir(p("M-40,-4 L-2,96 L-30,66 L-22,50 L-38,46 L-52,-4Z", "#262939", 2.4)) + line("M0,92 V176", INK, 2.2))
    s += front("".join(e(8, y, 3.6, 3.6, "#e8b23a", 1.4) for y in (110, 136, 160)))
    s += rear(txt(-24, 47, "DON", 31, "#ffd9cc", "#1a1d2a", 5.5) + txt(-24, 74, "LACHS", 31, "#ffd9cc", "#1a1d2a", 5.5) + salmon(.80, -26, 98) + line("M0,112 V176", INK, 2.2))
    return pin, s


def hibi(x, y, k, c="#fff", c2="#ffd23f"): return T("".join(f'<ellipse cx="0" cy="-8" rx="5.6" ry="8.4" fill="{c}" transform="rotate({i * 72})"/>' for i in range(5)) + e(0, 0, 3.6, 3.6, c2) + line("M0,0 L5,-8", c2, 2), x, y, k, x % 50)


def peng_m():
    haw = pat("haw", 58.7, 58, rect(0, 0, 59, 58, "#f0503c") + hibi(15, 16, 1.0) + hibi(44, 44, 1.0, "#ffe05a", "#f0503c") + p("M35,8 q12,-6 18,6 q-12,6 -18,-6Z", "#2fae7a", 0) + p("M3,42 q10,-10 20,-2 q-8,10 -20,2Z", "#2fae7a", 0))
    panel = "M-176,-4 H-34 C-22,40 -34,90 -30,164 H-176Z"
    s = front(mir(p(panel, "url(#haw)", 2.6)) + mir(p("M-60,-4 L-34,-4 L-22,30 L-44,46Z", "#ff7a5e", 2.2)))
    s += rear(rect(-4, -4, 8, 167, "url(#haw)") + p("M-70,-4 Q0,18 70,-4 V8 Q0,34 -70,8Z", "#ff7a5e", 2.2) + txt(0, 66, "ALOHA", 38, "#fff", INK, 6) + txt(0, 93, "ANTARKTIS", 24, "#ffe05a", INK, 5))
    return haw, s


def peng_f():
    C, D = "#7b3fc4", "#54258f"
    s = front(mir(p("M-176,-4 H-40 L-34,164 H-176Z", C, 2.6) + p("M-42,-4 L-16,26 L-34,58 L-54,46 L-62,-4Z", D, 2.4)) + mir(line("M-35,60 V164", "#e3e9f3", 3, 'stroke-dasharray="1 7"')))
    s += rear(rect(-4, -4, 8, 167, C)) + rect(0, 150, BODY_W / 2 - 34, 14, D, 0, 2.2) + rect(BODY_W / 2 + 34, 150, BODY_W / 2 - 34, 14, D, 0, 2.2)
    s += rear(T(txt(0, 46, "KALTE", 32, "#fff", INK, 5.5) + txt(0, 76, "FÜSSE", 32, "#ffd23f", INK, 5.5) + txt(0, 97, "TOUR", 20, "#7fe3ff", INK, 4.5), -30, 6))
    return "", s


def peng_f_head(): return "", T(p("M4,-22 L-11,3 L-1,3 L-5,22 L12,-5 L2,-5 L9,-22Z", "#ff4f9e", 2.6), 338, 118, .8, 8)


def girl():
    rb = pat("rb", 29.33, 30, rect(0, 0, 30, 30, "#56308f") + star(8, 8, 3.8, "#ffd95a") + star(22, 22, 2.8, "#ffd95a") + e(21, 6, 1.1, 1.1, "#d9c6ff") + e(6, 22, 1.2, 1.2, "#d9c6ff"))
    s = front(mir(p("M-176,-4 H-30 C-24,30 -40,80 -36,180 H-176Z", "url(#rb)", 2.6) + line("M-30,-4 C-24,30 -40,80 -36,180", "#ffcf4a", 4))) + rear(rect(-4, -4, 8, 184, "url(#rb)"))
    s += rear(txt(0, 60, "FAHR-", 25, "#ffe88a", INK, 5) + txt(0, 85, "SCHÜLERIN", 25, "#ffe88a", INK, 5) + T(rect(-10, -10, 20, 20, "#fff", 1, 2) + txt(0, 6.5, "L", 18, "#c2323a"), 0, 102, 1))
    return rb, s


def boy():
    gi = pat("gi", 14, 14, rect(0, 0, 14, 14, "#fff") + rect(0, 0, 7, 14, "#e2453f", extra='opacity=".55"') + rect(0, 0, 14, 7, "#e2453f", extra='opacity=".55"'))
    s = rear(rect(-60, 0, 120, 180, "#fff") + rect(-13, 0, 26, 180, "#3f73cf") + rect(-56, 0, 26, 180, "#3f73cf") + rect(30, 0, 26, 180, "#3f73cf"))      # das Trikot ohne die Sieben, die steht auf dem Umhang
    # Geschirrtuch als Umhang, liegt rechts neben dem Rumpf im Bild
    s += g(rect(0, 0, 160, 176, "url(#gi)") + T(line("M-26,-34 H27 L-7,44", INK, 24) + line("M-26,-34 H27 L-7,44", "#2f63c8", 16), 80, 108, 1.1) + T(rect(-14, -9, 28, 18, "#fff", 0, 2) + line("M-9,-3 h18 M-9,2 h12", "#8b93a3", 2), 136, 158, .9, 10)
           + rect(0, 164, 160, 12, "#e2453f", 0, 0, 'opacity=".7"'), "translate(352 0)")
    # Backblech als Brustpanzer
    tray = rect(-42, 12, 84, 104, "#a9b4c4", 8, 3) + rect(-34, 20, 68, 88, "#d3dbe6", 5) + line("M-28,28 V88", "#fff", 4, 'opacity=".8"') + line("M-16,38 H18 L-3,92", INK, 16) + line("M-16,38 H18 L-3,92", "#2f63c8", 10.5)
    return gi, s + front(line("M-34,14 L-40,-4 M34,14 L40,-4", "#c98a3a", 5) + tray)


def owl():
    ro = pat("ro", 29.33, 30, rect(0, 0, 30, 30, "#4a63b4") + rect(0, 0, 30, 9, "#33478f", extra='opacity=".7"') + rect(0, 0, 9, 30, "#33478f", extra='opacity=".7"') + line("M0,19 H30 M19,0 V30", "#a9c0f4", 1.6))
    s = front(mir(p("M-176,-4 H-34 C-26,50 -42,110 -34,180 H-176Z", "url(#ro)", 0) + line("M-34,-4 C-26,50 -42,110 -34,180", INK, 17) + line("M-34,-4 C-26,50 -42,110 -34,180", "#dfe8ff", 12) + line("M-34,-4 C-26,50 -42,110 -34,180", "#b9c8ee", 2.6, 'stroke-dasharray="1 8"')))
    s += rear(rect(-4, -4, 8, 184, "url(#ro)") + rect(-150, 118, 300, 13, "#33478f", 0, 2.4)) + front(T(p("M-6,0 l-16,34 12,5 14,-34Z M4,0 l8,36 12,-3 -10,-34Z", "#33478f", 3.4) + e(0, 0, 8, 7, "#4a63b4", 3.4), -40, 124))
    s += rear(txt(0, 58, "404", 48, "#ff5a5a", INK, 6.5) + txt(0, 80, "SCHLAF NICHT", 20, "#fff", INK, 5) + txt(0, 102, "GEFUNDEN", 22, "#fff", INK, 5))
    return ro, s


def d20(k, n, x, y):
    import math
    v = [(math.cos(math.radians(a)) * 40, math.sin(math.radians(a)) * 40) for a in range(-90, 270, 60)]
    t = [(0, -22), (20, 13), (-20, 13)]
    P = lambda q, f, w=3: p("M" + "L".join("%.1f,%.1f" % z for z in q) + "Z", f, w)
    c, c2, c3 = "#e8405a", "#ff8497", "#b3253f"
    s = P(v, c, 5) + P([v[0], v[1], t[0]], c2) + P([v[0], v[5], t[0]], c2) + P([v[1], t[0], t[1]], c) + P([v[5], t[0], t[2]], c)
    s += P([v[1], v[2], t[1]], c3) + P([v[5], v[4], t[2]], c3) + P([v[2], v[3], t[1]], c3) + P([v[3], v[4], t[2]], c3) + P([v[3], t[1], t[2]], c3) + P(t, "#ff6b80", 3.4)
    return T(s + txt(0, 10, n, 21, "#fff", "#7d1428", 3), x, y, k)


def unicorn():
    st = pat("st", 58.66, 58, rect(0, 0, 59, 58, "#3a2a86") + star(13, 15, 7, "#ffd95a") + star(43, 41, 5, "#ffd95a") + e(38, 11, 1.8, 1.8, "#cdbdff") + e(14, 42, 2.1, 2.1, "#cdbdff") + p("M50,16 a7,7 0 1 0 6,10 a5.5,5.5 0 1 1 -6,-10Z", "#cdbdff", 0))
    s = front(mir(p("M-176,-4 H-52 C-60,50 -84,110 -90,180 H-176Z", "url(#st)", 2.6) + line("M-52,-4 C-60,50 -84,110 -90,180", "#ffd95a", 4))) + rear(rect(-4, -4, 8, 184, "url(#st)"))
    s += rear(d20(.92, "20", -20, 78) + txt(-22, 132, "REGEL 1:", 18, "#ffe88a", "#1c1248", 4.5) + txt(-22, 150, "ICH HAB RECHT", 18, "#ffe88a", "#1c1248", 4.5) + line("M-90,164 H90", "#ffd95a", 4))
    return st, s


COSTUMES = {"lola_skin2": (lola, None), "snuggles_skin2": (snuggles, None), "duck_skin2": (duck_life, None), "duck_skin3": (duck_fox, duck_fox_head), "orange_skin2": (orange, None),
            "peng_m_skin2": (peng_m, None), "peng_f_skin2": (peng_f, peng_f_head), "girl_skin2": (girl, None), "boy_skin2": (boy, None), "owl_skin": (owl, None), "unicorn_skin": (unicorn, None)}


CAPES = ("boy_skin2",)                                     # malen auch in das Feld rechts vom Rumpf


def shoot(defs, body):
    """Eine Seite 512 x 384 zeichnen, Rest durchsichtig."""
    with tempfile.TemporaryDirectory() as tmp:
        page, out = Path(tmp) / "p.html", Path(tmp) / "p.png"
        page.write_text(f'<body style="margin:0;background:transparent"><svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}"><defs><filter id="soft" x="-50%" y="-50%" width="200%" height="200%">'
                        f'<feGaussianBlur stdDeviation="6"/></filter>{defs}</defs>{body}</svg>', encoding="utf-8")
        subprocess.run(["google-chrome", "--headless", "--no-sandbox", "--hide-scrollbars", f"--force-device-scale-factor={FINE}", "--default-background-color=00000000",
                        f"--window-size={W},{H}", f"--screenshot={out}", str(page)], check=True, capture_output=True)
        return Image.open(out).convert("RGBA").convert("RGBa").resize((W, H), Image.LANCZOS).convert("RGBA")


def bake(name):
    body, head = COSTUMES[name]
    im = Image.open(SPR / f"k3d_{name.split('_skin')[0]}.png").convert("RGBA").crop((0, 0, W, H))
    d1, s1 = body()
    d2, s2 = head() if head else ("", "")
    s = clip("bb", f"M0,{HEAD_H} H{W if name in CAPES else BODY_W} V{H} H0Z", g(s1, f"translate(0 {HEAD_H}) scale(1 {174 / 176})")) + clip("hh", f"M0,0 H{W} V{HEAD_H} H0Z", s2)
    im.alpha_composite(shoot(d1 + d2, s))
    im = im.convert("RGB")
    sheet = Image.new("RGB", (W, H * 3 // 2), im.getpixel((0, 100)))
    sheet.paste(im, (0, 0))
    sheet.paste(im.resize((W // 2, H // 2), Image.BOX), (0, H))
    sheet.paste(im.resize((W // 4, H // 4), Image.BOX), (W // 2, H))
    sheet.save(SPR / f"k3d_{name}.png")


if __name__ == "__main__":
    for n in sys.argv[1:] or COSTUMES:
        bake(n)
        print(n)
