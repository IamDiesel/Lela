"""Malkasten fuer die neuen Figuren: SVG-Bausteine im Stil der vorhandenen Zeichnungen (dunkle Umrisslinie, weiche Schattierung).

Jede Figur ist auf 400 x 480 Einheiten gemalt, von vorn und von hinten, und hat dieselben Kopfmasse (HF). Zwei Fassungen:
  full  fertige Zeichnung mit Umriss, Pfoten und Zubehoer
  skin  nur die Bemalung von Kopf und Rumpf, daraus entsteht die Oberflaeche des 3D-Modells
"""
import math

W, H = 400, 480
HF = (200, 90, 300, 126, 208)          # Kopf: Mitte x, Scheitel y, Kinn y, halbe Breite, breiteste Zeile
FORM = (2.3, 2.2)
INK = "#33201c"


def head_path(grow=0.0, hf=HF, form=FORM):
    """Umriss des Kopfs, genau wie im 3D-Modell (Superellipse)."""
    cx, top, chin, w, wide = hf
    right = []
    for i in range(41):
        y = top + (chin - top) * (1 - math.cos(math.pi * i / 40)) / 2
        u, p = ((wide - y) / (wide - top), form[0]) if y < wide else ((y - wide) / (chin - wide), form[1])
        right.append((w * max(0, 1 - u ** p) ** (1 / p), y))
    k = 1 + grow / w
    pts = [(cx + x * k, wide + (y - wide) * k) for x, y in right] + [(cx - x * k, wide + (y - wide) * k) for x, y in reversed(right)]
    return "M" + "L".join(f"{x:.1f},{y:.1f}" for x, y in pts) + "Z"


def p(d, fill="none", sw=5, ink=INK, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke="{ink if sw else "none"}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round" {extra}/>'


def e(x, y, rx, ry=None, fill="#000", sw=0, rot=0, ink=INK, extra=""):
    t = f'transform="rotate({rot} {x} {y})"' if rot else ""
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry or rx}" fill="{fill}" stroke="{ink if sw else "none"}" stroke-width="{sw}" {t} {extra}/>'


def line(d, col=INK, sw=4, extra=""):
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round" {extra}/>'


def grad(i, *stops, x=0.35, y=0.25, r=0.85):
    s = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<radialGradient id="{i}" cx="{x}" cy="{y}" r="{r}">{s}</radialGradient>'


def lin(i, *stops):
    s = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1">{s}</linearGradient>'


def clip(i, d, body):
    return f'<clipPath id="{i}"><path d="{d}"/></clipPath><g clip-path="url(#{i})">{body}</g>'


def g(body, tr):
    return f'<g transform="{tr}">{body}</g>'


def mirror(body):
    return g(body, f"translate({W} 0) scale(-1 1)")


def blush(x, y, rx=20, ry=12, col="#ff7d6e", o=0.42):
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{col}" opacity="{o}" filter="url(#soft)"/>'


def shade(d, col="#000", o=0.16):
    """Weicher Schatten innerhalb einer Flaeche."""
    return f'<path d="{d}" fill="{col}" opacity="{o}" filter="url(#soft)"/>'


def star(x, y, r, col, n=5, inner=0.45, rot=-90, sw=0):
    pts = []
    for i in range(2 * n):
        q, a = (r if i % 2 == 0 else r * inner), math.radians(rot + i * 180 / n)
        pts.append(f"{x + q * math.cos(a):.1f},{y + q * math.sin(a):.1f}")
    return p("M" + "L".join(pts) + "Z", col, sw)


def svg(defs, body, w=W, h=H, box=None):
    b = box or (0, 0, w, h)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{b[2]}" height="{b[3]}" viewBox="{b[0]} {b[1]} {b[2]} {b[3]}">'
            f'<defs><filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="6"/></filter>{defs}</defs>{body}</svg>')
