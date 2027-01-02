-- Lola-Kart 3D · Katzbalgerei: Wer kann was? Zwei Angriffe je Figur, dazu Tempo und Gewicht. Regeln: game_kampf.lua
--
-- Angriff: name, short (Knopf), wind / act / rec = Ausholen, Treffen, Erholen (Sekunden)
--   reach, dy, tall     Trefferflaeche vor der Figur: Weite, Hoehe der Mitte ueber dem Boden, halbe Hoehe
--   dmg, kx, ky, stun   Schaden, Rueckstoss (negativ kx = zieht heran), wie lange der Getroffene taumelt
--   hits                so oft trifft derselbe Schlag nacheinander
--   dash, hop           eigener Satz nach vorn und nach oben       both = trifft auch hinten
--   shot                Geschoss statt Schlag: art, x, y (Startpunkt vor und ueber den Fuessen), v, vy, g (Schwerkraft), life, r, bounce, back (kommt zurueck)
--   loop                Bilder 2 und 3 wechseln so oft je Sekunde (Wirbel, Saugen)
--   recoil, cd          Rueckstoss auf den Schuetzen, Pause bis zum naechsten Mal
--   air = { x, y }      Rueckstoss in der Luft: nach hinten und nach oben, statt recoil
return function(G)
  local M = {}
  G.PARTY.MOVES = M

  M.lola = { speed = 56, weight = 1,
    { name = "Krallenwirbel", short = "Krallen", wind = 0.07, act = 0.27, rec = 0.12, reach = 13, dy = 11, tall = 9, dmg = 5, hits = 3, kx = 36, ky = -14, stun = 0.16, word = "RATSCH!" },
    { name = "Wollknäuel", short = "Wolle", wind = 0.16, act = 0.05, rec = 0.18, cd = 1.6, dmg = 10, kx = -95, ky = -45, stun = 0.35, word = "SCHNURR!",
      shot = { art = "yarn", v = 78, vy = -20, g = 190, life = 1.5, r = 5, bounce = 0.6 } } }
  M.snuggles = { speed = 52, weight = 1,
    { name = "Langbein-Tritt", short = "Tritt", wind = 0.13, act = 0.12, rec = 0.2, reach = 18, dy = 11, tall = 7, dmg = 9, kx = 74, ky = -40, stun = 0.25, word = "GESTATTEN!" },
    { name = "Zylinderwurf", short = "Zylinder", wind = 0.16, act = 0.05, rec = 0.2, cd = 1.7, dmg = 7, kx = 55, ky = -35, stun = 0.25, word = "CHAPEAU!",
      shot = { art = "hat", v = 105, vy = 0, g = 0, life = 1.3, r = 6, back = true } } }
  M.fox = { speed = 63, weight = 0.92,
    { name = "Kick-Kombo", short = "Kicks", wind = 0.07, act = 0.24, rec = 0.13, reach = 16, dy = 11, tall = 9, dmg = 6, hits = 2, kx = 52, ky = -22, stun = 0.2, word = "ZACK!" },
    { name = "Drehkick", loop = 14, short = "Drehkick", wind = 0.1, act = 0.3, rec = 0.22, cd = 1.1, reach = 15, dy = 11, tall = 10, dmg = 12, both = true, dash = 105, hop = -55, kx = 95, ky = -60, stun = 0.3, word = "WUSCH!" } }
  M.duck = { speed = 47, weight = 1.05,
    { name = "Riesenknarre", short = "Knarre", wind = 0.24, act = 0.06, rec = 0.26, cd = 1.5, dmg = 11, kx = 84, ky = -45, stun = 0.3, recoil = 85, air = { 135, 45 }, word = "QUIETSCH!",
      shot = { art = "ducky", x = 19, y = 11, v = 150, vy = -12, g = 45, life = 1.2, r = 5.5, bounce = 0.5 } },
    { name = "Königliches Zepter", short = "Zepter", wind = 0.2, act = 0.12, rec = 0.22, reach = 18, dy = 13, tall = 12, dmg = 14, kx = 72, ky = -75, stun = 0.3, word = "MAJESTÄT!" } }
  M.orange = { speed = 49, weight = 1.15,
    { name = "Schwanzfeger", loop = 12, short = "Schwanz", wind = 0.12, act = 0.16, rec = 0.18, reach = 17, dy = 3, tall = 6, both = true, dmg = 8, kx = 22, ky = -70, stun = 0.5, word = "HOPPLA!" },
    { name = "Lachswurf", short = "Lachs", wind = 0.2, act = 0.05, rec = 0.22, cd = 1.6, dmg = 13, kx = 80, ky = -50, stun = 0.3, word = "PLATSCH!",
      shot = { art = "salmon", v = 88, vy = -72, g = 210, life = 1.8, r = 6.5 } } }
  M.baby = { speed = 47, weight = 0.9,
    { name = "Topfdeckelwurf", short = "Deckel", wind = 0.14, act = 0.05, rec = 0.18, cd = 1.6, dmg = 9, kx = 66, ky = -40, stun = 0.3, word = "KLONG!",
      shot = { art = "lidfly", v = 122, vy = 0, g = 0, life = 1.5, r = 6, back = true, bounce = 1 } },
    { name = "Bratenwender", short = "Wender", wind = 0.12, act = 0.12, rec = 0.18, reach = 16, dy = 12, tall = 11, dmg = 10, kx = 30, ky = -112, stun = 0.35, word = "GEWENDET!" } }
  M.dobby = { speed = 55, weight = 1.1,
    { name = "Saugkraft Stufe Max", loop = 9, short = "Saugen", wind = 0.12, act = 0.55, rec = 0.18, cd = 1.0, reach = 34, dy = 9, tall = 12, dmg = 3, hits = 5, kx = -48, ky = -6, stun = 0.12, word = "WRUUUM!" },
    { name = "Sockenwurf", short = "Socke", wind = 0.14, act = 0.05, rec = 0.18, cd = 1.4, dmg = 12, kx = 66, ky = -40, stun = 0.6, word = "MÜFFEL!",
      shot = { art = "sock", v = 98, vy = -45, g = 170, life = 1.6, r = 5.5 } } }
  M.peng_m = { speed = 61, weight = 1,
    { name = "Ellenbogen", short = "Ellbogen", wind = 0.06, act = 0.1, rec = 0.11, reach = 14, dy = 14, tall = 8, dmg = 11, kx = 70, ky = -30, stun = 0.2, word = "VERZEIHUNG!" },
    { name = "Fliegendes Knie", short = "Knie", wind = 0.1, act = 0.26, rec = 0.22, cd = 1.0, reach = 12, dy = 11, tall = 10, dmg = 15, dash = 118, hop = -72, kx = 78, ky = -78, stun = 0.3, word = "OSSS!" } }
  M.peng_f = { speed = 63, weight = 0.93,
    { name = "Teep-Tritt", short = "Teep", wind = 0.09, act = 0.12, rec = 0.15, reach = 16, dy = 10, tall = 7, dmg = 7, kx = 86, ky = -26, stun = 0.22, word = "ABSTAND!" },
    { name = "Eis-Pirouette", loop = 14, short = "Pirouette", wind = 0.09, act = 0.38, rec = 0.2, cd = 1.2, reach = 14, dy = 11, tall = 11, dmg = 6, hits = 2, both = true, dash = 72, hop = -48, kx = 60, ky = -52, stun = 0.26, word = "GLITZER!" } }
  M.girl = { speed = 59, weight = 0.92,
    { name = "Kettenfaust", short = "Fäuste", wind = 0.05, act = 0.36, rec = 0.12, reach = 13, dy = 12, tall = 9, dmg = 3, hits = 4, kx = 20, ky = -10, stun = 0.16, word = "HIIIA!" },
    { name = "Fliegender Wirbelkick", loop = 14, short = "Wirbel", wind = 0.1, act = 0.32, rec = 0.2, cd = 1.1, reach = 16, dy = 12, tall = 10, dmg = 12, both = true, dash = 84, hop = -92, kx = 84, ky = -66, stun = 0.3, word = "WATAAA!" } }
  M.boy = { speed = 57, weight = 0.95,
    { name = "Schienbeintritt", short = "Tritt", wind = 0.07, act = 0.1, rec = 0.15, reach = 14, dy = 4, tall = 6, dmg = 8, kx = 24, ky = -16, stun = 0.5, word = "AUTSCH!" },
    { name = "Ballschuss", short = "Schuss", wind = 0.15, act = 0.05, rec = 0.18, cd = 1.3, dmg = 10, kx = 82, ky = -45, stun = 0.28, word = "TOOOR!",
      shot = { art = "ball", x = 11, y = 5, v = 132, vy = -38, g = 170, life = 1.7, r = 5, bounce = 0.75 } } }
  M.owl = { speed = 51, weight = 1.02,
    { name = "Gitarrensolo", short = "Solo", wind = 0.13, act = 0.14, rec = 0.2, reach = 18, dy = 12, tall = 11, dmg = 11, kx = 66, ky = -62, stun = 0.3, word = "RIFF!" },
    { name = "Bugwurf", short = "Bug", wind = 0.16, act = 0.05, rec = 0.19, cd = 1.6, dmg = 7, kx = 28, ky = -24, stun = 0.75, word = "FEHLER 404!",
      shot = { art = "bug", v = 84, vy = -30, g = 150, life = 1.9, r = 5.5, bounce = 0.35 } } }
  M.unicorn = { speed = 54, weight = 1,
    { name = "Nein-Stempel", short = "Stempel", wind = 0.16, act = 0.12, rec = 0.2, reach = 17, dy = 12, tall = 11, dmg = 12, kx = 48, ky = -58, stun = 0.4, word = "ABGELEHNT!" },
    { name = "Ringwurf", short = "Ring", wind = 0.13, act = 0.05, rec = 0.18, cd = 1.5, dmg = 8, kx = -58, ky = -34, stun = 0.3, word = "VOLLTREFFER!",
      shot = { art = "ring", v = 112, vy = 0, g = 0, life = 1.3, r = 6, back = true } } }
  M.ferret = { speed = 62, weight = 0.9,
    { name = "Turbinenwirbel", short = "Turbine", wind = 0.08, act = 0.36, rec = 0.14, reach = 15, dy = 12, tall = 10, dmg = 3, hits = 4, kx = 24, ky = -12, stun = 0.16, word = "WUSCH!" },
    { name = "Gegenwind", short = "Wind", wind = 0.14, act = 0.05, rec = 0.18, cd = 1.4, dmg = 6, kx = 112, ky = -44, stun = 0.26, word = "GEGENWIND!",
      shot = { art = "gust", v = 118, vy = 0, g = 0, life = 0.9, r = 7 } } }

  --- Eigenschaften der Figur drv
  function M.of(drv) return M[G.DRIVERS[drv] and G.DRIVERS[drv].id] or M.lola end
end
