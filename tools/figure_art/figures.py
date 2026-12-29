"""Die vier neuen Zeichnungen: Fuchs im Kuekenkostuem, Dino-Baby, Eule und Frettchen. Aufruf ueber render.py."""
from paint_kit import *

HEAD = head_path()
POSES = ("win_a", "win_b", "clap_a", "clap_b")          # Fassungen fuers Siegerpodest
BODY = "M140,290 C108,318 92,372 96,420 C98,452 118,470 150,471 L250,471 C282,470 302,452 304,420 C308,372 292,318 260,290 Z"
BODY_SHADE = "M96,420 C98,462 118,476 150,476 L250,476 C290,476 306,440 304,400 C296,440 262,454 200,454 C140,454 108,440 96,420Z"
NECK_SHADE = "M120,285 Q200,345 280,285 L280,300 Q200,372 120,300Z"


def body_shade(full, col, a, b):
    """Schatten unten am Rumpf und unter dem Kinn, nie ueber den Umriss hinaus."""
    return clip("bd", BODY if full else "M0,270H400V480H0Z", shade(BODY_SHADE, col, a) + shade(NECK_SHADE, col, b))


def head_shade(full, col, o):
    return clip("hs", HEAD if full else "M0,0H400V304H0Z", shade("M70,238 Q90,308 200,310 Q310,308 330,238 L340,330 L60,330Z", col, o))


def eye(x, y, rx, ry, iris, iris2, look=0, white="#fff", pupil=0.55):
    """Grosses Auge mit Glanzlichtern wie bei den vorhandenen Figuren."""
    ix = x + look
    return (e(x, y, rx, ry, white, 4) + e(ix, y + ry * 0.08, rx * 0.72, ry * 0.76, iris) + e(ix, y + ry * 0.36, rx * 0.50, ry * 0.40, iris2)
            + e(ix, y + ry * 0.04, rx * pupil * 0.72, ry * pupil * 0.78, "#1c100e") + e(ix - rx * 0.26, y - ry * 0.30, rx * 0.24, ry * 0.22, "#fff") + e(ix + rx * 0.24, y + ry * 0.38, rx * 0.11, ry * 0.11, "#fff"))


def paw(x, y, col, dark, r=27, toes=True):
    """Pfote am Ende des Aermels, Blick von vorn."""
    s = e(x, y, r, r * 0.9, col, 5) + shade(f"M{x - r},{y + 4} Q{x},{y + r * 1.3} {x + r},{y + 4} Q{x},{y + r * 0.8} {x - r},{y + 4}Z", "#000", 0.22)
    if toes:
        s += line(f"M{x - 8},{y + 8} v12 M{x + 8},{y + 8} v12", dark, 3.5)
    return s


# ================================================================ Fuchs, der sich ueber das Entenkueken lustig macht

YEL, YEL2, YEL3 = "#ffd84a", "#f3b01e", "#fff0a0"
FOX_DEFS = (grad("yb", (0, "#ffe26a"), (0.6, YEL), (1, "#f2b52c")) + grad("fo", (0, "#f6812f"), (0.6, "#ee6c26"), (1, "#cf5414"))
            + lin("bill", (0, "#ffb545"), (0.55, "#f58a1c"), (1, "#d9690e")) + lin("cd", (0, "#f2cf6e"), (1, "#d6a23c")))
OPEN_FOX = "M200,152 C262,150 300,180 298,224 C296,268 256,297 200,297 C144,297 104,268 102,224 C100,180 138,150 200,152Z"


def fluff(pts, col="#f0ab1a", sw=3.5):
    """Kleine Flaumbogen auf dem Plueschstoff."""
    return "".join(line(f"M{x - 7},{y - 3} q7,9 14,0", col, sw) for x, y in pts)


def fox_ear():
    return (p("M96,128 C74,92 70,46 82,20 C108,34 138,62 150,96 Z", "url(#fo)")
            + p("M84,50 C80,36 80,28 84,20 C98,28 112,40 122,52 C108,46 96,46 84,50Z", "#5b2f1f", 0)
            + p("M100,112 C88,88 86,66 90,54 C108,62 126,82 134,100 Z", "#fff1dd", 3, "#a5643f")
            + p("M84,118 l10,-12 8,9 11,-13 9,8 12,-13 6,10 16,-8 -4,22 -58,16Z", YEL, 4.5))      # ausgefranstes Loch in der Kapuze


def fox_face():
    s = e(200, 224, 118, 90, "url(#fo)")
    s += p("M92,226 C120,206 152,206 172,222 C184,206 216,206 228,222 C248,206 280,206 308,226 C300,280 262,304 200,304 C138,304 100,280 92,226Z", "#fff4e4", 0)
    s += shade("M100,262 Q200,330 300,262 L300,310 L100,310Z", "#a65a2a", 0.25)
    s += blush(128, 244) + blush(272, 244)
    s += eye(152, 200, 21, 25, "#7a3f1c", "#c67a35", 4)                                       # weit offenes Auge
    # zugekniffenes Auge: er zwinkert uns zu
    s += line("M228,206 Q248,182 270,204", INK, 6.5) + line("M270,204 l9,-3 M266,198 l8,-7", INK, 4)
    s += line("M132,168 Q150,156 170,166", "#5b2f1f", 6) + line("M232,172 Q250,164 268,176", "#5b2f1f", 6)
    s += p("M184,222 Q200,214 216,222 Q214,236 200,239 Q186,236 184,222Z", "#3a211d", 3) + e(194, 223, 5, 2.6, "#a0766a")
    # breites Grinsen, Zunge raus
    s += p("M160,246 C176,256 190,254 200,244 C210,254 230,256 246,238 C246,272 226,288 202,288 C180,288 164,272 160,246Z", "#6e1f22", 4.5)
    s += p("M184,272 C188,262 220,262 224,272 C228,290 222,303 206,303 C188,303 180,290 184,272Z", "#ff7f86", 4) + line("M205,270 v18", "#d9525e", 3)
    s += p("M172,253 l6,11 6,-9Z", "#fff", 2.5) + p("M226,253 l6,10 5,-13Z", "#fff", 2.5)
    return s


def crown():
    """Selbst gebastelte Pappkrone, schief, mit Wachsmaler verziert und mit Klebeband gehalten."""
    s = p("M-58,34 L-66,-18 L-36,4 L-22,-34 L0,2 L24,-36 L36,4 L64,-20 L58,34 Q0,46 -58,34Z", "url(#cd)", 5)
    s += line("M-52,24 Q0,36 52,24", "#b07c22", 3, 'stroke-dasharray="7 6"')
    s += e(0, 17, 7.5, 9, "#e8434a", 3, 8) + e(-34, 14, 6, 7, "#4aa3e8", 3, -14) + e(34, 13, 6, 7, "#63b84e", 3, 12)
    s += line("M-24,-16 l5,12 M24,-18 l-3,13 M-56,0 l5,9 M56,-2 l-6,10", "#e8434a", 3)
    s += p("M36,-2 l26,10 -5,15 -26,-10Z", "#f7f3e6", 2, "#b9ad8c", 'opacity="0.9"')
    return s


def fox_front(full):
    s = ""
    if full:
        # Fuchsschwanz bricht hinten durch die Naht
        s += p("M278,440 C340,452 386,414 384,352 C382,322 368,300 352,292 C352,318 338,336 316,352 C292,372 270,398 278,440Z", "url(#fo)")
        s += p("M384,352 C382,322 368,300 352,292 C352,304 349,314 343,323 C352,324 356,332 354,342 C366,338 376,342 384,352Z", "#fff4e4", 4.5)
        s += line("M282,404 l14,-4 M280,420 l14,2 M284,436 l12,6", YEL2, 5)
    s += p(BODY, "url(#yb)", 5 if full else 0) if full else f'<rect x="0" y="280" width="400" height="200" fill="{YEL}"/>'
    s += e(200, 404, 62, 66, YEL3, 0, extra='opacity="0.75"')
    s += body_shade(full, "#b5650a", 0.35, 0.45)
    s += fluff([(130, 370), (118, 402), (272, 372), (284, 404), (146, 438), (258, 440), (178, 446), (222, 446)])
    # Reissverschluss, Bastelschild an der Schnur
    s += line("M200,318 V470", "#c9801a", 7) + line("M200,318 V470", "#fff2b8", 3, 'stroke-dasharray="4 5"')
    s += line("M158,304 Q176,344 200,350 Q224,344 242,304", "#d23b3b", 4)
    s += g(p("M-44,-20 L42,-24 L46,20 L-40,26Z", "url(#cd)", 4) + line("M-32,-8 q-8,0 -8,8 q0,8 8,8 q8,0 8,-8 q0,-8 -8,-8 M-30,4 l8,8 M-16,-8 v9 q0,8 6,8 q6,0 6,-8 v-9 M2,9 l6,-18 l7,17 M5,3 l8,-1 M22,-11 v18 M34,-12 l-11,10 l12,8", "#3b4fae", 4), "translate(200 368) rotate(-5)")
    if full:
        # Aermel als Kuekenfluegel, darunter die echten Pfoten
        w = p("M120,312 C88,322 66,350 70,384 C62,392 66,404 76,404 C78,416 92,420 100,412 C108,420 122,416 124,404 C146,392 156,360 146,330Z", "url(#yb)") + fluff([(96, 356), (112, 382), (88, 386)])
        s += w + mirror(w) + paw(128, 410, "#6a3a26", "#3a1d14") + mirror(paw(128, 410, "#6a3a26", "#3a1d14"))
        ear = fox_ear()
        s += ear + mirror(ear)
    s += p(HEAD, "url(#yb)", 5 if full else 0) if full else f'<rect x="0" y="0" width="400" height="302" fill="{YEL}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", shade("M70,230 Q90,310 200,312 Q310,310 330,230 L340,330 L60,330Z", "#b5650a", 0.35)
              + fluff([(110, 176), (92, 206), (290, 176), (308, 206), (100, 238), (300, 238)]))
    # Gesicht in der Kapuze
    s += clip("fc", OPEN_FOX, fox_face() + shade("M96,146 H304 V178 Q200,196 96,178Z", "#5b1c00", 0.42)) + p(OPEN_FOX, "none", 5) + p(OPEN_FOX, "none", 4, YEL3, 'transform="translate(200 224) scale(1.045) translate(-200 -224)"')
    # hochnaesige Entenaugen wie beim Original, nur aufgenaeht
    for x in (128, 272):
        s += line(f"M{x - 15},134 q15,19 30,0", INK, 6.5) + line(f"M{x - 12},142 l-6,6 M{x},145 v8 M{x + 12},142 l6,6", INK, 3.5)
    if full:
        s += '<g transform="translate(200 148) scale(0.80 0.95) translate(-200 -146)">'
        s += p("M116,160 C120,132 160,120 200,120 C240,120 280,132 284,160 C262,178 232,166 200,166 C168,166 138,178 116,160Z", "url(#bill)")
        s += p("M126,156 C140,138 170,132 200,132 C226,132 250,136 264,146 C236,140 160,140 126,156Z", "#ffd58a", 0) + e(186, 137, 3.6, 2.6, "#8a4208") + e(214, 137, 3.6, 2.6, "#8a4208") + "</g>"
        s += g(crown(), "translate(212 72) rotate(11) scale(0.92)") + line("M160,78 Q150,96 128,112 M270,88 Q284,104 290,122", "#d23b3b", 2.5)
    return s


def fox_rear(full):
    s = p(BODY, "url(#yb)") if full else f'<rect y="280" width="400" height="200" fill="{YEL}"/>'
    s += body_shade(full, "#b5650a", 0.35, 0.45) + fluff([(140, 350), (170, 376), (232, 350), (262, 378), (130, 398), (270, 420), (150, 430)])
    # Waschzettel haengt heraus, Flicken
    s += g(p("M-15,0 h30 v34 h-30Z", "#fbf8ee", 3.5) + line("M-8,10 h16 M-8,17 h12 M-8,24 h16", "#8b93a3", 2.6), "translate(214 304) rotate(-7)")
    s += g(p("M-20,-18 h40 v36 h-40Z", "#f58a1c", 3.5) + line("M-26,-8 h12 M-26,8 h12 M14,-8 h12 M14,8 h12 M-8,-24 v12 M8,-24 v12 M-8,12 v12 M8,12 v12", "#7a3a08", 3), "translate(154 414) rotate(9)")
    if full:
        w = p("M120,312 C88,322 66,350 70,384 C62,392 66,404 76,404 C78,416 92,420 100,412 C108,420 122,416 124,404 C146,392 156,360 146,330Z", "url(#yb)") + fluff([(96, 356), (112, 382), (88, 386)])
        s += w + mirror(w)
        s += p("M214,446 C260,478 346,470 372,404 C382,374 376,346 362,330 C352,352 334,362 312,370 C270,384 226,400 214,446Z", "url(#fo)")
        s += p("M372,404 C382,374 376,346 362,330 C356,343 347,352 336,359 C346,364 346,374 340,382 C354,382 366,390 372,404Z", "#fff4e4", 4.5)
        s += p("M200,430 l14,-10 4,12 14,-8 2,14 14,-2 -8,16 -36,10Z", YEL2, 4)
        ear = (p("M96,128 C74,92 70,46 82,20 C108,34 138,62 150,96 Z", "url(#fo)") + p("M88,100 C74,72 74,40 82,20 C104,32 128,54 142,80 l-14,-2 -8,10 -10,-6 -8,12Z", "#5b2f1f", 0)
               + p("M96,128 C74,92 70,46 82,20 C108,34 138,62 150,96 Z", "none") + p("M84,118 l10,-12 8,9 11,-13 9,8 12,-13 6,10 16,-8 -4,22 -58,16Z", YEL, 4.5))
        s += ear + mirror(ear)
    s += p(HEAD, "url(#yb)") if full else f'<rect width="400" height="302" fill="{YEL}"/>'
    s += line("M200,96 Q212,196 200,296", "#d8951a", 4, 'stroke-dasharray="10 7"') + fluff([(130, 160), (110, 200), (150, 210), (250, 166), (290, 204), (252, 226), (140, 254), (264, 262), (178, 140), (230, 126)])
    s += head_shade(full, "#b5650a", 0.35)
    if full:
        s += line("M126,118 Q200,146 276,112", "#d23b3b", 3.5) + g(p("M-58,34 L-66,-18 L-36,4 L-22,-34 L0,2 L24,-36 L36,4 L64,-20 L58,34 Q0,46 -58,34Z", "#d9b25c", 5)
                + p("M-14,10 h30 v17 h-30Z", "#f7f3e6", 2, "#b9ad8c", 'opacity="0.9"') + line("M-46,8 l12,14 M34,20 l10,-12", "#b88c36", 3), "translate(188 66) rotate(-11)")
    return s


# ================================================================ Dino-Baby

GRN, GRN2, GRN3 = "#6cc04a", "#3f9434", "#a6e07a"
DINO_DEFS = grad("gn", (0, "#83cf5c"), (0.6, GRN), (1, "#4a9c3c")) + grad("sk", (0, "#ffe2c8"), (0.7, "#fdc9a4"), (1, "#eda47c")) + lin("sp", (0, "#ffb14a"), (1, "#ef6a2a")) + grad("eg", (0, "#fffdf4"), (0.7, "#f3e8d0"), (1, "#d8c6a2"))
OPEN_DINO = "M200,158 C258,158 296,186 294,228 C292,270 254,296 200,296 C146,296 108,270 106,228 C104,186 142,158 200,158Z"


def spots(pts, col="#4fa63a"):
    return "".join(e(x, y, r, r * 0.8, col, 0, 15) for x, y, r in pts)


def baby_face():
    s = e(200, 230, 110, 84, "url(#sk)")
    s += p("M184,160 C176,182 190,196 202,190 C214,184 206,172 198,176 M206,160 C222,170 232,182 226,194", "none", 7, "#7a4a2c")
    s += blush(134, 246, 24, 15, "#ff6f61", 0.5) + blush(266, 246, 24, 15, "#ff6f61", 0.5)
    s += line("M138,222 Q156,200 176,220", INK, 6.5) + line("M224,220 Q244,200 262,222", INK, 6.5)
    s += line("M146,196 Q158,190 170,195 M230,195 Q242,190 254,196", "#8a5a38", 5)
    s += line("M194,235 q6,6 12,0", "#c9774f", 4)
    s += p("M168,250 Q200,262 232,250 C230,278 216,287 200,287 C184,287 170,278 168,250Z", "#8a2530", 4.5) + e(200, 280, 17, 7, "#ff8a8f") + p("M192,256 q8,2 16,0 l-2,11 q-6,2 -12,0Z", "#fff", 2.5)
    return s


def teeth(y=161):
    out = ""
    for i, x in enumerate((134, 160, 186, 214, 240, 266)):
        dy = abs(x - 200) ** 2 / 330
        out += p(f"M{x - 12},{y + dy - 2 + (x < 200) * 3} L{x + 12},{y + dy - 2 + (x > 200) * 3} L{x},{y + dy + 21} Z", "#fffdf2", 4)
    return out


def spike(x, y, w, h, rot=0):
    return g(p(f"M{-w},{6} Q{-w * 0.5},{-h * 0.6} 0,{-h} Q{w * 0.5},{-h * 0.6} {w},{6}Z", "url(#sp)", 5), f"translate({x} {y}) rotate({rot})")


def shell(front=True):
    """Untere Haelfte der Eierschale, in der er noch sitzt."""
    d = "M82,404 l22,-20 18,20 22,-24 20,24 20,-20 22,20 20,-22 20,22 22,-22 18,20 32,-18 C322,448 288,480 200,480 C112,480 80,448 82,404Z"
    s = p(d, "url(#eg)") + spots([(120, 430, 8), (160, 456, 6), (236, 436, 9), (280, 452, 6), (204, 462, 5)], "#c7dba0")
    return s + line("M250,412 l-8,14 12,10 -7,12", "#b49c74", 3.5) if front else s + line("M150,412 l9,16 -11,10 8,14", "#b49c74", 3.5)


def dino_sleeve():
    return p("M122,312 C92,322 74,350 78,380 C80,398 100,410 122,404 C146,396 156,360 148,330Z", "url(#gn)") + spots([(98, 352, 8), (116, 376, 6)])


def dino_front(full):
    s = ""
    if full:
        s += p("M280,440 C330,450 372,424 384,372 C388,352 382,338 374,332 C366,360 340,366 312,380 C286,394 270,414 280,440Z", "url(#gn)")
        s += spike(352, 366, 13, 26, 24) + spike(318, 382, 14, 28, 6) + p("M280,440 C330,450 372,424 384,372 C370,404 330,414 296,412Z", GRN2, 0, extra='opacity="0.55"')
    s += p(BODY, "url(#gn)") if full else f'<rect y="280" width="400" height="200" fill="{GRN}"/>'
    belly = "M158,312 C140,350 138,420 160,474 L240,474 C262,420 260,350 242,312 Q200,330 158,312Z"
    s += p(belly, "#fff3c4", 4, "#3f7f2e") + "".join(line(f"M{150 + abs(i - 2) * 2},{342 + i * 26} Q200,{354 + i * 26} {250 - abs(i - 2) * 2},{342 + i * 26}", "#e2c67c", 4) for i in range(5))
    s += body_shade(full, "#0b3a10", 0.35, 0.42)
    # Schnuller am Band
    s += line("M172,316 Q176,344 190,356", "#5fb4e8", 5) + e(172, 316, 7, 7, "#ffd84a", 3) + e(197, 368, 17, 11, "#5fb4e8", 4) + e(197, 366, 6, 6, "#ffd84a", 3) + e(197, 388, 9, 9, "none", 4)
    if full:
        s += dino_sleeve() + mirror(dino_sleeve())
        claws = "".join(p(f"M{x - 8},392 q8,-8 16,0 l-7,17Z", "#fff3c4", 3.5) for x in (104, 122, 140))
        fist = e(126, 412, 24, 21, "url(#sk)", 5) + line("M116,418 v9 M126,420 v9 M136,418 v9", "#c9774f", 3)
        s += fist + claws + mirror(fist + claws) + shell()
        s += spike(200, 82, 20, 44) + spike(166, 88, 15, 30, -14) + spike(234, 88, 15, 30, 14)
    s += p(HEAD, "url(#gn)") if full else f'<rect width="400" height="302" fill="{GRN}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", spots([(104, 180, 11), (92, 206, 7), (298, 176, 12), (310, 204, 7), (112, 146, 7), (290, 148, 8)])
              + shade("M70,240 Q90,312 200,314 Q310,312 330,240 L340,330 L60,330Z", "#0b3a10", 0.35))
    s += clip("fc", OPEN_DINO, baby_face() + shade("M96,150 H304 V178 Q200,190 96,178Z", "#5b1c00", 0.35)) + p(OPEN_DINO, "none", 5)
    s += teeth() + e(182, 134, 5, 7, "#2c6a26", 0, 20) + e(218, 134, 5, 7, "#2c6a26", 0, -20)
    if full:
        for m in (0, 1):                                                              # Kulleraugen, eins schielt
            x = 144 if m == 0 else 256
            s += e(x, 96, 29, 30, "url(#gn)", 5) + e(x, 96, 20, 21, "#fff", 4) + e(x + (6 if m == 0 else -7), 101 - m * 9, 10, 11, "#20140f") + e(x + (3 if m == 0 else -10), 96 - m * 9, 3.5, 3.5, "#fff")
    return s


def dino_rear(full):
    s = p(BODY, "url(#gn)") if full else f'<rect y="280" width="400" height="200" fill="{GRN}"/>'
    s += spots([(142, 356, 12), (262, 350, 10), (128, 392, 8), (272, 392, 13), (160, 420, 9), (246, 428, 8)]) + body_shade(full, "#0b3a10", 0.35, 0.42)
    if full:
        s += dino_sleeve() + mirror(dino_sleeve()) + spike(200, 350, 16, 26) + spike(200, 384, 17, 28)
        s += shell(False)
        s += p("M170,408 C168,450 200,470 250,462 C310,454 352,420 366,372 C352,390 326,398 296,398 C262,398 236,392 230,404 Z", "url(#gn)") + spike(256, 398, 14, 26, 8) + spike(296, 398, 13, 24, -6) + spike(332, 388, 10, 19, -20)
        ear = e(144, 96, 29, 30, "url(#gn)", 5)
        s += ear + mirror(ear)
    s += p(HEAD, "url(#gn)") if full else f'<rect width="400" height="302" fill="{GRN}"/>'
    s += spots([(120, 160, 14), (100, 200, 9), (140, 230, 12), (286, 164, 13), (304, 210, 9), (262, 238, 13), (150, 130, 7), (252, 130, 8), (120, 262, 8), (286, 266, 8)])
    s += head_shade(full, "#0b3a10", 0.35)
    if full:
        s += "".join(spike(200, y, w, h) for y, w, h in ((286, 18, 34), (244, 21, 40), (198, 24, 46), (148, 24, 48), (102, 22, 46)))
    return s


# ================================================================ Krachkauz: weiss alles besser, hoert Metal, ist Informatiker, traegt Bandshirt und keine Brille

BRN, BRN2, BRN3 = "#8d6748", "#5f4230", "#bb9470"
OWL_DEFS = (grad("br", (0, BRN3), (0.5, BRN), (1, "#5a3d2b")) + grad("cr", (0, "#fffaf0"), (0.7, "#f4e4c8"), (1, "#d8bd92")) + lin("bk", (0, "#fcc04e"), (1, "#e0851c"))
            + lin("ha", (0, "#4a3a5e"), (0.5, "#241c30"), (1, "#15101d")) + lin("ve", (0, "#3a3d49"), (1, "#1f2027")))


def chevrons(rows, col="#a57a50", x0=200):
    return "".join(line(f"M{x0 + dx - 7},{y} l7,8 7,-8", col, 4.5) for y, xs in rows for dx in xs)


def bolt(x, y, k, col):
    return g(p("M4,-20 L-10,3 L-1,3 L-5,20 L11,-5 L2,-5 L8,-20Z", col, 3), f"translate({x} {y}) scale({k})")


SHIRT, SHIRT2 = "#2b2d36", "#15161c"
TEE = "M140,290 C108,318 94,366 95,410 C96,426 98,436 103,444 Q200,462 297,444 C302,436 304,426 305,410 C306,366 292,318 260,290 Z"


def owl_wing(raised=False):
    """Fluegel mit kurzem Shirtaermel und Festivalbaendchen."""
    if raised:
        # Offener, gefaecherter Fluegel, der mahnend wedelt ("aber, aber"). Bewusst keine
        # einzelne Feder ueber einer Faust, das sah wie ein Mittelfinger aus.
        fan = "".join(g(p(f"M-9,4 C-15,{-n * 0.45:.0f} -13,{-n * 0.86:.0f} 0,{-n} C13,{-n * 0.86:.0f} 15,{-n * 0.45:.0f} 9,4Z", "url(#br)", 4.5) + line(f"M0,{-n * 0.42:.0f} V{-n * 0.74:.0f}", BRN2, 3.5),
                        f"translate(326 284) rotate({w})") for w, n in ((58, 50), (36, 66), (13, 76), (-10, 74)))
        return (fan + p("M280,350 C300,346 306,322 308,300 C308,280 318,268 332,270 C348,272 352,288 344,300 C338,326 318,346 304,362Z", "url(#br)")
                + line("M320,284 q6,7 13,2", BRN2, 4) + p("M317,271 C324,266 336,266 343,276 L341,290 L315,284Z", "#8d6748", 0)
                + line("M348,192 Q362,198 369,211 M354,176 Q372,183 381,199", INK, 4.5)
                + p("M302,300 l38,14 -4,10 -37,-15Z", "#e4485a", 3.5) + p("M298,311 l37,15 -5,9 -35,-15Z", "#ffd84a", 3.5)
                + p("M258,306 C282,300 308,314 326,336 L304,366 C294,356 282,352 270,356Z", "url(#ve)"))
    return (p("M122,330 C92,340 72,372 78,408 C82,420 94,418 98,410 C102,424 116,422 118,410 C124,420 136,416 138,404 C152,380 154,356 146,336Z", "url(#br)")
            + line("M92,384 q8,8 16,2 M112,392 q8,8 14,2", BRN2, 4) + p("M122,310 C92,320 72,340 70,362 Q100,382 136,376 C152,360 156,342 148,326Z", "url(#ve)"))


def band_logo(x, y, k):
    """Name der (erfundenen) Lieblingsband in Zackenschrift: SCHUHUU."""
    z = ("M-60,-10 L-76,-16 L-66,-2 L-74,16 L-54,8 M60,-10 L76,-16 L66,-2 L74,16 L54,8 "
         "M-40,-9 H-52 V0 H-41 V9 H-54 M-22,-9 H-34 V9 H-22 M-15,-10 V10 M-15,0 H-5 M-5,-10 V10 M3,-10 V9 H13 V-10 M20,-10 V10 M20,0 H30 M30,-10 V10 M38,-10 V9 H48 V-10")
    return g(line(z, "#b51f33", 9) + line(z, "#f4efe2", 4.5), f"translate({x} {y}) scale({k})")


def owl_print():
    """Aufdruck: Bandname, darunter Eule mit Blitzen."""
    s = band_logo(200, 366, 0.60)
    s += bolt(163, 408, 0.95, "#ffd84a") + g(bolt(0, 0, 0.95, "#ffd84a"), "translate(237 408) scale(-1 1)")
    k = p("M176,372 L168,352 L188,362 Q200,358 212,362 L232,352 L224,372 C234,392 222,416 200,424 C178,416 166,392 176,372Z", "#e9e2d2", 4)
    k += e(188, 386, 9.5, 10, "#b51f33", 3) + e(212, 386, 9.5, 10, "#b51f33", 3) + e(188, 386, 3.5, 4.5, "#fff") + e(212, 386, 3.5, 4.5, "#fff") + p("M195,396 h10 l-5,12Z", "#ffb42e", 3)
    s += g(k, "translate(200 406) scale(0.80) translate(-200 -390)")
    return s


def owl_tuft():
    return p("M96,150 C84,112 84,64 66,22 C104,38 144,68 160,112 Z", "url(#br)") + p("M66,22 C84,30 102,42 118,56 l-10,2 -4,12 -10,-4 -8,12 C84,58 76,42 66,22Z", "#2a1d18", 0) + p("M96,150 C84,112 84,64 66,22 C104,38 144,68 160,112 Z", "none") + p("M106,130 C102,106 98,86 92,70 C112,82 130,98 140,116Z", "#f4e4c8", 3, "#a57a50")


def owl_disc():
    """Gesichtsschleier mit feinen Federstrahlen rund um die Augen."""
    half = p("M200,146 C168,120 108,134 98,190 C90,246 140,292 200,296Z", "url(#cr)", 0)
    rays = "".join(line(f"M{149 + 38 * math.cos(t):.1f},{198 + 39 * math.sin(t):.1f} L{149 + r * math.cos(t):.1f},{198 + r * math.sin(t):.1f}", "#c99f6e", 4)
                   for t, r in ((math.radians(a), 49 if a % 40 else 53) for a in range(60, 290, 20)))
    half += e(149, 198, 38, 39, "#c08a58", 0) + rays
    rim = line("M200,148 C168,120 108,134 98,190 C90,246 140,292 200,296", BRN2, 6)
    return half + mirror(half) + rim + mirror(rim)


def owl_eyes():
    s = ""
    for x, lid in ((149, 14), (251, 9)):
        s += e(x, 196, 30, 31, "#ffb42e", 5) + e(x, 200, 22, 22, "#ffd766") + e(x + 2, 198, 15, 16, "#140d10") + e(x - 7, 190, 6, 6, "#fff") + e(x + 9, 206, 3, 3, "#fff")
        # halb gesenkte Lider: gelangweilt von so viel Unwissen
        s += clip(f"lid{x}", f"M{x - 33},160 h66 v{36 - lid + 14 - 10} q-33,{-lid + 10} -66,0Z", e(x, 196, 30, 31, BRN, 5)) + line(f"M{x - 29},{186 - lid + 14} q29,{-lid + 8} 58,0", INK, 5.5)
    s += line("M118,158 L176,170", INK, 9) + line("M224,150 Q252,128 284,146", INK, 9)                      # eine Braue skeptisch hoch
    return s


def usb_stick():
    """Schluesselband mit USB-Stick: Krachkauz ist Informatiker."""
    return (line("M160,300 Q176,322 198,326 Q224,322 240,300", INK, 8) + line("M160,300 Q176,322 198,326 Q224,322 240,300", "#7bd23e", 4.5)
            + g(p("M-5,-2 h10 v8 h-10Z", "#c5ccd8", 3) + p("M-8,6 h16 v20 q0,4 -4,4 h-8 q-4,0 -4,-4Z", "#7bd23e", 3.5) + e(0, 18, 2.6, 2.6, INK), "translate(199 325) rotate(8)"))


def laptop():
    """Zugeklappter Laptop unter dem Fluegel, voller Aufkleber."""
    return g('<rect x="-52" y="-34" width="104" height="68" rx="7" fill="#aeb6c4" stroke="#33201c" stroke-width="5"/>' + line("M-44,-26 H40", "#dfe4ec", 4)
             + e(-26, 6, 14, 14, "#b51f33", 3) + bolt(-26, 6, 0.6, "#ffd84a")
             + f'<g transform="rotate(-8)"><rect x="-6" y="-14" width="48" height="19" rx="3" fill="#1d2a20" stroke="#33201c" stroke-width="3"/><text x="18" y="1" font-family="DejaVu Sans Mono" font-weight="bold" font-size="14" text-anchor="middle" fill="#7bd23e">0101</text></g>'
             + pixel_heart(18, 20, 2.6), "translate(106 418) rotate(-14)")


def owl_arm(up):
    """Fluegel fuer das Siegerpodest: hochgerissen (up) oder zum Klatschen vor dem Bauch; gezeichnet fuer die rechte Bildseite."""
    fan = lambda x, y, turn, k=1.0: "".join(g(p(f"M-9,4 C-15,{-n * 0.45:.0f} -13,{-n * 0.86:.0f} 0,{-n} C13,{-n * 0.86:.0f} 15,{-n * 0.45:.0f} 9,4Z", "url(#br)", 4.5), f"translate({x} {y}) rotate({w + turn}) scale({k})") for w, n in ((52, 54), (28, 66), (2, 70), (-24, 62)))
    if up:
        s = fan(344, 254, 14) + p("M276,350 C304,340 320,300 326,262 C326,240 362,238 364,262 C362,310 336,350 304,368Z", "url(#br)")
        s += p("M322,290 l38,8 -3,10 -38,-9Z", "#e4485a", 3.5) + p("M318,303 l38,9 -4,9 -37,-10Z", "#ffd84a", 3.5)
        return s + p("M258,306 C282,300 308,308 330,326 L306,364 C294,356 282,352 270,356Z", "url(#ve)")
    s = p("M288,330 C304,360 296,392 262,404 L226,398 L236,372 C258,372 266,356 262,334Z", "url(#br)") + fan(234, 386, -36, 0.86)
    return s + p("M258,306 C290,310 310,336 310,362 Q290,378 262,370 C254,352 254,330 258,306Z", "url(#ve)")


def owl_front(full):
    s = p("M150,460 l-16,20 h36 l6,-18 M250,460 l16,20 h-36 l-6,-18", "url(#bk)") if full else ""
    s += p(BODY, "url(#br)") if full else f'<rect y="280" width="400" height="200" fill="{BRN}"/>'
    s += chevrons([(456, (-60, -36, -12, 12, 36, 60))], BRN2)
    s += p(TEE, "url(#ve)") if full else f'<rect y="280" width="400" height="166" fill="{SHIRT}"/>'
    s += owl_print() + body_shade(full, "#08060c", 0.35, 0.5) + usb_stick()
    if full:
        s += ("" if full in POSES else laptop() + owl_wing()) + owl_tuft() + mirror(owl_tuft())
    s += p(HEAD, "url(#br)") if full else f'<rect width="400" height="302" fill="{BRN}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", chevrons([(108, (-42, -21, 0, 21, 42)), (126, (-31, -10, 10, 31)), (142, (0,))], BRN2)
              + chevrons([(180, (-112, 112)), (206, (-116, 116)), (232, (-112, 112))], BRN2))
    s += head_shade(full, "#120a14", 0.3) + owl_disc() + owl_eyes()
    if full:
        s += p("M182,226 Q200,214 218,226 Q214,256 200,272 Q186,256 182,226Z", "url(#bk)") + line("M190,248 Q200,256 212,246", "#9c5510", 3.5)
        if full in POSES:
            a = owl_arm(full.startswith("win"))
            k = 14 if full == "clap_b" else 0                      # beim Klatschen gehen die Fluegel auseinander
            s += g(a, f"translate({k} 0)") + g(mirror(a), f"translate({-k} 0)")
        else:
            s += g(owl_wing(True), "translate(14 12)")
    return s


def owl_rear(full):
    s = p("M168,462 l8,18 h14 l4,-16 M206,464 l4,16 h14 l8,-18", BRN2) if full else ""
    s += p(BODY, "url(#br)") if full else f'<rect y="280" width="400" height="200" fill="{BRN}"/>'
    s += chevrons([(456, (-60, -36, -12, 12, 36, 60))], BRN2)
    s += p(TEE, "url(#ve)") if full else f'<rect y="280" width="400" height="166" fill="{SHIRT}"/>'
    s += body_shade(full, "#08060c", 0.35, 0.5)
    # Tourdaten auf dem Ruecken
    t = lambda y, txt, size, col: f'<text x="200" y="{y}" font-family="DejaVu Sans" font-weight="bold" font-size="{size}" text-anchor="middle" fill="{col}">{txt}</text>'
    s += t(344, "WALD-TOUR", 14.5, "#ff5a6a") + t(363, "0: Eiche", 13.5, "#f4efe2") + t(380, "1: Buche", 13.5, "#f4efe2") + t(397, "2: Kirchturm", 13.5, "#f4efe2")
    s += "".join(f'<text x="200" y="{y}" font-family="DejaVu Sans Mono" font-weight="bold" font-size="12" text-anchor="middle" fill="#7bd23e">{x}</text>' for y, x in ((416, "while (wach)"), (430, "rocken();")))
    if full:
        t = p("M96,150 C84,112 84,64 66,22 C104,38 144,68 160,112 Z", "url(#br)") + p("M66,22 C84,30 102,42 118,56 l-10,2 -4,12 -10,-4 -8,12 C84,58 76,42 66,22Z", "#2a1d18", 0)
        s += owl_wing() + mirror(owl_wing()) + t + mirror(t)
    s += p(HEAD, "url(#br)") if full else f'<rect width="400" height="302" fill="{BRN}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", chevrons([(y, tuple(x + (13 if i % 2 else 0) for x in range(-117, 118, 26))) for i, y in enumerate(range(118, 290, 26))], BRN2))
    return s + head_shade(full, "#120a14", 0.3)


# ================================================================ Spielsachen, die mehrere Figuren tragen

def die(x, y, r, rot, n, col="#fffdf6", dot="#d23b4a"):
    pos = {5: ((-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)), 6: ((-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)), 3: ((-1, -1), (0, 0), (1, 1))}[n]
    return g(f'<rect x="{-r}" y="{-r}" width="{2 * r}" height="{2 * r}" rx="{r * 0.32}" fill="{col}" stroke="{INK}" stroke-width="4"/>' + "".join(e(a * r * 0.5, b * r * 0.5, r * 0.17, r * 0.17, dot) for a, b in pos), f"translate({x} {y}) rotate({rot})")


def meeple(x, y, k, col, rot=0):
    return g(p("M-7,-7 L-22,-1 Q-26,5 -20,8 L-10,7 L-16,22 L-4,22 L0,13 L4,22 L16,22 L10,7 L20,8 Q26,5 22,-1 L7,-7Z", col, 4) + e(0, -14, 9.5, 9.5, col, 4) + p("M-5,-6 h10 v5 h-10Z", col, 0), f"translate({x} {y}) rotate({rot}) scale({k})")


def pixel_heart(x, y, q, col="#ff5f7a", hi="#ffc0c9"):
    rows = ("0110110", "1111111", "1111111", "0111110", "0011100", "0001000")
    return "".join(f'<rect x="{x + (c - 3.5) * q}" y="{y + (r - 3) * q}" width="{q + 0.5}" height="{q + 0.5}" fill="{hi if (r, c) == (1, 1) else col}"/>' for r, row in enumerate(rows) for c, v in enumerate(row) if v == "1")


def gamepad(fill="#e6e9f0"):
    s = p("M-46,-16 C-34,-24 -20,-18 0,-18 C20,-18 34,-24 46,-16 C58,0 62,30 50,34 C38,36 32,18 20,16 H-20 C-32,18 -38,36 -50,34 C-62,30 -58,0 -46,-16Z", fill)
    s += line("M-28,-9 v14 M-35,-2 h14", "#333a48", 6) + e(22, -2, 4.5, 4.5, "#f2b632") + e(34, -2, 4.5, 4.5, "#e4485a") + e(28, -9, 4.5, 4.5, "#4a9ee8") + e(28, 5, 4.5, 4.5, "#56b84e") + e(0, -6, 4, 4, "#25b0a6")
    return s


# ================================================================ Frettchen: gross, schlank, hat ueber Wasserturbinen und Simulation promoviert, Rennfan und zu allen lieb

CRM = "#f3e2c4"
SIM = ("#2f55c8", "#2fb4e6", "#5cc85c", "#f6d23e", "#ef4a45")          # Farben einer Stroemungsrechnung: wenig Druck bis viel Druck
WATER = ("#1c4a9c", "#f4fbff", "#2f86d6", "#f4fbff", "#1c4a9c")          # Wasserblau mit weissen Stromlinien fuer Schal, Pulli und Helm
FER_HF = (200, 46, 236, 99, 160)                       # schmaler, hoher Kopf
FER_HEAD = head_path(hf=FER_HF)
FER_DEFS = (grad("cf", (0, "#fffaf0"), (0.55, "#f3e0c0"), (1, "#cda87c")) + grad("mk", (0, "#946446"), (0.7, "#6b4630"), (1, "#4c2f20")) + grad("te", (0, "#3cc4b8"), (0.6, "#1fa59b"), (1, "#137a75"))
            + lin("hm", (0, "#2fc4b6"), (0.6, "#17998f"), (1, "#0f6f69")) + lin("vi", (0, "#6fd0ff"), (0.35, "#2c4a78"), (1, "#161d33")) + lin("mx", *((i / 4, c) for i, c in enumerate(SIM))) + lin("bz", (0, "#f7c764"), (0.6, "#d8923a"), (1, "#9c5a22"))
            + lin("co", (0, "#ffffff"), (1, "#dfe5ef")) + lin("bo", (0, "#3b4254"), (1, "#1d2130")) + lin("rd", (0, "#f4535f"), (1, "#c42a3a")))
FER_BODY = "M160,222 C136,240 126,290 128,340 C129,390 134,440 142,471 L258,471 C266,440 271,390 272,340 C274,290 264,240 240,222 Z"
TEAL, SUN = "#1fa59b", "#f6b92e"


def fx(x):
    return 200 + (x - 200) * 0.80


def fy(y):
    return FER_HF[1] + (y - 90) * (FER_HF[2] - FER_HF[1]) / 210


def fer_face(mask=0.94):
    s = g(p("M86,196 C96,150 150,142 172,164 C184,176 190,186 200,188 C210,186 216,176 228,164 C250,142 304,150 314,196 C316,226 292,240 262,238 C236,236 220,220 200,220 C180,220 164,236 138,238 C108,240 84,226 86,196Z", "url(#mk)", 0), f"translate(200 0) scale({mask} 1) translate(-200 0)")
    s += e(156, 158, 17, 9, "#fffaf0", 0, -14) + e(244, 158, 17, 9, "#fffaf0", 0, 14)
    s += blush(118, 254, 24, 14) + blush(282, 254, 24, 14)
    for x in (148, 252):
        s += e(x, 202, 25, 28, "#fff", 4) + e(x, 204, 22, 25, "#2a1712") + e(x, 216, 15, 11, "#8a4f30") + e(x - 8, 193, 8.5, 9, "#fff") + e(x + 8, 209, 4.5, 4.5, "#fff") + star(x + 9, 193, 4.5, "#ffe9a0", 4, 0.35)
    s += e(200, 252, 42, 32, "#fffdf6") + p("M186,232 Q200,225 214,232 Q212,245 200,248 Q188,245 186,232Z", "#ff8f96", 3.5) + e(195, 233, 4, 2.4, "#ffd9da")
    s += p("M182,262 Q200,272 218,262 Q214,284 200,284 Q186,284 182,262Z", "#8a2530", 3.5) + e(200, 280, 9, 4.5, "#ff8a8f") + line("M200,248 V256 Q190,268 172,258 M200,256 Q210,268 228,258", INK, 4.5)
    s += p("M184,264 l4,8 4,-6Z M208,266 l4,6 4,-8Z", "#fff", 2)
    return s


def fer_ear():
    return p("M112,96 C90,74 92,42 116,36 C140,32 156,50 158,76Z", "url(#mk)") + p("M119,86 C105,70 107,52 120,49 C134,48 144,60 147,72Z", "#ffc9bd", 3, "#a5644e") + line("M98,62 C99,48 106,41 116,38 C127,35 138,38 146,46", "#fff6e6", 5.5)


def check(x, y, nx, ny, q):
    """Zielflaggenmuster."""
    return f'<rect x="{x}" y="{y}" width="{nx * q}" height="{ny * q}" fill="#fff"/>' + "".join(f'<rect x="{x + i * q}" y="{y + j * q}" width="{q}" height="{q}" fill="#22242e"/>' for i in range(nx) for j in range(ny) if (i + j) % 2 == 0)


def race_car(x, y, k, rot=0):
    """Kleiner Formelwagen von der Seite."""
    s = p("M-46,-4 h-8 v-20 h14 v6 h-6 v8Z", "#fff", 3.5) + p("M-46,8 L-44,-6 L-22,-10 L-12,-20 L2,-20 L10,-8 L50,2 L56,10Z", "url(#rd)", 4) + p("M44,8 h20 v6 h-20Z", "#fff", 3) + e(-4, -17, 7, 7, SUN, 3)
    for w in (-28, 32):
        s += e(w, 10, 13, 13, "#23262f", 3.5) + e(w, 10, 5, 5, "#c9cfdb")
    return g(s, f"translate({x} {y}) rotate({rot}) scale({k})")




def runner(x, y, k, stick=True, rot=0):
    """Laufrad einer Wasserturbine aus Bronze, im Kranz aus Stahl."""
    s = line("M0,0 V80", INK, 18) + line("M0,0 V80", "#aeb9ca", 11) + line("M-2,40 V80", "#eef2f8", 3) if stick else ""
    s += e(0, 0, 44, 44, "#1c3550", 4.5) + e(0, 0, 41, 41, "none", 7, ink="#dfe6f0") + e(0, 0, 36.5, 36.5, "none", 2.5)
    s += "".join(g(p("M2,-8 C-6,-20 -2,-32 10,-36 C20,-34 24,-28 25,-25 C16,-24 9,-16 9,-5Z", "url(#bz)", 3.5) + line("M4,-12 C0,-22 4,-30 12,-33", "#ffe7ae", 2.5), f"rotate({i * 360 / 7 + rot:.1f})") for i in range(7))
    return g(s + e(0, 0, 13, 13, "#cfd7e4", 4) + e(0, 0, 6, 6, "#7f8ca3", 2.5) + e(-5, -6, 3.5, 3, "#fff"), f"translate({x} {y}) scale({k})")


def drops(pts):
    """Wassertropfen, die vom Laufrad wegfliegen."""
    return "".join(g(p("M0,-8 C5,-1 6,3 0,7 C-6,3 -5,-1 0,-8Z", "#8fe0ff", 3), f"translate({x} {y}) rotate({r}) scale({k})") for x, y, r, k in pts)


def bands(d, step, w, cols=WATER, cap="butt"):
    """Gleichmaessige Farbbaender nebeneinander entlang einer Linie."""
    k = len(cols)
    s = "".join(g(line(d, INK, w + 9), f"translate(0 {(i - (k - 1) / 2) * step:.1f})") for i in (0, k - 1))
    return s + "".join(g(line(d, c, w).replace('stroke-linecap="round"', f'stroke-linecap="{cap}"'), f"translate(0 {(i - (k - 1) / 2) * step:.1f})") for i, c in enumerate(cols))


def mixing_plane(x, y, k):
    """Seine Doktorarbeit: links die wirre Stroemung hinter dem Leitrad, rechts hinter der Mixing Plane sauber gemittelt."""
    wild = ("M-62,-34 C-50,-50 -46,-22 -34,-38 C-26,-48 -18,-26 0,-36", "M-62,-18 C-48,-4 -44,-30 -30,-16 C-22,-8 -14,-26 0,-14", "M-62,0 C-52,-14 -40,14 -30,-2 C-20,-14 -12,10 0,0",
            "M-62,16 C-50,32 -42,4 -30,18 C-20,30 -12,8 0,20", "M-62,34 C-50,20 -44,46 -30,32 C-20,22 -12,42 0,32", "M-40,-44 C-30,-28 -22,-50 -8,-42 M-46,42 C-34,50 -24,36 -8,44")
    s = '<rect x="-64" y="-50" width="128" height="100" rx="7" fill="#22365a"/>'
    s += "".join(line(q, c, 5.5) for q, c in zip(wild, (SIM[4], SIM[1], SIM[3], SIM[2], SIM[4], SIM[1])))
    s += '<rect x="2" y="-50" width="62" height="100" fill="url(#mx)"/>'
    for yy in (-32, 0, 32):
        s += g(p("M-52,-9 C-40,-13 -26,-5 -18,9 C-32,7 -46,3 -52,-9Z", "#fff", 3.5), f"translate(0 {yy})") + g(p("M22,9 C30,-7 42,-12 54,-9 C50,3 36,9 22,9Z", "#fff", 3.5), f"translate(0 {yy})")
    s += line("M1,-50 V50", "#22242e", 7) + line("M1,-46 V48", "#fff", 3.5, 'stroke-dasharray="7 7"')
    return g(s + '<rect x="-64" y="-50" width="128" height="100" rx="7" fill="none" stroke="#33201c" stroke-width="4.5"/>', f"translate({x} {y}) scale({k})")


def tuft():
    """Haarbueschel, immer im Gegenwind."""
    return p("M170,58 C164,32 184,12 212,14 C236,14 250,4 274,8 C268,22 256,28 244,30 C256,32 266,30 276,28 C268,46 250,56 228,60 Q200,64 170,58Z", "#b98c62", 4.5) + line("M188,48 C192,32 212,26 232,24 M210,50 C220,42 234,42 246,40", "#e2c096", 3.5)


def pencil():
    """Bleistift hinterm Ohr."""
    return g(p("M-5,-34 h10 v52 l-5,13 l-5,-13Z", SUN, 3.5) + p("M-5,-34 h10 v-9 q-5,-5 -10,0Z", "#ff8f96", 3) + p("M-5,18 h10 l-5,13Z", "#f7e3c0", 2.5) + e(0, 28, 1.8, 2.6, INK), "translate(292 82) rotate(38)")


def helmet(full, back=False):
    """Rennhelm mit offenem Visier: das Gesicht bleibt frei, die Ohren schauen durch die Ohrloecher."""
    out = head_path(9, hf=FER_HF) if full else "M0,0H400V238H0Z"
    s = p(out, "url(#hm)", 0) if full else '<rect width="400" height="238" fill="#1fa99e"/>'
    # Wasserbaender stroemen vom Visier nach hinten
    if back:
        art = "".join(line(f"M80,{74 + i * 15} C130,{44 + i * 15} 160,{72 + i * 20} 200,{72 + i * 20} C240,{72 + i * 20} 270,{44 + i * 15} 320,{74 + i * 15}", c, 14) for i, c in enumerate(WATER))
        art += runner(200, 128, 1.12, False) + p("M80,212 Q200,240 320,212 V260 H80Z", "#f7f4ea", 0) + line("M80,212 Q200,240 320,212", INK, 4)
        art += "".join(p(f"M{x},224 l14,3 v9 l-14,-3Z", "#22242e", 0) for x in (150, 172)) + "".join(p(f"M{400 - x},224 l-14,3 v9 l14,-3Z", "#22242e", 0) for x in (150, 172))
    else:
        side = "".join(line(f"M84,{128 + i * 15} C108,{128 + i * 14} 118,{136 + i * 11} 150,{150 + i * 9}", c, 14) for i, c in enumerate(WATER))
        art = side + mirror(side) + p("M80,206 Q200,236 320,206 V280 H80Z", "#f7f4ea", 0)
    s += clip("hl", out, art + shade("M80,190 Q100,246 200,250 Q300,246 320,190 L330,280 L70,280Z", "#052a2c", 0.30))
    return s + (p(out, "none") if full else "")


FACE_HOLE = "M116,150 C116,112 150,104 200,104 C250,104 284,112 284,150 C284,186 268,214 200,217 C132,214 116,186 116,150Z"


def visor():
    """Das hochgeklappte Visier. Im Turbo klappt es zu."""
    s = p("M102,116 C100,62 146,44 200,44 C254,44 300,62 298,116 C276,94 240,88 200,88 C160,88 124,94 102,116Z", "url(#vi)", 5)
    s += line("M124,84 C140,62 168,55 194,54", "#d8f3ff", 6) + line("M214,55 C222,56 228,57 234,59", "#d8f3ff", 6)
    piv = e(103, 122, 11, 11, SUN, 4.5) + line("M98,122 h10", INK, 3)
    return s + piv + mirror(piv)


def chin_bar():
    s = line("M122,190 C136,222 170,228 200,228 C230,228 264,222 278,190", INK, 3)
    return s + "".join(p(f"M{x},226 h14 l-3,9 h-8Z", "#22242e", 0) for x in (164, 193, 222))


def finish_flag(x, y, k):
    """Zielflagge, flattert im Gegenwind nach hinten."""
    d = "M2,-46 C22,-60 38,-34 66,-48 L70,-4 C44,10 26,-16 2,-2Z"
    s = line("M0,-52 V64", INK, 11) + line("M0,-52 V64", "#f7f3e6", 5) + p(d, "#fff") + clip("ff", d, g(check(-4, -64, 8, 8, 11), "rotate(-4)")) + p(d, "none")
    return g(s + e(0, -54, 6, 6, SUN, 3.5), f"translate({x} {y}) scale({k})")


def overall(full):
    """Rennoverall mit Seitenstreifen und Paspeln."""
    s = p(FER_BODY, "url(#te)") if full else f'<rect y="210" width="400" height="270" fill="{TEAL}"/>'
    side = p("M126,250 C134,300 136,400 146,480 L110,480 V250Z", "#f7f4ea", 0) + line("M127,250 C137,300 139,400 149,480", SUN, 5)
    inner = side + mirror(side) + shade("M126,250 C128,400 132,470 142,476 L156,476 C146,420 142,320 146,250Z", "#042c30", 0.35) + shade("M274,250 C272,400 268,470 258,476 L240,476 C252,420 256,320 252,250Z", "#042c30", 0.45)
    s += clip("ov", FER_BODY if full else "M0,210H400V480H0Z", inner + shade("M130,214 Q200,276 270,214 L270,236 Q200,300 130,236Z", "#042c30", 0.5))
    return s


def lab_coat(full, rear=False):
    """Offener Laborkittel. Hinten die Mixing Plane, vorn ein Pulli mit umstroemter Turbinenschaufel."""
    out = FER_BODY if full else "M0,210H400V480H0Z"
    s = p(FER_BODY, "url(#co)") if full else '<rect y="210" width="400" height="270" fill="#f4f6fa"/>'
    if rear:
        inner = line("M200,392 V480", "#b9c2d2", 4) + p("M150,412 H250 V430 H150Z", "#e3e8f0", 3.5, "#93a0b6") + e(162, 421, 4, 4, "#93a0b6") + e(238, 421, 4, 4, "#93a0b6")
        inner += (mixing_plane(200, 338, 0.76) if full else mixing_plane(200, 325, 0.70)) + f'<text x="200" y="{292 if full else 286}" font-family="DejaVu Sans" font-weight="bold" font-size="{11 if full else 11.5}" text-anchor="middle" fill="#22365a">MIXING PLANE</text>'
    else:
        inner = p("M168,216 L158,480 H242 L232,216Z", "#1fa59b", 4.5) + p("M158,424 L157,480 H243 L242,424Z", "#3b4254", 4) + line("M200,426 V480", INK, 4)
        inner += p("M168,216 L152,250 L166,262 L158,300 L164,340Z M232,216 L248,250 L234,262 L242,300 L236,340Z", "#fff", 4)
        inner += "".join(e(149, y, 4, 4, "#93a0b6") for y in (352, 384, 416))
    shad = shade("M126,250 C128,400 132,470 142,476 L154,476 C146,420 140,320 144,250Z", "#4a5878", 0.30) + shade("M274,250 C272,400 268,470 258,476 L244,476 C254,420 258,320 254,250Z", "#4a5878", 0.36) + shade("M130,214 Q200,276 270,214 L270,232 Q200,292 130,232Z", "#26304a", 0.40)
    return s + clip("ov", out, inner + shad)


def coat_tail():
    """Der Kittelschoss weht zur Seite."""
    return p("M254,372 C284,392 306,424 350,414 C346,430 338,436 328,440 C338,444 344,444 350,444 C326,468 284,474 252,468Z", "url(#co)") + line("M272,406 C290,428 306,438 326,440 M266,436 C280,450 294,456 308,456", "#aab5c8", 4)


def water_scarf(back=False):
    """Schal in Wasserblau mit weissen Stromlinien, das Ende weht im Gegenwind."""
    fly = "M246,250 C276,262 296,226 326,240 C346,250 360,236 378,232"
    fringe = "".join(line(f"M379,{220 + i * 6:.1f} l11,{-3 + i % 2 * 3}", c, 4) for i, c in enumerate(WATER))
    s = fringe + bands(fly, 6, 6.6) + p("M378,212 L380,252", "none", 4.5)
    return s + bands("M136,232 Q200,272 264,232", 6, 6.6)


def print_blade(x, y, k):
    """Umstroemte Turbinenschaufel, die Baender zeigen den Druck."""
    s = "".join(line(f"M-46,{-22 + i * 11} C-26,{-22 + i * 11} -18,{-34 + i * 16} 4,{-32 + i * 14.5} C22,{-30 + i * 13} 32,{-16 + i * 9} 48,{-14 + i * 8}", c, 8) for i, c in enumerate(WATER))
    return g(s + p("M-26,-4 C-24,-16 -4,-16 10,-6 C22,2 28,10 32,18 C16,12 2,8 -12,8 C-22,8 -28,4 -26,-4Z", "#fff", 4), f"translate({x} {y}) scale({k})")


def fer_sleeve(f1=False):
    fill = "url(#te)" if f1 else "url(#co)"
    s = p("M146,240 C118,250 104,290 100,330 C98,352 116,362 130,354 C142,334 150,300 154,276Z", fill)
    if f1:
        s += line("M126,254 C112,284 108,314 107,338", "#f7f4ea", 6)
    return s + p("M98,334 C104,350 120,358 134,350 L132,364 C118,372 102,364 95,348Z", SUN if f1 else TEAL, 4)


def fer_arm(up, f1=False):
    fill, cuff = ("url(#te)", SUN) if f1 else ("url(#co)", TEAL)
    if up:
        s = p("M250,268 C276,262 288,226 292,176 L324,180 C326,240 306,292 268,312Z", fill) + p("M288,186 l38,5 -2,13 -38,-6Z", cuff, 4)
        if f1:
            s += line("M306,204 C304,236 292,266 270,286", "#f7f4ea", 6)
        return s + e(308, 164, 23, 25, "url(#mk)", 5) + e(308, 170, 9, 8, "#ffb2aa") + e(297, 154, 4, 5, "#ffb2aa") + e(308, 149, 4, 5, "#ffb2aa") + e(319, 154, 4, 5, "#ffb2aa")
    s = p("M250,244 C286,256 304,294 292,326 C278,346 254,350 232,342 L236,314 C254,318 260,304 246,282Z", fill) + p("M230,310 l14,3 -3,32 -15,-3Z", cuff, 4)
    return s + e(216, 326, 22, 21, "url(#mk)", 5) + line("M208,320 v11 M217,318 v12", "#2e1a12", 3.5)


def fer_front(full, f1=False):
    s = ""
    if full:
        s += e(170, 473, 30, 15, "url(#bo)", 5) + e(230, 473, 30, 15, "url(#bo)", 5)
        s += p("M262,440 C318,452 356,404 354,340 C352,306 332,292 318,298 C314,326 318,350 298,370 C278,390 256,404 262,440Z", "url(#cf)")
        s += p("M354,340 C352,306 332,292 318,298 C315,316 317,334 310,348 C320,346 324,354 322,362 C334,356 348,354 354,340Z", "url(#mk)", 4.5)
    if f1:
        s += overall(full)
        s += line("M200,250 V424", "#0f6561", 6) + line("M200,250 V424", "#d5f5ef", 2.5, 'stroke-dasharray="4 5"')
        s += p("M154,286 H246 V334 H154Z", "#fff", 4) + "".join(f'<text x="200" y="{y}" font-family="DejaVu Sans" font-weight="bold" font-size="{z}" text-anchor="middle" fill="{c}">{t}</text>' for y, z, c, t in ((306, 10.5, "#22365a", "MIXING PLANE"), (326, 16, "#c42a3a", "RACING")))
        s += clip("blt", FER_BODY if full else "M0,210H400V480H0Z", g(check(100, 0, 16, 2, 13), "translate(0 382)") + line("M100,382 H300 M100,408 H300", INK, 4)) + p("M194,474 L200,424 L206,474Z", "#0b3f3d", 3)
        s += p("M184,378 h32 v34 h-32Z", SUN, 4.5) + race_car(201, 397, 0.24)
    else:
        s += (coat_tail() if full and full != "ears" and full not in POSES else "") + lab_coat(full) + print_blade(200, 366, 0.74)
    if full:
        if full not in POSES:
            sl = fer_sleeve(f1)
            s += sl + mirror(sl)
        s += ("" if f1 else water_scarf()) + ("" if f1 else fer_ear() + mirror(fer_ear()))
        if not f1:
            s += pencil() if full != "ears" else ""
    s += p(FER_HEAD, "url(#cf)") if full else f'<rect width="400" height="238" fill="{CRM}"/>'
    k = (FER_HF[2] - FER_HF[1]) / 210
    face = p("M120,60 H280 L262,132 Q246,112 232,138 Q216,112 200,142 Q184,112 168,138 Q154,112 138,132Z", "#b98c62", 0, extra='opacity="0.75"') + fer_face(0.94 if full else 0.86) + shade("M70,250 Q90,312 200,316 Q310,312 330,250 L340,330 L60,330Z", "#6b3b14", 0.28)
    s += clip("hd", FER_HEAD if full else "M0,0H400V240H0Z", g(face, f"translate(40 {FER_HF[1] - 90 * k:.2f}) scale(0.80 {k:.4f})"))
    if f1:
        # der Helm liegt ueber dem Kopf, das Gesicht schaut durch die Oeffnung
        s += fer_ear() + mirror(fer_ear()) if full else ""
        s += f'<mask id="hm2"><rect width="400" height="480" fill="#fff"/><path d="{FACE_HOLE}" fill="#000"/></mask><g mask="url(#hm2)">{helmet(full)}</g>' + p(FACE_HOLE, "none", 7)
        s += chin_bar()
        if full and full != "ears":
            s += visor()
    if full and not f1:
        # Schnurrhaare: links an die Wange gedrueckt, rechts lang im Wind
        s += line("M132,174 Q112,164 100,170 M130,186 Q110,180 97,188 M134,197 Q114,198 104,207", "#fffaf0", 3) + line("M268,174 C286,166 300,176 322,166 M270,186 C290,180 304,192 328,182 M266,197 C286,196 298,206 320,198", "#fffaf0", 3)
        if full != "ears":
            s += tuft()
    if full:
        if full in POSES:
            a = fer_arm(full.startswith("win"), f1)
            q = 14 if full == "clap_b" else 0
            s += g(a, f"translate({q} 0)") + g(mirror(a), f"translate({-q} 0)")
        elif f1:
            s += finish_flag(88, 304, 0.92) + paw(110, 366, "url(#mk)", "#2e1a12", 22) + race_car(306, 334, 0.98, -8) + mirror(paw(110, 370, "url(#mk)", "#2e1a12", 22))
        else:
            # Laufrad in der einen, Rennwagen in der anderen Pfote, der Kittel weht
            s += line("M6,250 q14,-10 26,0 t24,0 M2,272 q12,-9 24,0 t20,0 M12,294 q10,-8 20,0", "#eafffb", 5) + drops(((62, 236, -50, 1.0), (44, 318, -110, 0.85), (142, 238, 40, 0.8)))
            s += runner(98, 284, 1.02) + paw(108, 368, "url(#mk)", "#2e1a12", 22)
            s += race_car(306, 334, 0.98, -8) + mirror(paw(110, 370, "url(#mk)", "#2e1a12", 22))
    return s


def fer_rear(full, f1=False):
    s = e(170, 473, 30, 15, "url(#bo)", 5) + e(230, 473, 30, 15, "url(#bo)", 5) if full else ""
    t = lambda y, txt, size, col, f="DejaVu Sans": f'<text x="200" y="{y}" font-family="{f}" font-weight="bold" font-size="{size}" text-anchor="middle" fill="{col}">{txt}</text>'
    if f1:
        s += overall(full) + (t(348, "27", 62, "#fff") if full else t(306, "27", 46, "#fff")) + g(p("M154,268 H246 V290 H154Z", "#fff", 4) + t(283.5, "MIXING PLANE", 11, "#22365a"), f"translate(0 {0 if full else 48})")
        s += clip("blt", FER_BODY if full else "M0,210H400V480H0Z", g(check(100, 0, 16, 2, 13), "translate(0 382)") + line("M100,382 H300 M100,408 H300", INK, 4))
    else:
        s += (coat_tail() if full and full != "ears" and full not in POSES else "") + lab_coat(full, True)
    if full:
        s += fer_sleeve(f1) + mirror(fer_sleeve(f1)) + e(108, 368, 18, 17, "url(#mk)", 5) + e(292, 368, 18, 17, "url(#mk)", 5)
        s += p("M216,440 C252,478 336,466 360,396 C372,360 360,336 346,334 C334,354 324,364 298,374 C262,386 214,402 216,440Z", "url(#cf)")
        s += p("M360,396 C372,360 360,336 346,334 C337,349 329,358 316,365 C328,368 330,378 324,386 C338,384 350,388 360,396Z", "url(#mk)", 4.5)
        ear = p("M112,96 C90,74 92,42 116,36 C140,32 156,50 158,76Z", "url(#mk)") + line("M98,62 C99,48 106,41 116,38 C127,35 138,38 146,46", "#fff6e6", 5.5)
        s += ("" if f1 else water_scarf(True) + ear + mirror(ear))
        if not f1 and full != "ears":
            s += mirror(pencil())
    s += p(FER_HEAD, "url(#cf)") if full else f'<rect width="400" height="238" fill="{CRM}"/>'
    k = (FER_HF[2] - FER_HF[1]) / 210
    s += clip("hd", FER_HEAD if full else "M0,0H400V240H0Z", g(p("M110,60 H290 L276,150 L262,136 L250,196 L234,172 L222,236 L200,200 L180,238 L166,174 L150,198 L138,138 L124,152Z", "#b98c62", 0, extra='opacity="0.8"') + shade("M70,250 Q90,312 200,316 Q310,312 330,250 L340,330 L60,330Z", "#6b3b14", 0.28), f"translate(40 {FER_HF[1] - 90 * k:.2f}) scale(0.80 {k:.4f})"))
    if f1:
        return s + (ear + mirror(ear) if full else "") + helmet(full, True)
    return s + (tuft() if full and full != "ears" else "")


def f1_front(full):
    return fer_front(full, True)


def f1_rear(full):
    return fer_rear(full, True)


# ================================================================ Einhorn: Kinderpaedagogin, spielt und zockt gern, mit Krachkauz verheiratet und behaelt immer recht

UNI, UNI2 = "#fdf6fb", "#d8c8e6"
PINK, VIO, TUR = "#ff8fc0", "#a77be0", "#5fcfd6"
UNI_DEFS = (grad("un", (0, "#ffffff"), (0.6, UNI), (1, "#dccbe8")) + lin("ho", (0, "#fff0a8"), (0.5, "#ffcf4a"), (1, "#e79a22")) + lin("je", (0, "#5f8fd6"), (1, "#3c62ab"))
            + grad("sh", (0, "#ffe27c"), (0.7, "#ffcf4a"), (1, "#e2a02a")) + grad("mz", (0, "#ffe3ec"), (0.7, "#fbc6d8"), (1, "#e29dbb")) + lin("hf", (0, "#8a68b8"), (1, "#5d4289")))


def handprint(x, y, k, rot, col):
    """Kinderhand in Fingerfarbe."""
    s = e(0, 4, 8, 8, col) + "".join(e(a, b, 2.6, 5.5, col, rot=r) for a, b, r in ((-7, -6, -20), (-2.4, -9, -6), (2.8, -9, 6), (7.4, -6, 20), (-10.5, 3, -62)))
    return g(s, f"translate({x} {y}) rotate({rot}) scale({k})")


def uni_ear():
    return p("M100,142 C78,112 74,74 86,42 C112,54 136,84 142,112Z", "url(#un)") + p("M103,124 C90,104 87,82 91,64 C108,74 122,92 127,108Z", "#ffb9d0", 3, "#c77f9d")


def horn():
    """Horn, auf dem noch die Ringe vom letzten Ringwurfspiel haengen."""
    s = p("M176,118 L203,2 L228,118 Q202,130 176,118Z", "url(#ho)") + line("M181,104 Q206,108 223,92 M186,80 Q206,84 219,68 M191,56 Q206,60 214,46 M196,34 Q204,36 209,26", "#c47c14", 4)
    for y, w, c, c2 in ((92, 38, "#4a9ee8", "#8cc6f6"), (76, 33, "#f4535f", "#ff9aa2")):
        # vorn liegt der Ring ueber dem Horn
        s += line(f"M{203 - w},{y} C{203 - w},{y + 17} {203 + w},{y + 13} {203 + w},{y - 5}", INK, 16) + line(f"M{203 - w},{y} C{203 - w},{y + 17} {203 + w},{y + 13} {203 + w},{y - 5}", c, 9) + line(f"M{207 - w},{y + 3} Q{190},{y + 13} 204,{y + 11}", c2, 3)
    return s


def lock(d, col, sw=5):
    return p(d, col, sw)


def fringe(sw=5):
    """Pony, faellt zur Seite."""
    s = lock("M214,84 C258,78 304,104 318,152 C326,184 320,204 312,216 C306,186 290,160 262,146 C240,136 222,116 214,84Z", VIO, sw)
    s += lock("M206,84 C244,86 280,108 292,146 C264,146 226,136 206,84Z", PINK, sw)
    s += lock("M206,86 C178,80 128,92 104,138 C92,162 88,186 92,204 C106,176 128,160 158,148 C188,136 204,116 206,86Z", TUR, sw)
    s += lock("M208,86 C178,88 146,104 132,140 C166,142 202,130 208,86Z", PINK, sw)
    return s + line("M232,98 Q256,112 268,132 M180,100 Q160,112 150,128", "#ffc4de", 4) + line("M288,122 Q302,142 306,168", "#cdb0f2", 4) + line("M116,140 Q104,158 100,174", "#aeeef0", 4)


def uni_mane_side():
    """Lange Locke, die seitlich ueber die Schulter faellt."""
    return (lock("M304,170 C336,190 344,240 328,276 C318,300 330,318 346,326 C318,344 286,330 284,300 C282,270 304,240 296,206Z", VIO) + lock("M300,186 C320,212 322,246 308,276 C300,298 304,314 316,324 C294,328 276,312 278,288 C280,262 300,238 292,212Z", PINK)
            + line("M326,214 Q334,242 322,268", "#cdb0f2", 4))


def feather(x, y, rot, k=1.0):
    """Eine Feder von Krachkauz hinter dem Ohr."""
    return g(p("M0,0 C-14,-20 -12,-48 4,-66 C18,-46 16,-18 0,0Z", "#8d6748", 4) + line("M0,8 L3,-56", "#5f4230", 3.5) + line("M-7,-26 l8,7 M12,-34 l-9,9 M-6,-42 l8,8", "#bb9470", 3), f"translate({x} {y}) rotate({rot}) scale({k})")


def uni_face(full=True):
    s = blush(112, 242, 22, 14, "#ff86b0") + blush(288, 242, 22, 14, "#ff86b0")
    for x in (150, 250):
        s += eye(x, 200, 24, 29, "#8a5bd0", "#c9a4f6", 0)
        d = -1 if x < 200 else 1
        s += line(f"M{x - 25},{190} Q{x},{162} {x + 25},{190}", INK, 7) + line(f"M{x + d * 24},{186} l{d * 12},-9 M{x + d * 18},{177} l{d * 9},-11", INK, 5)
    s += p("M200,206 C222,208 232,224 248,240 C264,258 256,284 232,293 Q200,302 168,293 C144,284 136,258 152,240 C168,224 178,208 200,206Z", "url(#mz)", 0)
    s += shade("M150,268 Q200,306 250,268 L246,300 L154,300Z", "#c9628f", 0.28)
    if full:
        s += line("M146,252 C142,270 150,286 168,293 M254,252 C258,270 250,286 232,293", "#c77f9d", 4)
    s += e(174, 247, 4.5, 6, "#a85f82", 0, 22) + e(226, 247, 4.5, 6, "#a85f82", 0, -22)
    s += p("M174,264 Q200,274 230,260 Q226,284 204,285 Q182,285 174,264Z", "#8a2a4c", 4) + e(204, 281, 10, 4.5, "#ff8aa4") + line("M170,261 q2,4 5,4 M233,256 q0,4 -4,5", INK, 4.5)
    return s


def dungarees(full, rear=False):
    """Latzhose ueber gelbem Ringelshirt."""
    s = p(BODY, "url(#sh)") if full else '<rect y="280" width="400" height="200" fill="#ffcf4a"/>'
    top = "M146,346 L254,346 L262,394 C290,396 306,404 312,410 L312,480 L88,480 L88,410 C94,404 110,396 138,394Z"
    st = "M150,290 L162,350 L180,350 L168,290Z"
    if rear:
        top, st = "M168,372 L232,372 L262,398 C290,400 306,406 312,412 L312,480 L88,480 L88,412 C94,406 110,400 138,398Z", "M150,290 L212,376 L230,376 L170,290Z"
    inner = "".join(line(f"M80,{y} Q200,{y + 16} 320,{y}", "#fff6da", 8) for y in (306, 330, 354, 378))
    inner += p(st, "url(#je)", 4) + g(p(st, "url(#je)", 4), "translate(400 0) scale(-1 1)") + p(top, "url(#je)", 4.5)
    inner += handprint(118, 440, 1.25, -18, "#ff8fc0") + handprint(284, 432, 1.15, 16, "#8ee07c") + handprint(252 if not rear else 160, 456, 1.05, -8, "#ffe27c")
    s += clip("du", BODY if full else "M0,280H400V480H0Z", inner)
    return s + body_shade(full, "#16264e", 0.35, 0.42)


def plan(x, y, rot, k=1.0):
    """Krachkauz' neuester Plan: Toaster mit Raketenantrieb. Ihr Stempel sitzt schon drauf."""
    s = p("M-52,-40 L50,-44 L54,40 L-48,44Z", "#dcecff", 4.5) + line("M-46,-22 H46 M-46,-2 H46 M-46,18 H46 M-28,-38 V40 M-4,-38 V40 M20,-38 V40", "#b4d0f2", 2)
    s += p("M-24,-10 q0,-10 10,-10 h22 q10,0 10,10 v18 h-42Z", "#fff", 3.5, "#2f5fae") + line("M-14,-20 v-9 h20 v9 M12,-4 v6", "#2f5fae", 3.5) + p("M-22,8 l-6,16 8,-5 4,9 5,-9 5,9 4,-9 5,9 4,-9 8,5 -5,-16Z", "#ffb42e", 3, "#2f5fae")
    st = '<rect x="-39" y="-15" width="78" height="30" rx="5" fill="#fff" fill-opacity="0.72" stroke="#d8283c" stroke-width="4.5"/><text x="0" y="8.5" font-family="DejaVu Sans" font-weight="bold" font-size="23" text-anchor="middle" fill="#d8283c">NEIN</text>'
    return g(s + g(st, "translate(4 29) rotate(-9)") + pixel_heart(40, 33, 2.0), f"translate({x} {y}) rotate({rot}) scale({k})")


def hoof(x, y, rot=0, k=1.0):
    return g(p("M-21,-16 C-20,2 -27,14 -26,22 Q0,32 26,22 C27,14 20,2 21,-16Z", "url(#hf)", 5) + line("M-15,-8 Q-17,4 -20,12", "#b79be0", 4), f"translate({x} {y}) rotate({rot}) scale({k})")


def uni_sleeve():
    return (p("M122,312 C90,324 70,354 76,384 C82,404 106,412 126,402 C148,390 156,360 148,330Z", "url(#sh)") + line("M104,326 Q124,336 146,334 M86,346 Q112,362 146,356", "#fff6da", 7)
            + line("M78,382 C86,402 106,410 126,402", "#e2a02a", 5))


def uni_arm(up):
    if up:
        s = p("M270,330 C300,330 324,296 330,246 L364,250 C364,312 336,356 296,376Z", "url(#un)") + p("M270,330 C294,330 312,312 320,290 L352,306 C340,340 322,362 296,376Z", "url(#sh)")
        return s + hoof(348, 236, 184, 0.98)
    s = p("M278,312 C310,324 322,356 306,384 C292,404 262,408 236,400 L240,372 C262,374 268,356 256,334Z", "url(#sh)")
    return s + hoof(226, 386, 78, 0.86)


def uni_tail(rear=False):
    s = lock("M282,440 C330,452 372,420 376,366 C378,340 390,328 402,326 C388,310 356,312 346,338 C336,368 306,384 282,440Z", VIO)
    s += lock("M282,442 C322,446 356,412 360,368 C362,348 370,336 380,332 C364,324 346,330 340,348 C330,378 300,394 282,442Z", PINK) + lock("M280,442 C306,440 332,412 340,376 C324,392 294,404 280,442Z", TUR)
    return s


def uni_front(full):
    s = ""
    if full:
        s += hoof(160, 462, 0, 0.9) + hoof(240, 462, 0, 0.9) + g(uni_tail(), "translate(-22 0)")
        s += g(uni_mane_side(), "translate(2 0)") + mirror(lock("M300,186 C332,212 334,250 316,280 C300,300 290,290 288,270Z", TUR))
    s += dungarees(full)
    # Latztasche: Controller, Wuerfel und Wachsmaler
    s += g(p("M-6,-26 L0,-40 L6,-26 V8 H-6Z", "#f4535f", 3.5) + line("M-6,-24 h12", INK, 2.5), "translate(172 378) rotate(-10)") + g(p("M-6,-26 L0,-40 L6,-26 V8 H-6Z", "#63b84e", 3.5) + line("M-6,-24 h12", INK, 2.5), "translate(187 376) rotate(4)")
    s += die(219, 366, 13, 12, 5)
    s += p("M160,374 H240 L236,424 Q200,436 164,424Z", "#4a76c0", 4) + line("M166,382 H234", "#ffd76a", 3, 'stroke-dasharray="6 5"') + g(gamepad(), "translate(200 402) scale(0.56)")
    for x in (163, 237):
        s += e(x, 354, 6.5, 6.5, "#ffd24d", 3.5)
    if full:
        if full not in POSES:
            s += uni_sleeve() + mirror(uni_sleeve())
        s += uni_ear() + mirror(uni_ear())
        if full != "ears":
            s += feather(96, 128, -34, 0.95)
    s += p(HEAD, "url(#un)") if full else f'<rect width="400" height="302" fill="{UNI}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", shade("M70,236 Q90,308 200,310 Q310,308 330,236 L340,330 L60,330Z", "#7a4f9c", 0.30)) + uni_face(full)
    if not full:                                          # auf dem Modell laeuft die Maehne vom Pony bis zum Hinterkopf durch
        s += p("M340,60 V216 H312 C306,186 290,160 262,146 C240,136 222,116 212,84 V60Z", VIO, 0) + p("M60,60 V204 H92 C106,176 128,160 158,148 C188,136 204,116 212,84 V60Z", TUR, 0)
    s += fringe(5 if full else 0) + line("M124,166 Q142,152 166,162", "#6d4a86", 7) + line("M232,140 Q256,118 282,138", "#6d4a86", 7)      # eine Braue hoch: "Schatz. Nein."
    if full and full != "ears":
        s += horn()
    if full in POSES:
        a = uni_arm(full.startswith("win"))
        q = 16 if full == "clap_b" else 0
        s += g(a, f"translate({q} 0)") + g(mirror(a), f"translate({-q} 0)")
    elif full:
        s += plan(330, 372, 8, 1.12) + hoof(272, 408, 62, 0.82) + hoof(104, 404, 16, 0.9)
    return s


def uni_hair_back():
    s = p("M60,60 H340 V310 H60Z", VIO, 0)
    for d, c in (("M200,80 C150,96 118,150 124,210 C128,250 112,284 96,310 L60,310 V60Z", TUR), ("M200,80 C250,96 282,150 276,210 C272,250 288,284 304,310 L340,310 V60Z", TUR),
                 ("M200,84 C166,120 158,170 168,214 C176,252 160,290 150,312 L118,312 C134,270 130,240 128,206 C126,150 156,100 200,84Z", PINK), ("M200,84 C234,120 242,170 232,214 C224,252 240,290 250,312 L282,312 C266,270 270,240 272,206 C274,150 244,100 200,84Z", PINK)):
        s += p(d, c, 0)
    for d, c in (("M190,110 C176,150 178,190 186,226 M210,110 C224,150 222,190 214,226", "#cdb0f2"), ("M146,140 C138,176 146,212 146,250 M254,140 C262,176 254,212 254,250", "#ffc4de"), ("M106,150 C96,180 102,214 98,250 M294,150 C304,180 298,214 302,250", "#aeeef0")):
        s += line(d, c, 5)
    return s


def uni_rear(full):
    s = hoof(160, 462, 0, 0.9) + hoof(240, 462, 0, 0.9) if full else ""
    s += dungarees(full, True)
    # Kinderbild auf dem Ruecken: Eule, Einhorn, Herz
    k = p("M-36,-26 L34,-29 L37,25 L-34,28Z", "#fffdf6", 3.5) + p("M-8,-34 h18 v11 h-18Z", "#ffe27c", 2, "#c9a94a", 'opacity="0.9"')
    k += e(-18, -5, 8, 8, "#c39a72", 3) + line("M-24,-11 l-2,-6 M-12,-11 l2,-6 M-18,3 v8 l-5,9 M-18,11 l5,9 M-18,6 l-9,-3 M-18,6 l10,2", "#7a5236", 3)
    k += e(20, -5, 8, 8, "#fff", 3) + line("M20,-13 l2,-10", "#e79a22", 4) + line("M20,3 v8 l-5,9 M20,11 l5,9 M20,6 l-10,2 M20,6 l9,-4 M27,-9 q6,6 2,12", "#a46be0", 3) + pixel_heart(1, -8, 1.7)
    s += g(k, "translate(200 432) rotate(-4) scale(1.02)")
    if full:
        s += uni_sleeve() + mirror(uni_sleeve()) + hoof(104, 410, 10, 0.9) + mirror(hoof(104, 410, 10, 0.9))
        s += g(uni_tail(), "translate(-60 12)")
        ear = p("M100,142 C78,112 74,74 86,42 C112,54 136,84 142,112Z", "url(#un)")
        s += ear + mirror(ear) + (mirror(feather(96, 128, -34, 0.95)) + g(horn(), "translate(0 4)") if full != "ears" else "")
        s += lock("M124,280 C112,320 126,350 150,366 C156,344 172,340 186,362 C198,346 208,346 218,364 C228,342 246,344 254,360 C276,340 284,310 276,280Z", PINK) + line("M160,300 Q156,330 166,344 M200,300 V346 M240,300 Q246,328 236,344", "#e06aa2", 4)
    s += p(HEAD, VIO) if full else f'<rect width="400" height="302" fill="{VIO}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", uni_hair_back()) + (p(HEAD, "none") if full else "")
    return s + head_shade(full, "#3c1a5e", 0.28)


# schmale hohe Koepfe und Ruempfe, sonst gelten die Masse aus paint_kit
SHAPES = dict.fromkeys(("ferret", "ferret_skin"), dict(hf=FER_HF, tb=(200, 238, 466, 78), tf=(200, 238, 466, 62, 62, 999, 50)))
FIGURES = {
    "fox_skin2": (FOX_DEFS, fox_front, fox_rear), "baby_skin2": (DINO_DEFS, dino_front, dino_rear),
    "owl": (OWL_DEFS, owl_front, owl_rear), "unicorn": (UNI_DEFS, uni_front, uni_rear), "ferret": (FER_DEFS, fer_front, fer_rear), "ferret_skin": (FER_DEFS, f1_front, f1_rear),
}
