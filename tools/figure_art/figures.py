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


# ================================================================ Frettchen: lieb, verspielt, immer Wuerfel dabei

CRM, MASK = "#f3e2c4", "#6b4630"
FER_DEFS = (grad("cf", (0, "#fffaf0"), (0.55, "#f3e0c0"), (1, "#cda87c")) + grad("mk", (0, "#946446"), (0.7, "#6b4630"), (1, "#4c2f20")) + grad("te", (0, "#3cc4b8"), (0.6, "#25b0a6"), (1, "#17857f"))
            + lin("pd", (0, "#f7f8fb"), (1, "#c9cfdb")))


def die(x, y, r, rot, n, col="#fffdf6", dot="#d23b4a"):
    pos = {5: ((-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)), 6: ((-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)), 3: ((-1, -1), (0, 0), (1, 1))}[n]
    return g(f'<rect x="{-r}" y="{-r}" width="{2 * r}" height="{2 * r}" rx="{r * 0.32}" fill="{col}" stroke="{INK}" stroke-width="4"/>' + "".join(e(a * r * 0.5, b * r * 0.5, r * 0.17, r * 0.17, dot) for a, b in pos), f"translate({x} {y}) rotate({rot})")


def meeple(x, y, k, col, rot=0):
    return g(p("M-7,-7 L-22,-1 Q-26,5 -20,8 L-10,7 L-16,22 L-4,22 L0,13 L4,22 L16,22 L10,7 L20,8 Q26,5 22,-1 L7,-7Z", col, 4) + e(0, -14, 9.5, 9.5, col, 4) + p("M-5,-6 h10 v5 h-10Z", col, 0), f"translate({x} {y}) rotate({rot}) scale({k})")


def pixel_heart(x, y, q, col="#ff5f7a", hi="#ffc0c9"):
    rows = ("0110110", "1111111", "1111111", "0111110", "0011100", "0001000")
    return "".join(f'<rect x="{x + (c - 3.5) * q}" y="{y + (r - 3) * q}" width="{q + 0.5}" height="{q + 0.5}" fill="{hi if (r, c) == (1, 1) else col}"/>' for r, row in enumerate(rows) for c, v in enumerate(row) if v == "1")


def fer_ear():
    return p("M86,140 C62,118 62,82 88,74 C116,68 140,88 144,116Z", "url(#mk)") + p("M96,130 C80,114 80,94 94,90 C112,88 126,100 130,114Z", "#ffc9bd", 3, "#a5644e") + line("M70,102 C70,86 78,78 90,74 C104,70 118,74 128,84", "#fff6e6", 6)


def gamepad():
    s = p("M-46,-16 C-34,-24 -20,-18 0,-18 C20,-18 34,-24 46,-16 C58,0 62,30 50,34 C38,36 32,18 20,16 H-20 C-32,18 -38,36 -50,34 C-62,30 -58,0 -46,-16Z", "url(#pd)")
    s += line("M-28,-9 v14 M-35,-2 h14", "#333a48", 6) + e(22, -2, 4.5, 4.5, "#f2b632") + e(34, -2, 4.5, 4.5, "#e4485a") + e(28, -9, 4.5, 4.5, "#4a9ee8") + e(28, 5, 4.5, 4.5, "#56b84e") + e(0, -6, 4, 4, "#25b0a6")
    return s


def fer_face():
    s = g(p("M86,196 C96,150 150,142 172,164 C184,176 190,186 200,188 C210,186 216,176 228,164 C250,142 304,150 314,196 C316,226 292,240 262,238 C236,236 220,220 200,220 C180,220 164,236 138,238 C108,240 84,226 86,196Z", "url(#mk)", 0), "translate(200 0) scale(0.94 1) translate(-200 0)")
    s += e(156, 158, 17, 9, "#fffaf0", 0, -14) + e(244, 158, 17, 9, "#fffaf0", 0, 14)
    s += blush(118, 254, 24, 14) + blush(282, 254, 24, 14)
    for x in (148, 252):
        s += e(x, 202, 25, 28, "#fff", 4) + e(x, 204, 22, 25, "#2a1712") + e(x, 216, 15, 11, "#8a4f30") + e(x - 8, 193, 8.5, 9, "#fff") + e(x + 8, 209, 4.5, 4.5, "#fff") + star(x + 9, 193, 4.5, "#ffe9a0", 4, 0.35)
    s += e(200, 252, 42, 32, "#fffdf6") + p("M186,232 Q200,225 214,232 Q212,245 200,248 Q188,245 186,232Z", "#ff8f96", 3.5) + e(195, 233, 4, 2.4, "#ffd9da")
    s += p("M182,262 Q200,272 218,262 Q214,284 200,284 Q186,284 182,262Z", "#8a2530", 3.5) + e(200, 280, 9, 4.5, "#ff8a8f") + line("M200,248 V256 Q190,268 172,258 M200,256 Q210,268 228,258", INK, 4.5)
    s += p("M184,264 l4,8 4,-6Z M208,266 l4,6 4,-8Z", "#fff", 2)
    return s


def fer_arm(up):
    if up:
        s = p("M270,330 C300,330 324,296 330,250 L364,254 C364,312 336,356 296,376Z", "url(#te)") + p("M325,262 l40,5 -2,13 -40,-6Z", "#f2b632", 4)
        return s + e(348, 236, 25, 26, "url(#mk)", 5) + e(348, 242, 9, 8, "#ffb2aa") + e(336, 226, 4, 5, "#ffb2aa") + e(348, 221, 4, 5, "#ffb2aa") + e(360, 226, 4, 5, "#ffb2aa")
    s = p("M278,312 C310,324 322,356 306,384 C292,404 262,408 236,400 L240,372 C262,374 268,356 256,334Z", "url(#te)") + p("M234,368 l14,3 -3,32 -15,-3Z", "#f2b632", 4)
    return s + e(220, 384, 23, 22, "url(#mk)", 5) + line("M212,378 v11 M221,376 v12", "#2e1a12", 3.5)


def fer_front(full):
    s = ""
    if full:
        s += e(156, 474, 32, 17, "url(#mk)", 5) + e(244, 474, 32, 17, "url(#mk)", 5) if full in POSES else ""
        s += p("M286,446 C340,452 380,410 380,350 C380,316 360,300 346,304 C340,330 344,352 322,372 C300,392 276,410 286,446Z", "url(#cf)")
        s += p("M380,350 C380,316 360,300 346,304 C342,324 344,340 336,354 C346,352 350,360 348,368 C360,362 374,362 380,350Z", "url(#mk)", 4.5)
    s += p(BODY, "url(#te)") if full else f'<rect y="280" width="400" height="200" fill="#25b0a6"/>'
    s += body_shade(full, "#042c30", 0.4, 0.45) + pixel_heart(200, 360, 6.5)
    # Bauchtasche mit Karten und Spielfigur
    s += g("".join(g(p("M-11,-34 h22 v36 h-22Z", "#fffdf6", 3) + (star(0, -20, 7, c) if i % 2 else pixel_heart(0, -20, 1.9, c, c)), f"rotate({r})") for i, (r, c) in enumerate(((-22, "#e4485a"), (0, "#4a9ee8"), (22, "#e4485a")))), "translate(236 430)")
    s += meeple(168, 412, 0.9, "#f2b632", -10)
    s += p("M146,424 H254 L268,470 H132Z", "#1c958c", 4.5) + line("M152,432 H248", "#8df0e4", 3, 'stroke-dasharray="6 5"')
    # Kordeln, die in Wuerfeln enden
    s += line("M170,320 Q164,336 161,350 M230,320 Q238,338 241,356", "#fffaf0", 5) + die(160, 356, 12, -14, 5) + die(243, 362, 12, 12, 3)
    if full:
        sl = p("M122,312 C90,324 72,354 78,384 C82,404 104,414 126,406 C148,396 156,360 148,330Z", "url(#te)") + p("M80,378 C84,398 104,408 130,398 L132,410 C108,420 80,412 76,390Z", "#f2b632", 4)
        s += ("" if full in POSES else sl + mirror(sl)) + p("M92,284 C120,320 280,320 308,284 C312,316 268,338 200,338 C132,338 88,316 92,284Z", "#1c958c")
        if full not in POSES:
            s += g(gamepad(), "translate(200 414) scale(1.02)") + paw(140, 420, "url(#mk)", "#2e1a12", 24) + mirror(paw(140, 420, "url(#mk)", "#2e1a12", 24))
        s += fer_ear() + mirror(fer_ear())
    s += p(HEAD, "url(#cf)") if full else f'<rect width="400" height="302" fill="{CRM}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", p("M120,60 H280 L262,132 Q246,112 232,138 Q216,112 200,142 Q184,112 168,138 Q154,112 138,132Z", "#b98c62", 0, extra='opacity="0.75"')
              + fer_face() + shade("M70,250 Q90,312 200,316 Q310,312 330,250 L340,330 L60,330Z", "#6b3b14", 0.28))
    if full:
        s += p("M182,92 C178,72 186,60 196,54 C194,68 200,74 206,60 C214,68 220,78 216,92Z", "#b98c62", 4.5)
        wh = line("M116,236 L74,228 M114,248 L70,250 M118,260 L78,272", "#fffaf0", 3)
        s += wh + mirror(wh) + (meeple(292, 98, 1.05, "#e4485a", 14) if full != "ears" else "")
        if full in POSES:
            a = fer_arm(full.startswith("win"))
            k = 16 if full == "clap_b" else 0
            s += g(a, f"translate({k} 0)") + g(mirror(a), f"translate({-k} 0)")
    return s


def fer_rear(full):
    s = p(BODY, "url(#te)") if full else '<rect y="280" width="400" height="200" fill="#25b0a6"/>'
    s += body_shade(full, "#042c30", 0.4, 0.45)
    s += die(200, 398, 30, -9, 6, "#fffdf6", "#25787a")
    if full:
        sl = p("M122,312 C90,324 72,354 78,384 C82,404 104,414 126,406 C148,396 156,360 148,330Z", "url(#te)") + p("M80,378 C84,398 104,408 130,398 L132,410 C108,420 80,412 76,390Z", "#f2b632", 4)
        s += sl + mirror(sl)
        s += p("M222,440 C262,478 350,468 376,398 C388,362 376,338 362,336 C350,356 340,366 312,376 C272,388 220,402 222,440Z", "url(#cf)")
        s += p("M376,398 C388,362 376,338 362,336 C353,351 345,360 332,367 C344,370 346,380 340,388 C354,386 366,390 376,398Z", "url(#mk)", 4.5)
        ear = p("M86,140 C62,118 62,82 88,74 C116,68 140,88 144,116Z", "url(#mk)") + line("M70,102 C70,86 78,78 90,74 C104,70 118,74 128,84", "#fff6e6", 6)
        s += ear + mirror(ear)
    s += p(HEAD, "url(#cf)") if full else f'<rect width="400" height="302" fill="{CRM}"/>'
    s += clip("hd", HEAD if full else "M0,0H400V304H0Z", p("M110,60 H290 L276,150 L262,136 L250,196 L234,172 L222,236 L200,200 L180,238 L166,174 L150,198 L138,138 L124,152Z", "#b98c62", 0, extra='opacity="0.8"') + shade("M70,250 Q90,312 200,316 Q310,312 330,250 L340,330 L60,330Z", "#6b3b14", 0.28))
    if full:
        s += p("M104,282 C126,312 274,312 296,282 C322,326 262,366 200,366 C138,366 78,326 104,282Z", "#1c958c") + line("M128,322 Q200,352 272,322", "#13736f", 4)
        s += p("M182,92 C178,72 186,60 196,54 C194,68 200,74 206,60 C214,68 220,78 216,92Z", "#b98c62", 4.5) + (meeple(108, 98, 1.05, "#e4485a", -14) if full != "ears" else "")
    return s


FIGURES = {
    "fox_skin2": (FOX_DEFS, fox_front, fox_rear), "baby_skin2": (DINO_DEFS, dino_front, dino_rear),
    "owl": (OWL_DEFS, owl_front, owl_rear), "ferret": (FER_DEFS, fer_front, fer_rear),
}
