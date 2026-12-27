-- Lola-Kart 3D · Strecke 11 "Tierarztpraxis Dr. Pfote": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS inklusive der generischen Track-Hooks:
--   build, loadAssets, unloadAssets, update (Rundenwechsel, Bello, Leckerli-Glas, Waage, Dr. Pfote,
--   Laufbaender, Patient des Tages), camLim, skyClear, zoneNames, zoneCallouts, launchTxt, hudCol, padCol,
--   drawDecorWorld, drawDecorScreen, drawMinimapDecor
--
-- Fahrer-Sprueche fuer diese Strecke liefert G.trackQuip(drvIdx, key, fallback).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function Z11() return G.Z11 or {} end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 11, name = "Tierarztpraxis", short = "Tierarzt", gantry = "PRAXIS DR. PFOTE",
    laps = { 2, 2, 3 },   -- lange Runde; bei 2 Runden bringt das Finale alle Ereignisse zusammen
    sun = { 0.30, 0.90, -0.30, 0.18 },   -- Richtung zum Licht x, y, z und Staerke
    boostTxt = "PRAXIS-TURBO!!", startTxt = "Raus aus der Transportbox!",
    stallTxt = "Am Behandlungstisch festgekrallt!", puddleTxt = "Wassernapf umgekippt! Nasse Pfoten!",
    iceTxt = "Frisch gewischt! Rutschpartie!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "VOM TISCH GESPRUNGEN! SCHIRM AUF!",
    camLim = { xMax = 616.0, zMax = 556.0, yMin = 3.0, yMax = 88.0 },
    -- Kamera fuer das Menue-Vorschaubild (core/dev_shot.lua): Katzenstation mit Kratzbaum
    previewCam = { cx = 40, cy = 44, cz = 160, lx = 80, ly = 10, lz = 300, fov = 258 },
    skyClear = { 236, 242, 240 },
    hudCol = { 120, 206, 184 },
    padCol = { 70, 196, 170 },
    zoneNames = {
      "WINDFANG", "WARTEZIMMER", "EMPFANG", "FLUR", "BEHANDLUNG", "SPRUNG", "OP-KEHRE",
      "APOTHEKE", "HUNDEPHYSIO", "ROENTGEN", "KATZENSTATION",
    },
    zoneCallouts = {
      [2] = "WARTEZIMMER! LEISE... BELLO SCHLAEFT!",
      [3] = "EMPFANG! AM TRESEN STEHT DAS LECKERLI-GLAS...",
      [4] = "FLUR! VORSICHT, VIELLEICHT NASS!",
      [5] = "BEHANDLUNG! RAUF AUF DEN TISCH!",
      [6] = "ABSPRUNG! SCHIRM AUF!",
      [7] = "OP-KEHRE! BREMSEN ODER DRIFTEN!",
      [8] = "APOTHEKE! UEBERS REGAL - OHNE GELAENDER!",
      [9] = "HUNDEPHYSIO! AB AUFS LAUFBAND!",
      [10] = "ROENTGEN! ALLES DURCHSICHTIG!",
      [11] = "KATZENSTATION! ALLE FEUERN DICH AN!",
    },
    build = function() G.buildVet3D() end,
    loadAssets = function() if G.Z11 then G.Z11.loadAssets() end end,
    unloadAssets = function() if G.Z11 then G.Z11.unloadAssets() end end,
    update = function(dt, now, pl) if Z11().update then Z11().update(dt, now, pl) end end,
    drawDecorWorld = function(now) if Z11().drawDecorWorld then Z11().drawDecorWorld(now) end end,
    pushMeshes = function(now, near) Z11().pushMeshes(now, near) end,
    drawDecorScreen = function(now) if Z11().drawDecorScreen then Z11().drawDecorScreen(now) end end,
    drawMinimapDecor = function() if Z11().drawMinimapDecor then Z11().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel:
  --   start, pass{}, boost, jump (Tisch-Absprung), stall, wall, puddle (Wassernapf), ice (gewischter
  --   Flur), bark (Bello), jar (Glas umgestossen), treat (Leckerli), scale (Waage), thermo (Dr. Pfote
  --   mit Thermometer in Sicht), thermoHit/thermoOk, net (Dr. Pfote mit Kescher), netHit/netOk,
  --   beltFwd/beltBack (Laufband mit/gegen Fahrtrichtung), parrotHit/parrotOk, hamsterHit/hamsterOk,
  --   turtleHit/turtleOk, door (Tuer offen in Runde 3), win, lose
  local QUIPS = {
    lola = {
      start = "Tierarzt? Ich? Niemals! Nichts wie raus!",
      pass = { "Fluchtweg frei!", "Mich kriegt keiner in die Box!", "Schneller als jede Spritze!" },
      boost = "FLUCHT-TURBO!", jump = "VOM TISCH! WIE IMMER!",
      stall = "Krallen im Linoleum...", wall = "Autsch, die Praxiswand!",
      puddle = "Nasse Pfoten! Igitt!", ice = "Frisch gewischt?! Wer macht sowas?!",
      bark = "WUFF?! Der Hund ist wach!", jar = "Ups. Glas runtergeworfen. Mit Absicht.",
      treat = "Leckerli! Die Flucht hat sich gelohnt!", scale = "4,2 kg?! Das ist alles Fell!",
      thermo = "Fieber messen?! Bei MIR?! Niemals!",
      thermoHit = "PIEKS! 38,5 - ich muss SOFORT raus!", thermoOk = "Am Thermometer vorbei!",
      net = "Dr. Pfote mit dem Kescher! LAUF!",
      netHit = "Im Kescher! ... und wieder raus!", netOk = "Kescher daneben! Haha!",
      beltFwd = "Laufband-Turbo! Danke, Doc!", beltBack = "Das Band laeuft rueckwaerts?! Andere Spur!",
      parrotHit = "Federn im Mund! Pfui!", parrotOk = "Den Papagei hol ich mir spaeter...",
      hamsterHit = "Die Kugel hat mich erwischt!", hamsterOk = "Ueber den Hamster gesprungen!",
      turtleHit = "Die Schildkroete war schneller?!", turtleOk = "Vorbei an der Schildkroete!",
      door = "DIE TUER! FREIHEIT, ICH KOMME!",
      win = "Entkommen! Ohne Impfung!", lose = "Zurueck in die Transportbox...",
    },
    snuggles = {
      start = "Mit langen Beinen schnell zur Tuer!",
      pass = { "Langbein-Flucht!", "Ein Schritt, und weg!", "Tschuess, Wartezimmer!" },
      boost = "LANGBEIN-FLUCHT-TURBO!", jump = "SPAGAT VOM TISCH!",
      stall = "Die Beine verheddert!", wall = "Autsch, zu lange Beine!",
      puddle = "Nasse Beine, alle vier!", ice = "Rutschige Beine!",
      bark = "Huch, ein Hund! Beine in die Hand!", jar = "Mit dem Bein umgestossen, ehrlich!",
      treat = "Leckerli im Vorbeigehen!", scale = "5,1 kg?! Das sind nur die Beine!",
      thermo = "Ein Thermometer fuer meine langen Beine?",
      thermoHit = "Thermometer am Bein!", thermoOk = "Drueber gestiegen!",
      net = "Der Kescher ist zu klein fuer mich!",
      netHit = "Beine im Kescher!", netOk = "Mit langen Schritten raus!",
      beltFwd = "Laufband! Lange Schritte!", beltBack = "Rueckwaerts? Meine Beine verknoten sich!",
      parrotHit = "Papagei auf dem Kopf!", parrotOk = "Papagei ueberschritten!",
      hamsterHit = "Kugel gegen Bein!", hamsterOk = "Ueber die Kugel gestiegen!",
      turtleHit = "Ueber die Schildkroete gestolpert!", turtleOk = "Elegant vorbei!",
      door = "Tuer offen! Lange Schritte!",
      win = "Mit langen Beinen in die Freiheit!", lose = "Die Beine waren zu muede...",
    },
    fox = {
      start = "Ein Fuchs beim Tierarzt? Nicht mit mir!",
      pass = { "Fuchsschlau zur Tuer!", "Hinterausgang, ich komme!", "Ich kenne jeden Fluchtweg!" },
      boost = "FUCHS-FLUCHT!", jump = "FUCHSSPRUNG VOM TISCH!",
      stall = "Kurz die Akte gelesen...", wall = "Die Wand war schlauer.",
      puddle = "Nasse Lunte!", ice = "Glatt wie ein Fuchsfell!",
      bark = "Ein Hund! Bloss weg!", jar = "Glas geschickt gepluendert!",
      treat = "Leckerli stibitzt!", scale = "6,3 kg? Alles Muskeln!",
      thermo = "Ein Thermometer? Fuer einen Fuchs?",
      thermoHit = "Gemessen... aber nicht gefangen!", thermoOk = "Ausgefuchst!",
      net = "Ein Kescher? Klassisch.",
      netHit = "Erwischt... fuer zwei Sekunden!", netOk = "Fuchsschlau ausgewichen!",
      beltFwd = "Fuchs auf dem Laufband!", beltBack = "Rueckwaerts? Ich nehm die andere Spur.",
      parrotHit = "Der Vogel hat mich ausgetrickst!", parrotOk = "Papagei ignoriert.",
      hamsterHit = "Snack in der Kugel... autsch!", hamsterOk = "Kugel umgangen!",
      turtleHit = "Von der Schildkroete erwischt?!", turtleOk = "Langsamer Gegner.",
      door = "Die Tuer! Fuchsbau, ich komme!",
      win = "Fuchsschlau entkommen!", lose = "Diesmal hat mich die Praxis erwischt.",
    },
    duck = {
      start = "Quak! Ich brauch keinen Tierarzt!",
      pass = { "Quak! Watschel-Flucht!", "Platz fuer die Hoheit!", "Quak quak, tschuess!" },
      boost = "QUAK-FLUCHT-TURBO!", jump = "QUAK! ICH FLIEGE VOM TISCH!",
      stall = "Quak... festgewatschelt!", wall = "Quak! Harte Wand!",
      puddle = "Quak! Endlich Wasser!", ice = "Quak! Rutschig wie ein Teich im Winter!",
      bark = "QUAK! Ein Hund!", jar = "Quak! Hoppla, das Glas!",
      treat = "Quak! Leckerli fuer Enten?", scale = "1,2 kg! Federleicht, quak!",
      thermo = "Quak! Fieber hab ich nur beim Baden!",
      thermoHit = "Quak! 38,5 Grad!", thermoOk = "Quak! Davongewatschelt!",
      net = "QUAK! Ein Kescher! Wie am Teich!",
      netHit = "Quak! Im Netz!", netOk = "Quak! Durch die Maschen!",
      beltFwd = "Quak! Watschel-Turbo!", beltBack = "Quak?! Ich watschel rueckwaerts!",
      parrotHit = "Quak! Vogel gegen Vogel!", parrotOk = "Quak, Kollege!",
      hamsterHit = "Quak! Kugel!", hamsterOk = "Quak! Drueber!",
      turtleHit = "Quak! Die Schildkroete!", turtleOk = "Quak! Vorbei!",
      door = "Quak! Die Tuer! Zum Teich!",
      win = "Majestaetisch entkommen!", lose = "Quak... zurueck ins Wartezimmer.",
    },
    orange = {
      start = "TIERARZT?! ICH HAU AB! GAS!",
      pass = { "Aus dem Weg!", "MRAAOW! Fluchtmodus!", "Die Tuer gehoert MIR!" },
      boost = "PANIK-TURBO!!", jump = "VOM TISCH! WIE EIN LOEWE!",
      stall = "Wer hat mich festgehalten?!", wall = "DIE WAND WAR VORHIN NICHT DA!",
      puddle = "WASSER! MEIN ERZFEIND!", ice = "WARUM IST DER BODEN WEG?!",
      bark = "HUND! HUND! HUND!", jar = "GLAS RUNTER! MEINS!",
      treat = "ALLE LECKERLI GEHOEREN MIR!", scale = "8,9 kg?! DIE WAAGE LUEGT!",
      thermo = "THERMOMETER! NEIN! NIEMALS! WEG!",
      thermoHit = "MRAAOW! WO HAT DIE MICH GEPIEKST?!", thermoOk = "HA! NICHT MIT MIR!",
      net = "KESCHER!! LAUF, ORANGE, LAUF!",
      netHit = "NETZ! ICH BIN EIN FISCH?!", netOk = "ZU LANGSAM, DOKTOR!",
      beltFwd = "WIESO GEHT DER BODEN MIT?!", beltBack = "DER BODEN LAEUFT WEG!!",
      parrotHit = "VOGEL! MEINS! ... AUTSCH!", parrotOk = "Komm her, Vogel!",
      hamsterHit = "SNACK GREIFT AN!", hamsterOk = "Spaeter, Hamster!",
      turtleHit = "DIE SCHILDKROETE HAT MICH UEBERHOLT?!", turtleOk = "Langweilig!",
      door = "TUER OFFEN! FREIHEIT! FUTTER!",
      win = "ENTKOMMEN! UND JETZT ESSEN!", lose = "Gehirnzelle... beim Tierarzt vergessen...",
    },
    baby = {
      start = "Doktor spielen? Nein, weglaufen!",
      pass = { "Hihi! Tschuess Doktor!", "Brumm! Baby-Flucht!", "Gugu! Schneller!" },
      boost = "SCHNULLER-FLUCHT!", jump = "HUIII! VOM TISCH!",
      stall = "Schnuller verloren!", wall = "Bumm! Nochmal!",
      puddle = "Platsch! Hihi!", ice = "Rutschi rutschi!",
      bark = "Wauwau! Hihi!", jar = "Glas kaputt! Hihi!",
      treat = "Leckerli! Mjam!", scale = "Baby wiegt 9 kg! Gross!",
      thermo = "Doktor spielen! Nein, weg!",
      thermoHit = "Pieks! Aua! Hihi!", thermoOk = "Weg vom Thermi!",
      net = "Netz! Schmetterling fangen?",
      netHit = "Im Netz! Hihi!", netOk = "Nicht gefangen! Hihi!",
      beltFwd = "Huiii! Band faehrt!", beltBack = "Band will zurueck! Nein!",
      parrotHit = "Vogel! Kitzelt!", parrotOk = "Piep piep!",
      hamsterHit = "Kugel! Hihi!", hamsterOk = "Hopsi!",
      turtleHit = "Schildi!", turtleOk = "Tschuess Schildi!",
      door = "Tuer offen! Raus!",
      win = "Gugu! Baby ist frei!", lose = "Muede... Heia machen...",
    },
    dobby = {
      start = "Dobby muss nicht zur Inspektion! Dobby faehrt!",
      pass = { "Dobby saugt den Fluchtweg frei!", "Turbo-Saugmodus!", "Dobby ist ein freier Roboter!" },
      boost = "SAUG-FLUCHT-TURBO!", jump = "DOBBY KANN FLIEGEN!",
      stall = "Buerste verklemmt!", wall = "BUMP! Hindernis erkannt!",
      puddle = "Wasser! Gefahr fuer Dobbys Akku!", ice = "Boden nass! Dobby rutscht!",
      bark = "Bellen erkannt! Dobby hat Angst!", jar = "Dobby saugt die Leckerli fuer Lola!",
      treat = "Leckerli gesaugt!", scale = "3,7 kg! Ohne Staubbeutel!",
      thermo = "Dobby hat keine Temperatur! Nur einen Akku!",
      thermoHit = "Temperatur gemessen: Akku 38 Grad!", thermoOk = "Thermometer umfahren!",
      net = "Kescher erkannt! Fluchtroute berechnet!",
      netHit = "Dobby im Netz! Buerste verheddert!", netOk = "Kescher umfahren, Meister!",
      beltFwd = "Foerderband! Dobby liebt Foerderbaender!", beltBack = "Band rueckwaerts! Spurwechsel!",
      parrotHit = "Federn in der Buerste!", parrotOk = "Papagei umfahren!",
      hamsterHit = "Kugel-Kollision!", hamsterOk = "Kugel umfahren!",
      turtleHit = "Schildkroete erkannt... zu spaet!", turtleOk = "Langsames Objekt umfahren!",
      door = "Tuer offen! Dobby ist frei!",
      win = "Dobby braucht keine Inspektion!", lose = "Dobby geht zur Wartung...",
    },
    peng_m = {
      start = "Ein Gentleman laesst sich nicht impfen!",
      pass = { "Gestatten, ich muss los!", "Verbindlichsten Dank, tschuess!", "Mit Contenance zur Tuer!" },
      boost = "ANTARKTIS-EXPRESS!", jump = "FRACK-FLUG VOM TISCH!",
      stall = "Kurz die Fliege gerichtet!", wall = "Verzeihung, Wand!",
      puddle = "Wasser! Endlich wie zuhause!", ice = "Ah, wie auf der Scholle!",
      bark = "Ein Hund? Wie unhoeflich!", jar = "Oh, das Glas... welch Missgeschick!",
      treat = "Ein Leckerli, wie apart!", scale = "22 kg? Das ist der Frack!",
      thermo = "Fieber messen? Ich bitte Sie!",
      thermoHit = "Unerhoert! 38,5 Grad!", thermoOk = "Diskret ausgewichen!",
      net = "Ein Kescher! Welch rustikale Methode!",
      netHit = "Im Netz! Wie ein Hering!", netOk = "Galant entwischt!",
      beltFwd = "Ein Laufband, wie modern!", beltBack = "Rueckwaerts? Wie unpraktisch!",
      parrotHit = "Ein Papagei, wie vulgaer!", parrotOk = "Hoeflicher Gruss!",
      hamsterHit = "Eine Kugel, wie stillos!", hamsterOk = "Elegant hinweg!",
      turtleHit = "Die Schildkroete, bitte sehr!", turtleOk = "Nach Ihnen... nein, nach mir!",
      door = "Die Tuer! Wie zuvorkommend!",
      win = "Ein Gentleman entkommt stilvoll!", lose = "Ein Gentleman wartet geduldig.",
    },
    peng_f = {
      start = "Schleife sitzt, und tschuess, Doktor!",
      pass = { "Pirouette zur Tuer!", "Schick ueberholt!", "Mit Glanz entkommen!" },
      boost = "GLITZER-FLUCHT!", jump = "PIROUETTE VOM TISCH!",
      stall = "Die Schleife ist verrutscht!", wall = "Huch, die Wand!",
      puddle = "Wasser, wie schoen!", ice = "Schlittschuh-Flur!",
      bark = "Huch, ein Hund!", jar = "Oh je, das Glas!",
      treat = "Leckerli mit Glitzer!", scale = "18 kg? Das ist die Schleife!",
      thermo = "Fieber? Mir ist nur heiss vor Aufregung!",
      thermoHit = "Pieks! Meine Schleife!", thermoOk = "Grazioes vorbei!",
      net = "Ein Kescher! Nicht meine Schleife!",
      netHit = "Im Netz wie ein Geschenk!", netOk = "Pirouette ums Netz!",
      beltFwd = "Laufband-Ballett!", beltBack = "Rueckwaerts tanzen? Nein danke!",
      parrotHit = "Federn an der Schleife!", parrotOk = "Huebscher Vogel!",
      hamsterHit = "Huch, die Kugel!", hamsterOk = "Gehuepft!",
      turtleHit = "Oh, die Schildkroete!", turtleOk = "Langsam, aber putzig!",
      door = "Die Tuer! Wie im Ballett hinaus!",
      win = "Koenigin der Flucht!", lose = "Ein Fischbroetchen zum Trost.",
    },
  }

  --- Strecken-spezifischer Spruch; faellt auf den vorherigen G.trackQuip zurueck.
  local prevTrackQuip = G.trackQuip
  function G.trackQuip(drvIdx, key, fallback)
    if G.trackIdx == TRACK_IDX then
      local d = G.DRIVERS[drvIdx]
      local q = d and QUIPS[d.id] and QUIPS[d.id][key]
      if type(q) == "table" then
        local t = (G.raceTime or 0) + game.time()
        return q[(math.floor(t * 10 + drvIdx * 3) % #q) + 1]
      elseif q then
        return q
      end
    end
    if prevTrackQuip then return prevTrackQuip(drvIdx, key, fallback) end
    if fallback ~= nil then return fallback end
    return G.getQuip(drvIdx, key)
  end
end
