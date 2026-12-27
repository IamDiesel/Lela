-- Lola-Kart 3D · Licht und Himmelsfarben je Uhrzeit. Dazwischen mischt render/atmosphere.lua.
--
--   light    Farbe des Lichts auf der Strecke, 1 = so hell wie gemalt
--   land     dasselbe fuer die Landschaft am Horizont
--   stars    Sterne, halo = Lichthof um Sonne oder Mond
--   haze     Dunst in der Ferne, dense = hoechste Deckung
return {
  { h = 6.0,  zenith = { 0.22, 0.32, 0.58 }, horizon = { 0.93, 0.70, 0.62 }, glow = { 1.00, 0.66, 0.42 }, light = { 0.78, 0.70, 0.74 }, land = { 0.66, 0.60, 0.68 },
    haze = { 0.84, 0.70, 0.68 }, dense = 0.50, lit = { 1.00, 0.78, 0.68 }, dark = { 0.54, 0.48, 0.62 }, disc = { 1.00, 0.80, 0.52 }, halo = 0.85, stars = 0.10 },
  { h = 7.5,  zenith = { 0.30, 0.52, 0.82 }, horizon = { 0.96, 0.86, 0.74 }, glow = { 1.00, 0.84, 0.58 }, light = { 0.98, 0.90, 0.80 }, land = { 0.92, 0.88, 0.84 },
    haze = { 0.92, 0.86, 0.78 }, dense = 0.42, lit = { 1.00, 0.93, 0.84 }, dark = { 0.66, 0.66, 0.76 }, disc = { 1.00, 0.93, 0.74 }, halo = 0.75, stars = 0.0 },
  { h = 10.0, zenith = { 0.16, 0.47, 0.86 }, horizon = { 0.76, 0.89, 0.96 }, glow = { 1.00, 0.97, 0.86 }, light = { 1.00, 0.98, 0.94 }, land = { 1.00, 1.00, 0.98 },
    haze = { 0.76, 0.87, 0.94 }, dense = 0.22, lit = { 1.00, 1.00, 1.00 }, dark = { 0.68, 0.74, 0.84 }, disc = { 1.00, 0.98, 0.86 }, halo = 0.60, stars = 0.0 },
  { h = 14.5, zenith = { 0.12, 0.44, 0.86 }, horizon = { 0.74, 0.89, 0.97 }, glow = { 1.00, 0.97, 0.88 }, light = { 1.00, 1.00, 1.00 }, land = { 1.00, 1.00, 1.00 },
    haze = { 0.74, 0.87, 0.95 }, dense = 0.20, lit = { 1.00, 1.00, 1.00 }, dark = { 0.68, 0.74, 0.84 }, disc = { 1.00, 0.98, 0.86 }, halo = 0.60, stars = 0.0 },
  { h = 17.0, zenith = { 0.22, 0.42, 0.76 }, horizon = { 0.98, 0.82, 0.58 }, glow = { 1.00, 0.78, 0.42 }, light = { 1.04, 0.90, 0.74 }, land = { 1.00, 0.86, 0.72 },
    haze = { 0.98, 0.82, 0.62 }, dense = 0.36, lit = { 1.00, 0.90, 0.74 }, dark = { 0.66, 0.60, 0.68 }, disc = { 1.00, 0.88, 0.58 }, halo = 0.90, stars = 0.0 },
  { h = 18.5, zenith = { 0.20, 0.24, 0.54 }, horizon = { 0.98, 0.56, 0.34 }, glow = { 1.00, 0.58, 0.22 }, light = { 0.98, 0.72, 0.58 }, land = { 0.82, 0.60, 0.56 },
    haze = { 0.94, 0.58, 0.44 }, dense = 0.42, lit = { 1.00, 0.64, 0.46 }, dark = { 0.48, 0.32, 0.50 }, disc = { 1.00, 0.70, 0.34 }, halo = 1.00, stars = 0.05 },
  { h = 19.6, zenith = { 0.08, 0.11, 0.32 }, horizon = { 0.62, 0.34, 0.44 }, glow = { 0.94, 0.44, 0.28 }, light = { 0.56, 0.48, 0.62 }, land = { 0.42, 0.36, 0.52 },
    haze = { 0.44, 0.32, 0.46 }, dense = 0.42, lit = { 0.70, 0.42, 0.46 }, dark = { 0.24, 0.20, 0.38 }, disc = { 1.00, 0.56, 0.30 }, halo = 0.80, stars = 0.45 },
  { h = 21.0, zenith = { 0.02, 0.04, 0.15 }, horizon = { 0.12, 0.17, 0.36 }, glow = { 0.42, 0.50, 0.72 }, light = { 0.36, 0.42, 0.66 }, land = { 0.24, 0.29, 0.48 },
    haze = { 0.11, 0.15, 0.31 }, dense = 0.46, lit = { 0.34, 0.40, 0.58 }, dark = { 0.09, 0.12, 0.24 }, disc = { 0.98, 0.97, 0.90 }, halo = 0.42, stars = 1.0 },
}
