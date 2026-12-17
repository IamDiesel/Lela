#!/usr/bin/env python3
"""
Builds and strictly validates all 7 5x XXL SD-DLC levels for "Lolas grosser Tag"
under sd_dlc_levels/lola_dlc/*.json.
"""

from __future__ import annotations
import json
import os
from collections import deque

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR   = os.path.join(REPO_ROOT, "sd_dlc_levels", "lola_dlc")
GROUND_Y  = 560


def horiz_gap(a, b):
    ax1, ax2 = a[0], a[0] + a[2]
    bx1, bx2 = b[0], b[0] + b[2]
    if ax2 < bx1:
        return bx1 - ax2
    if bx2 < ax1:
        return ax1 - bx2
    return 0


def can_reach(a, b, ladders, trees, ropes):
    # Ladder connection
    for lx, ly_top, ly_bot, lw in ladders:
        if (a[0] <= lx + lw + 20 and a[0] + a[2] >= lx - 20 and
            b[0] <= lx + lw + 20 and b[0] + b[2] >= lx - 20):
            if (ly_top - 12 <= a[1] <= ly_bot + 12) and (ly_top - 12 <= b[1] <= ly_bot + 12):
                return True
    # Climbable tree connection
    for tx, ty_top, ty_bot, tw, cw in trees:
        if (a[0] <= tx + tw + 24 and a[0] + a[2] >= tx - tw - 24 and
            b[0] <= tx + tw + 24 and b[0] + b[2] >= tx - tw - 24):
            if (ty_top - 12 <= a[1] <= ty_bot + 12) and (ty_top - 12 <= b[1] <= ty_bot + 12):
                return True
    # Swing rope connection (rope tip sweeps within +-len*0.95 horizontally)
    for ax, ay, rlen, _ in ropes:
        tip_y = ay + rlen + 40
        reach_x = rlen + 135
        a_near = (a[0] <= ax + reach_x and a[0] + a[2] >= ax - reach_x and ay <= a[1] <= tip_y + 120)
        b_near = (b[0] <= ax + reach_x and b[0] + b[2] >= ax - reach_x and ay - 60 <= b[1] <= tip_y + 160)
        if a_near and b_near:
            return True

    dy_up = a[1] - b[1]
    gap = horiz_gap(a, b)
    if dy_up <= 0:
        return gap <= 185
    if dy_up <= 95:
        return gap <= 135
    return False


def validate_level(fname: str, d: dict):
    plats = d["plats"]
    ladders = d.get("ladders", [])
    trees = d.get("trees", [])
    ropes = d.get("ropes", [])
    world_w = d["worldW"]

    assert len(plats) <= 220, f"{fname}: too many plats ({len(plats)})"
    assert len(ladders) <= 28, f"{fname}: too many ladders"
    assert len(trees) <= 24, f"{fname}: too many trees"
    assert len(ropes) <= 28, f"{fname}: too many ropes"
    assert len(d.get("items", [])) <= 120, f"{fname}: too many items"
    assert len(d.get("worms", [])) <= 32, f"{fname}: too many worms"
    assert len(d.get("beetles", [])) <= 32, f"{fname}: too many beetles"

    seen = {0}
    q = deque([0])
    while q:
        u = q.popleft()
        for v in range(len(plats)):
            if v not in seen and can_reach(plats[u], plats[v], ladders, trees, ropes):
                seen.add(v)
                q.append(v)

    unreach = [plats[i] for i in range(len(plats)) if i not in seen]
    assert not unreach, f"{fname}: unreachable plats: {unreach[:5]}"

    def on_any_plat(px, py):
        return any(p[0] <= px <= p[0] + p[2] and abs(p[1] - py) <= 2 for p in plats)

    def span_on_plat(mn, mx, py):
        return any(p[0] <= mn and mx <= p[0] + p[2] and abs(p[1] - py) <= 2 for p in plats)

    goals = 0
    for ix, iy, kind in d.get("items", []):
        assert on_any_plat(ix, iy), f"{fname}: item {(ix, iy, kind)} floating"
        assert 0 < ix < world_w
        if kind in ("catflap", "basket"):
            goals += 1
    assert goals == 1, f"{fname}: expected 1 goal, got {goals}"

    for fx, fy, fk in d.get("friends", []):
        assert on_any_plat(fx, fy), f"{fname}: friend {(fx, fy, fk)} floating"

    for arr_name in ("worms", "beetles", "hedgehogs", "vacbots", "orangeCats", "babies"):
        for x, y, mn, mx in d.get(arr_name, []):
            assert mn <= x <= mx, f"{fname}: {arr_name} x={x} out of [{mn}, {mx}]"
            assert span_on_plat(mn, mx, y), f"{fname}: {arr_name} patrol {[x, y, mn, mx]} overhangs"

    for mx_pos, by, mn, mx in d.get("magpies", []):
        assert mn <= mx_pos <= mx, f"{fname}: magpie x out of bounds"

    for tx, ty in d.get("tufts", []):
        assert on_any_plat(tx, ty), f"{fname}: tuft {(tx, ty)} floating"

    for dx, dy, wrong, bx, lbl, *rest in d.get("doors", []):
        assert on_any_plat(dx, dy), f"{fname}: door {lbl} floating"
        if wrong:
            by = rest[0] if rest else dy
            assert on_any_plat(bx, by), f"{fname}: wrong door back {(bx, by)} floating"

    print(
        f"OK {fname}: W={world_w} topY={d.get('worldTopY', 0)} | "
        f"plats={len(plats)} trees={len(trees)} ropes={len(ropes)} "
        f"worms={len(d.get('worms', []))} beetles={len(d.get('beetles', []))} "
        f"items={len(d.get('items', []))}"
    )


def add_ground_segments(plats, wets, world_w, gaps, style=0):
    """Creates segmented GROUND_Y platforms with deep water/gaps in between."""
    cursor = 0
    for gx, gw in sorted(gaps):
        if gx > cursor:
            plats.append([cursor, GROUND_Y, gx - cursor, 160, style])
        wets.append([gx, GROUND_Y, gw, True])
        cursor = gx + gw
    if cursor < world_w:
        plats.append([cursor, GROUND_Y, world_w - cursor, 160, style])


def build_stair(plats, x0, y0, steps, step_w, dx, dy_up, style):
    """Adds guaranteed reachable stair steps going up by dy_up (<=90)."""
    res = []
    for k in range(steps):
        px = x0 + k * dx
        py = y0 - (k + 1) * dy_up
        plats.append([px, py, step_w, 26, style])
        res.append((px, py, step_w))
    return res


def build_04_regen() -> dict:
    world_w = 15600
    plats, ladders, trees, ropes, wets, tufts = [], [], [], [], [], []
    items, friends, orange_cats, worms, beetles, hedgehogs, jets = [], [], [], [], [], [], []

    gaps = [(sec * 3050 + 1560, 130) for sec in range(5)]
    add_ground_segments(plats, wets, world_w, gaps, style=0)
    for px in (360, 2620, 5600, 8800, 12100):
        wets.append([px, GROUND_Y, 150, False])

    # 5 XXL Sektoren mit Regendaechern, Kletterbaeumen, Schwingseilen & Wurm-Wiesen
    for sec in range(5):
        bx = sec * 3050
        # Niedrige Regenschutzdach-Balkone + Kletterbaeume in die Hoehe
        plats.append([bx + 420, 475, 230, 26, 1])
        plats.append([bx + 700, 390, 250, 26, 1])
        plats.append([bx + 1010, 305, 240, 26, 2])
        # Kletterbaum hoch ins Blaetterdach!
        tree_x = bx + 1380
        trees.append([tree_x, 120, GROUND_Y, 46, 220])
        plats.append([tree_x - 130, 120, 280, 24, 2])
        # Schwingseil ueber Regenlücke / Krone weiter!
        ropes.append([bx + 1650, -40, 195, 0])
        plats.append([bx + 1830, 220, 290, 24, 2])
        plats.append([bx + 2160, 310, 240, 24, 1])
        plats.append([bx + 2440, 400, 230, 24, 1])
        plats.append([bx + 2710, 480, 230, 24, 1])

        # Items & Handtuecher
        items.append([bx + 530, 475, "milk" if sec % 2 == 0 else "towel"])
        items.append([bx + 820, 390, "towel"])
        items.append([tree_x + 40, 120, "salmon"])
        items.append([bx + 1960, 220, "pet" if sec % 2 == 0 else "salmon"])
        items.append([bx + 2550, 400, "kibble"])

        # Regenwuermer am feuchten Boden!
        wx = bx + 820
        worms.append([wx + 120, GROUND_Y, wx, wx + 280])
        if sec % 2 == 1:
            worms.append([bx + 2180, GROUND_Y, bx + 2060, bx + 2360])

        # Stomp-Kaefer, Grasbueschel, Igel & Sprinkler
        beetles.append([bx + 620, GROUND_Y, bx + 520, bx + 780])
        hedgehogs.append([bx + 2660, GROUND_Y, bx + 2520, bx + 2820])
        tufts.append([bx + 320, GROUND_Y])
        tufts.append([bx + 1210, GROUND_Y])
        tufts.append([bx + 2390, GROUND_Y])
        jets.append([bx + 1980, GROUND_Y, 150, 2600, 1100, sec * 400, False])

        if sec < 4:
            orange_cats.append([(bx + 2260) if (sec % 2) else (bx + 2060), 310 if sec % 2 else GROUND_Y,
                                (bx + 2170) if sec % 2 else (bx + 1880),
                                (bx + 2380) if sec % 2 else (bx + 2250)])
            # CatMat Checkpoint
            chk_x = bx + 2920
            items.append([chk_x, GROUND_Y, "catmat"])

    friends.append([740, GROUND_Y, "fox"])
    friends.append([3860, GROUND_Y, "duckling"])
    friends.append([6820, GROUND_Y, "snuggles"])
    friends.append([9900, GROUND_Y, "fox"])
    friends.append([12980, GROUND_Y, "snuggles"])
    friends.append([14600, GROUND_Y, "duckling"])

    items.append([15380, GROUND_Y, "catflap"])
    return {
        "title": "Regenschauer XXL & Wurmjagd",
        "short": "4 - Regen XXL",
        "theme": "rain",
        "worldW": world_w,
        "worldTopY": -550,
        "rain": True,
        "intro": "5x Regen-Abenteuer! Fang Regenwuermer & trockne bei Fuchs oder Handtuch!",
        "plats": plats,
        "ladders": ladders,
        "trees": trees,
        "ropes": ropes,
        "wets": wets,
        "tufts": tufts,
        "items": items,
        "friends": friends,
        "orangeCats": orange_cats,
        "worms": worms,
        "beetles": beetles,
        "hedgehogs": hedgehogs,
        "jets": jets,
        "doors": [],
        "babies": [],
    }


def build_05_revier() -> dict:
    world_w = 16200
    plats, ladders, trees, ropes, wets, tufts = [], [], [], [], [], []
    items, friends, orange_cats, worms, beetles, magpies, hedgehogs = [], [], [], [], [], [], []

    gaps = [(sec * 3150 + 2120, 130) for sec in range(4)]
    add_ground_segments(plats, wets, world_w, gaps, style=0)

    for sec in range(5):
        bx = sec * 3150
        build_stair(plats, bx + 320, GROUND_Y, 3, 220, 260, 85, 2)
        plats.append([bx + 1140, 220, 320, 26, 3])
        ladders.append([bx + 1170, 220, GROUND_Y, 44])
        # Hoher Balken + Seilschwung ueber Kater-Patrouille
        ropes.append([bx + 1540, 20, 205, 0])
        plats.append([bx + 1740, 280, 300, 26, 2])
        trees.append([bx + 2350, 90, GROUND_Y, 46, 210])
        plats.append([bx + 2230, 90, 250, 24, 2])
        plats.append([bx + 2520, 175, 220, 24, 1])
        plats.append([bx + 2760, 380, 240, 24, 1])
        plats.append([bx + 2540, 470, 200, 24, 1])

        orange_cats.append([bx + 900, GROUND_Y, bx + 650, bx + 1150])
        orange_cats.append([bx + 2860, GROUND_Y, bx + 2650, bx + 3060])
        magpies.append([bx + 1480, 120, bx + 1250, bx + 1950])
        beetles.append([bx + 1560, GROUND_Y, bx + 1420, bx + 1780])
        hedgehogs.append([bx + 2480, GROUND_Y, bx + 2360, bx + 2620])
        worms.append([bx + 1920, GROUND_Y, bx + 1820, bx + 2060])
        tufts.append([bx + 540, GROUND_Y])

        items.append([bx + 1280, 220, "salmon"])
        items.append([bx + 1880, 280, "kibble"])
        items.append([bx + 2340, 90, "milk" if sec % 2 == 0 else "salmon"])
        items.append([bx + 2630, 470, "pet"])
        if sec < 4:
            items.append([bx + 3080, GROUND_Y, "catmat"])

    friends.append([620, GROUND_Y, "fox"])
    friends.append([3680, GROUND_Y, "snuggles"])
    friends.append([6820, GROUND_Y, "duckling"])
    friends.append([10050, GROUND_Y, "snuggles"])
    friends.append([13400, GROUND_Y, "fox"])

    items.append([15940, GROUND_Y, "catflap"])
    return {
        "title": "Revier der Orangen Katze XXL",
        "short": "5 - Kater XXL",
        "theme": "dusk",
        "worldW": world_w,
        "worldTopY": -650,
        "rain": False,
        "intro": "Abenddaemmerung! Fauch Kater & Elstern an - ohne Regen schenkt Fuchs Leckerli!",
        "plats": plats,
        "ladders": ladders,
        "trees": trees,
        "ropes": ropes,
        "wets": wets,
        "tufts": tufts,
        "items": items,
        "friends": friends,
        "orangeCats": orange_cats,
        "worms": worms,
        "beetles": beetles,
        "magpies": magpies,
        "hedgehogs": hedgehogs,
        "doors": [],
        "babies": [],
    }


def build_06_tiefgarage() -> dict:
    world_w = 16800
    plats, ladders, ropes, wets = [], [], [], []
    items, friends, orange_cats, vacbots, jets, doors, babies = [], [], [], [], [], [], []

    gaps = [(sec * 3280 + 2860, 130) for sec in range(4)]
    add_ground_segments(plats, wets, world_w, gaps, style=4)

    door_names = ["Keller", "Lager B", "Muell", "Heizung", "Trafo"]
    for sec in range(5):
        bx = sec * 3280
        # Autos + hohe Beton-Parkdecks + Ketten-Schwingen
        plats.append([bx + 310, 480, 210, 28, 4])
        plats.append([bx + 660, 480, 210, 28, 4])
        plats.append([bx + 920, 395, 280, 90, 4])
        ladders.append([bx + 960, 395, GROUND_Y, 44])
        plats.append([bx + 1240, 310, 310, 90, 4])
        # Garagenkette ueber den Saugroboter-Bereich!
        ropes.append([bx + 1680, 90, 200, 2])
        plats.append([bx + 1860, 310, 340, 90, 4])
        plats.append([bx + 2250, 225, 300, 90, 4])
        plats.append([bx + 2590, 395, 290, 90, 4])
        ladders.append([bx + 2640, 395, GROUND_Y, 44])

        # Unversperrte Irrtuer + leuchtendes AUSGANG>-Schild
        wrong_x = bx + 590
        doors.append([wrong_x, GROUND_Y, True, max(160, bx + 180), door_names[sec], GROUND_Y])
        doors.append([bx + 1390, 310, False, 0, "AUSGANG>", 310])
        doors.append([bx + 2730, 395, False, 0, "AUSGANG>", 395])

        # Gegner & tropfende Deckenrohre
        vacbots.append([bx + 1660, GROUND_Y, bx + 1480, bx + 2060])
        orange_cats.append([bx + 2350, GROUND_Y, bx + 2160, bx + 2580])
        jets.append([bx + 2060, 200, 240, 2800, 1150, sec * 500, True])

        items.append([bx + 415, 480, "milk"])
        items.append([bx + 1340, 310, "salmon"])
        items.append([bx + 2390, 225, "pet" if sec % 2 else "salmon"])
        if sec < 4:
            items.append([bx + 3140, GROUND_Y, "catmat"])

    friends.append([890, GROUND_Y, "duckling"])
    friends.append([1 * 3280 + 1340, 310, "snuggles"])
    friends.append([8120, GROUND_Y, "fox"])
    friends.append([3 * 3280 + 1950, 310, "duckling"])
    friends.append([14700, GROUND_Y, "snuggles"])

    babies.append([15500, GROUND_Y, 15100, 15950])
    items.append([16540, GROUND_Y, "catflap"])
    return {
        "title": "Abenteuer Tiefgarage XXL",
        "short": "6 - Tiefgarage",
        "theme": "garage",
        "worldW": world_w,
        "worldTopY": -600,
        "rain": False,
        "intro": "Tiefgarage P1-P40! Folge gruenen AUSGANG>-Schildern & spring ueber Saugroboter!",
        "plats": plats,
        "ladders": ladders,
        "ropes": ropes,
        "wets": wets,
        "items": items,
        "friends": friends,
        "orangeCats": orange_cats,
        "vacbots": vacbots,
        "jets": jets,
        "doors": doors,
        "babies": babies,
    }


def build_07_finale() -> dict:
    world_w = 17400
    plats, ladders, trees, ropes, wets, tufts = [], [], [], [], [], []
    items, friends, orange_cats, worms, beetles, magpies, hedgehogs, vacbots, jets, babies = [], [], [], [], [], [], [], [], [], []

    gaps = [(2360, 130), (3400 + 1220, 130), (2 * 3400 + 2360, 130), (3 * 3400 + 1220, 130)]
    add_ground_segments(plats, wets, world_w, gaps, style=0)

    for sec in range(5):
        bx = sec * 3400
        plats.append([bx + 360, 475, 220, 26, 1])
        plats.append([bx + 630, 390, 240, 26, 2])
        trees.append([bx + 1020, 60, GROUND_Y, 46, 230])
        plats.append([bx + 890, 60, 270, 24, 2])
        ropes.append([bx + 1320, -100, 210, 0])
        plats.append([bx + 1480, 160, 280, 24, 3])
        plats.append([bx + 1810, 250, 260, 24, 3])
        plats.append([bx + 2110, 340, 240, 24, 1])
        plats.append([bx + 2660, 475, 230, 26, 1])
        plats.append([bx + 2940, 390, 240, 26, 2])

        worms.append([bx + 820, GROUND_Y, bx + 720, bx + 980])
        beetles.append([bx + 1680, GROUND_Y, bx + 1560, bx + 1860])
        hedgehogs.append([bx + 2060, GROUND_Y, bx + 1940, bx + 2200])
        magpies.append([bx + 1720, -20, bx + 1460, bx + 2120])
        orange_cats.append([bx + 2900, GROUND_Y, bx + 2720, bx + 3180])
        tufts.append([bx + 490, GROUND_Y])
        jets.append([bx + 1350, GROUND_Y, 155, 2700, 1100, sec * 420, False])

        items.append([bx + 470, 475, "towel"])
        items.append([bx + 1020, 60, "salmon"])
        items.append([bx + 1610, 160, "milk"])
        items.append([bx + 1940, 250, "pet"])
        if sec < 4:
            items.append([bx + 3280, GROUND_Y, "catmat"])

    # Letzter Schrank-Turm ganz hoch ins Schlafkoerbchen!
    plats.append([16320, 300, 240, 26, 3])
    plats.append([16580, 215, 250, 26, 3])
    plats.append([16840, 130, 420, 32, 3])
    ladders.append([16360, 300, GROUND_Y, 46])

    babies.append([6920, GROUND_Y, 6500, 7250])
    babies.append([13850, GROUND_Y, 13450, 14250])

    friends.append([680, GROUND_Y, "fox"])
    friends.append([3820, GROUND_Y, "duckling"])
    friends.append([7480, GROUND_Y, "snuggles"])
    friends.append([10840, GROUND_Y, "fox"])
    friends.append([14450, GROUND_Y, "snuggles"])

    items.append([17120, 130, "basket"])
    return {
        "title": "Grosses Familien-Finale XXL",
        "short": "7 - Finale XXL",
        "theme": "garden",
        "worldW": world_w,
        "worldTopY": -800,
        "rain": True,
        "intro": "Das XXL Familien-Finale! Mit Fuchs, Kueken & Mr. Snuggles hoch in den Korb!",
        "plats": plats,
        "ladders": ladders,
        "trees": trees,
        "ropes": ropes,
        "wets": wets,
        "tufts": tufts,
        "items": items,
        "friends": friends,
        "orangeCats": orange_cats,
        "worms": worms,
        "beetles": beetles,
        "magpies": magpies,
        "hedgehogs": hedgehogs,
        "jets": jets,
        "doors": [],
        "babies": babies,
    }


def build_08_baumkronen() -> dict:
    world_w = 16600
    plats, trees, ropes, wets, tufts = [], [], [], [], []
    items, friends, worms, beetles, magpies, hedgehogs = [], [], [], [], [], []

    gaps = [(sec * 3260 + 2360, 130) for sec in range(4)]
    add_ground_segments(plats, wets, world_w, gaps, style=0)

    for sec in range(5):
        bx = sec * 3260
        # Doppel-Baumkronen-Weg hoch in den Wipfeln (-120..-320)!
        t1x = bx + 540
        t2x = bx + 1580
        t3x = bx + 2580
        trees.append([t1x, 120, GROUND_Y, 48, 240])
        plats.append([t1x - 140, 120, 300, 26, 2])
        plats.append([t1x + 200, 30, 260, 24, 2])
        # Schwing-Seil 1 hoch zwischen Baumkronen!
        ropes.append([t1x + 560, -180, 210, 0])
        plats.append([t1x + 710, 40, 280, 24, 2])
        trees.append([t2x, -80, GROUND_Y, 50, 250])
        plats.append([t2x - 140, -80, 320, 26, 2])
        # Schwing-Seil 2 zur zweiten Lichtung
        ropes.append([t2x + 320, -290, 210, 0])
        plats.append([t2x + 480, -40, 260, 24, 2])
        plats.append([t2x + 760, 50, 220, 24, 2])
        trees.append([t3x, 140, GROUND_Y, 46, 220])
        plats.append([t3x - 120, 140, 280, 24, 2])

        # Kaefer-Sprungpfad am Boden + Wurm-Lichtung
        beetles.append([bx + 820, GROUND_Y, bx + 700, bx + 980])
        worms.append([bx + 1140, GROUND_Y, bx + 1020, bx + 1320])
        worms.append([bx + 2020, GROUND_Y, bx + 1900, bx + 2200])
        hedgehogs.append([bx + 2860, GROUND_Y, bx + 2720, bx + 2980])
        magpies.append([t2x + 220, -190, t2x - 80, t2x + 520])
        tufts.append([bx + 360, GROUND_Y])

        items.append([t1x + 320, 30, "salmon"])
        items.append([t2x + 20, -80, "milk" if sec % 2 == 0 else "salmon"])
        items.append([t2x + 600, -40, "pet"])
        if sec < 4:
            items.append([bx + 3120, GROUND_Y, "catmat"])

    friends.append([440, GROUND_Y, "snuggles"])
    friends.append([4220, GROUND_Y, "duckling"])
    friends.append([7540, GROUND_Y, "fox"])
    friends.append([10820, GROUND_Y, "snuggles"])
    friends.append([14100, GROUND_Y, "duckling"])

    items.append([16360, GROUND_Y, "catflap"])
    return {
        "title": "Baumkronen & Wurm-Wiese",
        "short": "8 - Baumkronen",
        "theme": "forest",
        "worldW": world_w,
        "worldTopY": -850,
        "rain": False,
        "intro": "Ab in die Baumwipfel! Klettere hoch, schwing von Seil zu Seil & fang Wuermer!",
        "plats": plats,
        "trees": trees,
        "ropes": ropes,
        "wets": wets,
        "tufts": tufts,
        "items": items,
        "friends": friends,
        "worms": worms,
        "beetles": beetles,
        "magpies": magpies,
        "hedgehogs": hedgehogs,
        "doors": [],
        "babies": [],
    }


def build_09_dachboden() -> dict:
    world_w = 15400
    plats, ladders, ropes = [], [], []
    items, friends, orange_cats, beetles, magpies, vacbots = [], [], [], [], [], []

    plats.append([0, GROUND_Y, world_w, 160, 2])

    # Stark vertikale Balkentuerme & Dachschraegen-Seile bis y = -680!
    for sec in range(5):
        bx = sec * 3020
        build_stair(plats, bx + 280, GROUND_Y, 4, 210, 220, 88, 2)
        # Turmebene auf y = 208
        plats.append([bx + 1140, 208, 280, 26, 2])
        ladders.append([bx + 1360, -140, 208, 46])
        plats.append([bx + 1280, -140, 300, 26, 2])
        # Hoher Balken-Sprung / Seil auf -300!
        ropes.append([bx + 1680, -390, 210, 0])
        plats.append([bx + 1860, -160, 290, 26, 2])
        build_stair(plats, bx + 2180, -160, 3, 210, 220, 88, 3)
        plats.append([bx + 2780, -424, 260, 26, 3])
        ladders.append([bx + 2820, -424, GROUND_Y, 48])

        vacbots.append([bx + 860, GROUND_Y, bx + 650, bx + 1150])
        beetles.append([bx + 1220, 208, bx + 1160, bx + 1400])
        magpies.append([bx + 1780, -290, bx + 1520, bx + 2120])
        orange_cats.append([bx + 2200, GROUND_Y, bx + 1950, bx + 2580])

        items.append([bx + 1220, 208, "milk"])
        items.append([bx + 1430, -140, "salmon"])
        items.append([bx + 2000, -160, "pet" if sec % 2 == 0 else "salmon"])
        items.append([bx + 2900, -424, "salmon"])
        if sec < 4:
            items.append([bx + 2940, GROUND_Y, "catmat"])

    friends.append([480, GROUND_Y, "snuggles"])
    friends.append([1 * 3020 + 1240, 208, "fox"])
    friends.append([7150, GROUND_Y, "duckling"])
    friends.append([3 * 3020 + 1380, -140, "snuggles"])
    friends.append([13200, GROUND_Y, "fox"])

    # Dachfenster-Korb hoch im Giebel!
    build_stair(plats, 14650, GROUND_Y, 4, 210, 160, 88, 3)
    plats.append([15080, 120, 280, 28, 3])
    ladders.append([15100, 120, 208, 44])
    items.append([15220, 120, "basket"])

    return {
        "title": "Dachboden & Balken-Turm",
        "short": "9 - Dachboden",
        "theme": "attic",
        "worldW": world_w,
        "worldTopY": -950,
        "rain": False,
        "intro": "Hoch auf den Dachboden! Nutz Mr. Snuggles' Raeuberleiter & schwing am Seil!",
        "plats": plats,
        "ladders": ladders,
        "ropes": ropes,
        "items": items,
        "friends": friends,
        "orangeCats": orange_cats,
        "beetles": beetles,
        "magpies": magpies,
        "vacbots": vacbots,
        "doors": [],
        "babies": [],
    }


def build_10_waschkeller() -> dict:
    world_w = 16000
    plats, ladders, ropes, wets = [], [], [], []
    items, friends, orange_cats, beetles, vacbots, jets, doors = [], [], [], [], [], [], []

    gaps = [(sec * 3160 + 2460, 130) for sec in range(4)]
    add_ground_segments(plats, wets, world_w, gaps, style=4)

    cellar_doors = ["Heizraum", "Oeltank", "Werkbank", "Regal", "Schacht"]
    for sec in range(5):
        bx = sec * 3160
        plats.append([bx + 360, 475, 240, 26, 2])
        plats.append([bx + 660, 390, 260, 26, 2])
        # Waescheleine zum Schwingen ueber tropfende Rohre!
        ropes.append([bx + 1040, 140, 190, 1])
        plats.append([bx + 1200, 360, 320, 26, 2])
        ladders.append([bx + 1230, 360, GROUND_Y, 44])
        plats.append([bx + 1580, 275, 290, 26, 2])
        ropes.append([bx + 2000, 70, 195, 1])
        plats.append([bx + 2160, 300, 320, 26, 2])
        plats.append([bx + 2750, 475, 250, 26, 2])

        # Falsche Kellertuer + AUSGANG>
        doors.append([bx + 540, GROUND_Y, True, max(160, bx + 180), cellar_doors[sec], GROUND_Y])
        doors.append([bx + 1720, 275, False, 0, "AUSGANG>", 275])
        doors.append([bx + 2340, 300, False, 0, "AUSGANG>", 300])

        # Tropfende Deckenrohre, Saugroboter & Kaefer
        jets.append([bx + 1040, 120, 440, 2700, 1100, sec * 350, True])
        jets.append([bx + 1980, 120, 440, 2500, 1050, sec * 600, True])
        vacbots.append([bx + 1480, GROUND_Y, bx + 1320, bx + 1880])
        beetles.append([bx + 2100, GROUND_Y, bx + 1960, bx + 2320])
        orange_cats.append([bx + 2900, GROUND_Y, bx + 2760, bx + 3100])

        items.append([bx + 480, 475, "towel"])
        items.append([bx + 1360, 360, "salmon"])
        items.append([bx + 1720, 275, "milk"])
        items.append([bx + 2860, 475, "pet"])
        if sec < 4:
            items.append([bx + 3040, GROUND_Y, "catmat"])

    friends.append([840, GROUND_Y, "duckling"])
    friends.append([4220, GROUND_Y, "fox"])
    friends.append([2 * 3160 + 2260, 300, "snuggles"])
    friends.append([10820, GROUND_Y, "duckling"])
    friends.append([14180, GROUND_Y, "snuggles"])

    items.append([15760, GROUND_Y, "catflap"])
    return {
        "title": "Waschkeller & Tropf-Rohre",
        "short": "10 - Waschkeller",
        "theme": "laundry",
        "worldW": world_w,
        "worldTopY": -650,
        "rain": False,
        "intro": "Waschkeller! Schwing an der Waescheleine ueber tropfende Rohre & Saugroboter!",
        "plats": plats,
        "ladders": ladders,
        "ropes": ropes,
        "wets": wets,
        "items": items,
        "friends": friends,
        "orangeCats": orange_cats,
        "beetles": beetles,
        "vacbots": vacbots,
        "jets": jets,
        "doors": doors,
        "babies": [],
    }


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    specs = [
        ("04_regengarten.json", build_04_regen()),
        ("05_orangenes_revier.json", build_05_revier()),
        ("06_tiefgarage.json", build_06_tiefgarage()),
        ("07_familien_finale.json", build_07_finale()),
        ("08_baumkronen_wurmwiese.json", build_08_baumkronen()),
        ("09_dachboden_turm.json", build_09_dachboden()),
        ("10_waschkeller_rohre.json", build_10_waschkeller()),
    ]
    for fname, data in specs:
        validate_level(fname, data)
        out_path = os.path.join(OUT_DIR, fname)
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print("ALL_7_XXL_DLC_VALID")


if __name__ == "__main__":
    raise SystemExit(main())
