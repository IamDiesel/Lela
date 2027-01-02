"""Bewegungen aller Figuren. Jede Figur hat zehn Grundbilder und je vier Bilder fuer ihre beiden Angriffe.

Angriff: 1 = ausholen, 2 und 3 = zuschlagen (bei Wirbeln im Wechsel), 4 = auslaufen.
fh, bh = Hand vorn und hinten, vom Schulterpunkt aus; ff, bf = Fuss vorn und hinten, vom Boden aus.
"""

BASE = dict(hip=(0, 25), lean=5, head=0, fh=(15, 0), bh=(12, 4), ff=(10, 0), bf=(-10, 0), ffa=0, bfa=0, fk=1, bk=1, fe=-1, be=-1, tail=0)


def P(**kw):
    return {**BASE, **kw}


def common(name):
    guard = dict(fh=(12, 4), bh=(14, 8))
    out = {
        "idle1": P(**guard), "idle2": P(hip=(0, 23), fh=(12, 2), bh=(14, 6), tail=4, head=2),
        "run1": P(hip=(2, 26), lean=16, ff=(19, 3), ffa=18, bf=(-19, 9), bfa=-50, fh=(-9, -10), bh=(15, -3), tail=6),
        "run2": P(hip=(2, 23), lean=16, ff=(4, 0), bf=(-9, 14), bfa=-40, fh=(2, -14), bh=(5, -12), tail=-2),
        "run3": P(hip=(2, 26), lean=16, bf=(20, 3), bfa=18, ff=(-18, 9), ffa=-50, fh=(16, -2), bh=(-9, -10), tail=6),
        "run4": P(hip=(2, 23), lean=16, bf=(5, 0), ff=(-8, 14), ffa=-40, fh=(3, -13), bh=(4, -13), tail=-2),
        "jump": P(hip=(0, 30), lean=6, ff=(11, 15), ffa=-15, bf=(-9, 5), bfa=-45, fh=(-13, 9), bh=(19, 13), head=6, tail=-14),
        "fall": P(hip=(0, 28), lean=-3, ff=(12, 7), ffa=8, bf=(-10, 9), bfa=-10, fh=(-10, 14), bh=(17, 12), head=-5, tail=16),
        "guard": P(hip=(-3, 21), lean=-4, ff=(9, 0), bf=(-13, 0), fh=(12, 9), bh=(12, 11), head=-6, hx=-2, hy=-2, tail=-3),
        "hurt": P(hip=(-4, 25), lean=-24, head=16, ff=(12, 5), ffa=25, bf=(-9, 0), fh=(19, 5), bh=(18, 14), tail=12),
    }
    if name == "baby":
        out["guard"]["props"] = [("lid", (17, 38), 0, 0.86, "front")]
    if name in ("peng_m", "peng_f", "duck", "owl"):                     # Fluegel und Flossen haengen weiter aussen
        for k in ("idle1", "idle2"):
            out[k].update(fh=(-9, -14) if name in ("duck", "owl") else (13, 2))
    if name == "dobby":
        out = {
            "idle1": P(hip=(0, 26), lean=0, fh=(18, -3), bh=(-9, 6)), "idle2": P(hip=(0, 24), lean=0, fh=(18, -7), bh=(-9, 3), puff=0.97),
            "run1": P(hip=(0, 26), lean=8, fh=(17, 1), bh=(-12, 8), wheel=0), "run2": P(hip=(0, 25), lean=9, fh=(17, -1), bh=(-12, 6), wheel=45),
            "run3": P(hip=(0, 26), lean=8, fh=(17, 1), bh=(-12, 8), wheel=90), "run4": P(hip=(0, 25), lean=9, fh=(17, -1), bh=(-12, 6), wheel=135),
            "jump": P(hip=(0, 32), lean=-9, fh=(14, 8), bh=(-8, 16), puff=1.06, wheel=20), "fall": P(hip=(0, 29), lean=6, fh=(17, 9), bh=(-12, 17), wheel=70),
            "guard": P(hip=(-2, 23), lean=-14, fh=(16, 6), bh=(27, 15), puff=0.92), "hurt": P(hip=(-3, 27), lean=-26, fh=(13, 8), bh=(-14, 10), puff=1.05, wheel=30),
        }
    return out


Y, WHT, GLD = (255, 224, 90), (255, 255, 255), (255, 206, 54)


def spin(kick, plain, ring_y, col=WHT, extra=()):
    """Drehtritt: Bild 2 nach vorn, Bild 3 gespiegelt nach hinten, dazu ein Ring aus Fahrtwind."""
    a = P(**kick, legup=True, fx=[("swoosh", 0, ring_y, 58, -200, 6, 10, col), *extra])
    b = P(**{**kick, **plain}, legup=True, mirror=True, fx=[("swoosh", 0, ring_y, 58, -200, 6, 10, col), *extra])
    return a, b


def attacks(n):
    if n == "lola":
        claw = [(k, -30, 34) for k in (0, 1, 2)]
        def rake(up, col=WHT):
            a0, a1 = (-62, 40) if up else (58, -42)
            return [("swoosh", 16, 44, 36 + 7 * k, a0, a1, 4.6, Y if k == 1 else col) for k, _, _ in claw]
        return [
            P(hip=(-5, 21), lean=-10, fh=(-9, 17), bh=(12, 6), hands="claw", head=4, tail=8),
            P(hip=(9, 23), lean=17, ff=(21, 0), bf=(-10, 1), bfa=-25, fh=(25, -10), bh=(6, 8), hands="claw", tail=-8, fx=rake(False)),
            P(hip=(9, 24), lean=15, ff=(21, 0), bf=(-10, 1), bfa=-25, fh=(4, -8), bh=(23, 13), hands="claw", tail=10, fx=rake(True)),
            P(hip=(5, 23), lean=10, ff=(16, 0), fh=(20, -4), bh=(12, 2), hands="claw"),
        ], [
            P(hip=(-5, 24), lean=-14, fh=(-14, 12), bh=(17, 8), ff=(12, 8), ffa=20, head=4, tail=10, props=[("yarn", (-35, 64), 0, 0.80, "mid")]),
            P(hip=(6, 24), lean=20, fh=(23, 4), bh=(-8, -6), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-8, fx=[("swoosh", 6, 50, 60, 95, 14, 7)]),
            P(hip=(6, 23), lean=24, fh=(20, -9), bh=(-9, -5), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-10),
            P(hip=(3, 24), lean=10, fh=(15, -6), bh=(10, 0), ff=(14, 0)),
        ]
    if n == "snuggles":
        return [
            P(hip=(-3, 27), lean=-8, ff=(12, 24), ffa=-20, bf=(-4, 0), fh=(9, 12), bh=(-8, 10), legup=True, tail=8),
            P(hip=(-1, 27), lean=-24, ff=(53, 37), ffa=68, bf=(-5, 0), fh=(-10, 10), bh=(-4, 14), head=16, legup=True, tail=-10, fx=[("flash", 66, 40, 11)]),
            P(hip=(0, 27), lean=-21, ff=(49, 35), ffa=60, bf=(-5, 0), fh=(-12, 8), bh=(-4, 13), head=14, legup=True, tail=-4),
            P(hip=(0, 25), lean=2, ff=(15, 9), ffa=-10, bf=(-6, 0), fh=(10, 6), bh=(12, 6)),
        ], [
            P(hip=(-3, 24), lean=-6, fh=(-14, 12), bh=(15, -2), head=4, props=[("hat", (-33, 66), 24, 0.86, "mid")]),
            P(hip=(6, 24), lean=18, fh=(25, 3), bh=(-9, -4), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-8, fx=[("swoosh", 6, 50, 60, 95, 14, 7)]),
            P(hip=(6, 23), lean=22, fh=(22, -6), bh=(-10, 0), ff=(18, 0), bf=(-12, 2), bfa=-30),
            P(hip=(-2, 24), lean=30, fh=(6, -10), bh=(-14, 6), ff=(11, 0), bf=(-9, 0), head=-20),
        ]
    if n == "fox":
        a, b = spin(dict(hip=(0, 34), lean=-20, ff=(46, 44), ffa=72, bf=(-7, 13), bfa=-40, fh=(-7, 9), bh=(12, 9), head=12, tail=-8), dict(tail=10), 34, WHT, [("swoosh", 0, 36, 66, 25, 150, 6, Y)])
        return [
            P(hip=(-2, 27), lean=-6, ff=(13, 22), ffa=-25, bf=(-6, 0), fh=(10, 9), bh=(14, 8), legup=True),
            P(hip=(2, 27), lean=-15, ff=(48, 30), ffa=66, bf=(-5, 0), fh=(5, 8), bh=(13, 8), head=9, legup=True, tail=-6, fx=[("swoosh", 2, 24, 58, -46, 12, 9), ("flash", 58, 30, 9)]),
            P(hip=(3, 28), lean=-30, ff=(43, 60), ffa=96, bf=(-4, 0), fh=(2, 8), bh=(12, 8), head=20, legup=True, tail=6, fx=[("swoosh", 2, 28, 62, -20, 42, 10), ("flash", 51, 66, 10)]),
            P(hip=(1, 25), lean=2, ff=(15, 8), ffa=-10, bf=(-7, 0), fh=(12, 6), bh=(14, 8)),
        ], [P(hip=(-3, 19), lean=14, fh=(-8, 6), bh=(8, 6), ff=(9, 0), bf=(-12, 0), tail=12), a, b, P(hip=(0, 20), lean=16, ff=(12, 0), bf=(-13, 0), fh=(12, 4), bh=(13, 6), tail=10)]
    if n == "duck":
        def gun(x, y, deg):
            return [("gun", (x, y), deg, 1.02, "mid")]
        arms = dict(fh=(20, -12), bh=(20, -9))
        return [
            P(hip=(-10, 25), lean=-7, **arms, ff=(6, 0), bf=(-19, 0), head=-2, props=gun(23, 29, 2)),
            P(hip=(-18, 24), lean=-16, **arms, ff=(3, 0), ffa=12, bf=(-29, 0), head=9, props=gun(12, 34, 10), fx=[("flash", 80, 45, 21, (255, 170, 40), 9), ("flash", 82, 45, 12, (255, 236, 120), 7)]),
            P(hip=(-20, 27), lean=-20, **arms, ff=(2, 6), ffa=26, bf=(-32, 2), head=12, props=gun(10, 39, 16), fx=[("glow", [[(74, 62), (84, 66), (88, 76), (78, 80), (70, 72)]], WHT, 190)]),
            P(hip=(-13, 25), lean=-8, **arms, ff=(4, 0), bf=(-22, 0), head=2, props=gun(19, 30, 3)),
        ], [
            P(hip=(-4, 25), lean=-14, fh=(-8, 17), bh=(12, 2), head=4, props=[("staff", "fh", 48, 0.98, "mid")]),
            P(hip=(8, 25), lean=17, fh=(22, 7), bh=(-6, -6), ff=(19, 0), bf=(-9, 1), bfa=-20, props=[("staff", "fh", -52, 0.98, "mid")], fx=[("swoosh", 14, 48, 62, 108, 22, 13, Y)]),
            P(hip=(9, 24), lean=22, fh=(23, -8), bh=(-7, -4), ff=(20, 0), bf=(-9, 1), bfa=-20, props=[("staff", "fh", -98, 0.98, "mid")], fx=[("swoosh", 14, 44, 64, 70, -16, 12, Y), ("flash", 82, 24, 11)]),
            P(hip=(3, 25), lean=8, fh=(17, -6), bh=(8, 0), ff=(14, 0), props=[("staff", "fh", -60, 0.98, "mid")]),
        ]
    if n == "orange":
        low = dict(hip=(-3, 17), ff=(12, 0), bf=(-14, 0), head=-2)
        return [
            P(**low, lean=14, fh=(14, -6), bh=(15, -2), tailpath=[(-20, 16), (-34, 12), (-43, 24), (-34, 32)]),
            P(**low, lean=-8, fh=(-12, -8), bh=(10, 9), tailpath=[(-17, 6), (2, 2), (28, 5), (52, 4), (66, 9)], fx=[("swoosh", 0, 7, 66, -34, 4, 7), ("speed", 34, 13, 2, 22, 6), ("flash", 68, 11, 8)]),
            P(**low, lean=10, fh=(12, 8), bh=(12, 10), tailpath=[(-16, 8), (-34, 3), (-52, 5), (-66, 10)], fx=[("swoosh", 0, 7, 66, 214, 176, 7), ("flash", -68, 11, 8)]),
            P(hip=(-1, 21), lean=6, fh=(14, 0), bh=(13, 4), tail=6),
        ], [
            P(hip=(-5, 25), lean=-17, fh=(-9, 16), bh=(-1, 19), ff=(12, 9), ffa=22, bf=(-10, 0), head=8, props=[("salmon", (-31, 82), 28, 0.98, "mid")]),
            P(hip=(6, 24), lean=20, fh=(24, 7), bh=(20, 9), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-8, fx=[("swoosh", 6, 50, 62, 95, 20, 9)]),
            P(hip=(6, 23), lean=26, fh=(21, -8), bh=(16, -6), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-12),
            P(hip=(2, 24), lean=8, fh=(15, -2), bh=(12, 2)),
        ]
    if n == "baby":
        return [
            P(hip=(-4, 23), lean=2, fh=(2, 4), bh=(-4, 6), ff=(12, 0), bf=(-12, 0), head=-4, props=[("lid", (5, 33), 0, 0.72, "front")]),
            P(hip=(6, 24), lean=15, fh=(25, 3), bh=(-9, 4), ff=(18, 0), bf=(-12, 2), bfa=-30, fx=[("swoosh", 5, 48, 60, 100, 14, 8)]),
            P(hip=(6, 23), lean=18, fh=(23, 6), bh=(-11, 2), ff=(18, 0), bf=(-12, 2), bfa=-30),
            P(hip=(1, 24), lean=4, fh=(16, 9), bh=(12, 6)),
        ], [
            P(hip=(-3, 21), lean=12, fh=(-8, -12), bh=(12, 6), props=[("turner", "fh", 128, 0.98, "mid")], head=4),
            P(hip=(8, 23), lean=12, fh=(23, -4), bh=(-6, 4), ff=(19, 0), bf=(-10, 1), bfa=-25, props=[("turner", "fh", -84, 0.98, "mid")], fx=[("swoosh", 12, 42, 62, -82, -4, 13, Y)]),
            P(hip=(8, 28), lean=-8, fh=(17, 17), bh=(-8, 0), ff=(16, 0), bf=(-6, 3), bfa=-35, head=10, props=[("turner", "fh", -14, 0.98, "mid")], fx=[("swoosh", 12, 42, 64, -28, 62, 13, Y)]),
            P(hip=(3, 25), lean=2, fh=(17, 5), bh=(10, 2), props=[("turner", "fh", -34, 0.98, "mid")]),
        ]
    if n == "dobby":
        def wind(o):
            return [("glow", [[(56 + ((k * 23 + o) % 62), 12 + (k * 17) % 34), (74 + ((k * 23 + o) % 62), 11 + (k * 17) % 34 + (3 if k % 2 else -1)), (56 + ((k * 23 + o) % 62), 14.6 + (k * 17) % 34)]], WHT if k % 3 else Y, 215) for k in range(9)]
        return [
            P(hip=(-6, 26), lean=-10, fh=(10, 6), bh=(-9, 10), hose=(26, 20), puff=0.94),
            P(hip=(-5, 25), lean=9, fh=(10, 6), bh=(-12, 14), hose=(38, 26), puff=1.10, wheel=20, fx=wind(0)),
            P(hip=(-6, 24), lean=6, fh=(10, 6), bh=(-12, 11), hose=(38, 24), puff=1.02, wheel=60, fx=wind(12)),
            P(hip=(-3, 26), lean=0, fh=(10, 6), bh=(-9, 6), hose=(28, 22), puff=1.0),
        ], [
            P(hip=(-3, 26), lean=-13, fh=(-1, 24), bh=(-10, 5), props=[("sock", (12, 62), 20, 0.86, "mid")]),
            P(hip=(4, 26), lean=13, fh=(25, 10), bh=(-13, 10), wheel=30, fx=[("swoosh", 6, 34, 56, 95, 20, 7)]),
            P(hip=(4, 25), lean=15, fh=(24, -3), bh=(-13, 8), wheel=50),
            P(hip=(1, 26), lean=4, fh=(14, 4), bh=(-9, 6)),
        ]
    if n == "peng_m":
        return [
            P(hip=(-3, 22), lean=-7, fh=(-8, 7), bh=(14, 9), fe=1, head=2),
            P(hip=(15, 24), lean=22, fh=(2, 9), bh=(-7, -2), fe=-1, free=True, ff=(24, 0), bf=(-9, 1), bfa=-30, fx=[("swoosh", 12, 40, 38, -60, 24, 10), ("flash", 45, 41, 11), ("speed", -6, 44, 3, 20)]),
            P(hip=(13, 24), lean=15, fh=(-1, 13), bh=(-8, 0), fe=-1, free=True, ff=(24, 0), bf=(-9, 1), bfa=-30, fx=[("swoosh", 12, 42, 40, -10, 62, 9)]),
            P(hip=(6, 24), lean=6, fh=(13, 5), bh=(13, 7), ff=(16, 0)),
        ], [
            P(hip=(-3, 17), lean=20, fh=(8, -4), bh=(12, 0), ff=(9, 0), bf=(-13, 0)),
            P(hip=(4, 36), lean=-12, ff=(15, 25), ffa=-55, bf=(-19, 13), bfa=-60, fh=(9, 15), bh=(16, 12), head=8, legup=True, fx=[("flash", 33, 42, 11), ("speed", -20, 38, 4, 30, 9)]),
            P(hip=(5, 37), lean=-16, ff=(17, 29), ffa=-55, bf=(-20, 15), bfa=-60, fh=(-6, -6), bh=(15, -5), head=10, legup=True, fx=[("speed", -20, 38, 4, 34, 9)]),
            P(hip=(1, 19), lean=14, ff=(13, 0), bf=(-13, 0), fh=(13, 5), bh=(14, 7)),
        ]
    if n == "peng_f":
        up = dict(hip=(0, 31), lean=-3, fh=(-4, 22), bh=(8, 22), bf=(0, 1), bfa=-38, head=4)
        spark = [("flash", x, y, 6, (190, 236, 255), 4) for x, y in ((-46, 58), (50, 66), (-30, 18), (36, 12))]
        a, b = spin(dict(**up, ff=(40, 33), ffa=12, tail=8), dict(tail=-6), 33, (196, 236, 255), spark)
        return [
            P(hip=(-3, 27), lean=-7, ff=(13, 27), ffa=55, bf=(-6, 0), fh=(10, 9), bh=(14, 9), legup=True),
            P(hip=(3, 27), lean=-23, ff=(50, 35), ffa=82, bf=(-7, 0), fh=(-9, -4), bh=(15, 11), head=14, legup=True, tail=-8, fx=[("flash", 60, 38, 11)]),
            P(hip=(3, 27), lean=-20, ff=(46, 34), ffa=82, bf=(-7, 0), fh=(-9, -2), bh=(15, 10), head=12, legup=True, tail=-4),
            P(hip=(0, 25), lean=0, ff=(14, 9), ffa=20, bf=(-7, 0), fh=(12, 6), bh=(14, 8)),
        ], [P(hip=(-2, 19), lean=8, fh=(-12, 0), bh=(-2, 4), tail=10), a, b, P(hip=(0, 24), lean=0, fh=(-14, 8), bh=(18, 9), ff=(9, 0), bf=(-8, 0), tail=8)]
    if n == "girl":
        horse = dict(hip=(5, 19), ff=(20, 0), bf=(-13, 0))
        a, b = spin(dict(hip=(0, 36), lean=-28, ff=(45, 50), ffa=80, bf=(-5, 17), bfa=-40, fh=(-9, 6), bh=(8, 12), head=17, tail=14), dict(tail=-6), 40, WHT, [("swoosh", 0, 40, 66, 25, 150, 6, (150, 236, 214))])
        return [
            P(hip=(0, 20), lean=0, ff=(15, 0), bf=(-14, 0), fh=(-6, -9), bh=(18, 9), tail=4),
            P(**horse, lean=7, fh=(28, -1), bh=(3, -9), tail=-6, fx=[("flash", 41, 41, 10), ("speed", 20, 41, 3, 24, 6)]),
            P(**horse, lean=9, fh=(-5, -9), bh=(27, 3), tail=8, fx=[("flash", 53, 46, 10), ("speed", 28, 46, 3, 24, 6)]),
            P(hip=(1, 22), lean=2, ff=(15, 0), bf=(-10, 0), fh=(13, 6), bh=(16, 2)),
        ], [P(hip=(-2, 17), lean=16, fh=(-10, 4), bh=(6, 4), ff=(11, 0), bf=(-13, 0)), a, b, P(hip=(0, 18), lean=4, ff=(17, 0), bf=(-14, 0), fh=(20, 6), bh=(-10, 10), tail=8)]
    if n == "boy":
        return [
            P(hip=(-1, 25), lean=6, ff=(-17, 11), ffa=-50, bf=(3, 0), fh=(12, 4), bh=(-8, 2)),
            P(hip=(3, 25), lean=-11, ff=(37, 8), ffa=8, bf=(-3, 0), fh=(-10, 2), bh=(15, 10), head=6, legup=True, fx=[("swoosh", 3, 26, 46, -112, -36, 9), ("flash", 49, 12, 10)]),
            P(hip=(3, 25), lean=-9, ff=(35, 12), ffa=18, bf=(-3, 0), fh=(-10, 4), bh=(15, 8), head=5, legup=True),
            P(hip=(1, 25), lean=2, ff=(14, 5), bf=(-6, 0), fh=(11, 6), bh=(12, 6)),
        ], [
            P(hip=(-5, 25), lean=8, ff=(-24, 14), ffa=-60, bf=(-1, 0), fh=(15, 6), bh=(-10, 5), props=[("ball", (17, 11), 0, 0.92, "back")]),
            P(hip=(1, 25), lean=-14, ff=(36, 17), ffa=22, bf=(-4, 0), fh=(-11, 6), bh=(15, 12), head=8, legup=True, fx=[("swoosh", 0, 26, 48, -120, -14, 10), ("flash", 50, 24, 12)]),
            P(hip=(2, 27), lean=-22, ff=(37, 43), ffa=48, bf=(-4, 0), fh=(-10, 10), bh=(14, 14), head=14, legup=True, fx=[("swoosh", 0, 26, 50, -70, 22, 8)]),
            P(hip=(0, 27), lean=-4, ff=(9, 0), bf=(-9, 0), fh=(-4, 22), bh=(9, 22), head=8),
        ]
    if n == "owl":
        return [
            P(hip=(-4, 25), lean=-14, fh=(-8, 17), bh=(12, 2), head=6, props=[("guitar", "fh", 48, 0.92, "mid")]),
            P(hip=(8, 25), lean=18, fh=(22, 7), bh=(-6, -6), ff=(19, 0), bf=(-9, 1), bfa=-20, head=-8, props=[("guitar", "fh", -52, 0.92, "mid")], fx=[("swoosh", 14, 48, 62, 108, 22, 13, Y)]),
            P(hip=(9, 24), lean=22, fh=(23, -8), bh=(-7, -4), ff=(20, 0), bf=(-9, 1), bfa=-20, head=-14, props=[("guitar", "fh", -98, 0.92, "mid")], fx=[("swoosh", 14, 44, 64, 70, -16, 12, Y), ("flash", 82, 24, 11)]),
            P(hip=(3, 25), lean=8, fh=(17, -6), bh=(8, 0), ff=(14, 0), props=[("guitar", "fh", -60, 0.92, "mid")]),
        ], [
            P(hip=(-4, 24), lean=-10, fh=(-13, 13), bh=(16, 4), head=6, props=[("bug", (-33, 66), 10, 0.86, "mid")]),
            P(hip=(6, 24), lean=17, fh=(24, 5), bh=(-9, -4), ff=(18, 0), bf=(-12, 2), bfa=-30, fx=[("swoosh", 6, 50, 60, 95, 14, 7)]),
            P(hip=(6, 23), lean=21, fh=(21, -7), bh=(-10, 0), ff=(18, 0), bf=(-12, 2), bfa=-30),
            P(hip=(1, 25), lean=0, fh=(16, 14), bh=(-8, -10), head=8),
        ]
    if n == "unicorn":
        return [
            P(hip=(-4, 25), lean=-14, fh=(-6, 19), bh=(12, 2), head=6, tail=8, props=[("stamp", "fh", 150, 0.9, "mid")]),
            P(hip=(8, 24), lean=18, fh=(23, 6), bh=(-6, -6), ff=(19, 0), bf=(-9, 1), bfa=-20, head=-8, tail=-8, props=[("stamp", "fh", 62, 0.9, "mid")], fx=[("swoosh", 14, 48, 56, 112, 18, 12, Y)]),
            P(hip=(9, 22), lean=23, fh=(24, -9), bh=(-7, -4), ff=(20, 0), bf=(-9, 1), bfa=-20, head=-14, tail=-10, props=[("stamp", "fh", 12, 0.9, "mid")], fx=[("swoosh", 14, 44, 58, 70, -20, 11, Y), ("flash", 66, 12, 12, (244, 83, 95))]),
            P(hip=(3, 25), lean=8, fh=(17, -4), bh=(8, 0), ff=(14, 0), props=[("stamp", "fh", 40, 0.9, "mid")]),
        ], [
            P(hip=(-4, 23), lean=-13, fh=(-14, 9), bh=(16, 6), ff=(12, 6), ffa=16, head=4, tail=10, props=[("ring", (-34, 60), -16, 1.0, "mid")]),
            P(hip=(6, 24), lean=18, fh=(25, 3), bh=(-9, -5), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-8, fx=[("swoosh", 6, 46, 58, 60, -6, 7)]),
            P(hip=(6, 24), lean=20, fh=(23, -4), bh=(-10, -2), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-10),
            P(hip=(1, 26), lean=0, fh=(16, 14), bh=(-8, -8), head=8),
        ]
    if n == "ferret":
        air = (196, 230, 255)
        return [
            P(hip=(-3, 24), lean=-8, fh=(-4, 14), bh=(13, 3), head=4, tail=8, props=[("runner", "fh", 40, 0.95, "mid")]),
            P(hip=(6, 24), lean=14, fh=(24, 1), bh=(-7, -4), ff=(18, 0), bf=(-11, 1), bfa=-20, tail=-8, props=[("runner", "fh", -62, 0.95, "mid")], fx=[("speed", 34, 52, 3, 30, 9), ("flash", 72, 60, 10, air)]),
            P(hip=(7, 24), lean=17, fh=(25, -3), bh=(-8, -3), ff=(19, 0), bf=(-11, 1), bfa=-20, tail=-10, props=[("runner", "fh", -88, 0.95, "mid")], fx=[("speed", 36, 46, 3, 34, 9), ("flash", 76, 46, 12, air)]),
            P(hip=(2, 25), lean=4, fh=(16, 0), bh=(9, 1), ff=(13, 0), props=[("runner", "fh", -24, 0.95, "mid")]),
        ], [
            P(hip=(-5, 24), lean=-13, fh=(-13, 8), bh=(-9, 13), ff=(12, 6), ffa=16, head=6, tail=10, fx=[("speed", -34, 52, 3, 20, 8)]),
            P(hip=(6, 24), lean=18, fh=(25, 3), bh=(22, -4), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-10, fx=[("swoosh", 6, 46, 58, 40, -20, 8, air), ("speed", 20, 44, 3, 30, 10)]),
            P(hip=(6, 23), lean=20, fh=(24, 0), bh=(21, -7), ff=(18, 0), bf=(-12, 2), bfa=-30, tail=-12),
            P(hip=(0, 26), lean=-3, ff=(9, 0), bf=(-9, 0), fh=(14, 10), bh=(-9, 6), head=6),
        ]
    raise KeyError(n)


def frames(name):
    name = name.split("_skin")[0]                               # im Kostuem kaempft jeder wie sonst auch
    out = common(name)
    for no, four in enumerate(attacks(name), 1):
        for k, pose in enumerate(four, 1):
            out[f"a{no}_{k}"] = pose
    return out
