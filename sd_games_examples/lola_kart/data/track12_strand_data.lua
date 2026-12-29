-- Lola-Kart 3D · Strecke 12 "Schnurrstrand": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS samt Hooks (Bau, Laufzeit, Zeichnen); der Code dazu steht in
-- tracks/track12_strand.lua (Namensraum G.S12).
-- Fahrer-Sprueche fuer diese Strecke liefert G.trackQuip(drvIdx, key, fallback).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function S() return G.S12 or {} end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 12, name = "Schnurrstrand", short = "Strand", gantry = "SCHNURRSTRAND",
    laps = { 3, 3, 4 },   -- Ebbe in der Mitte, Strandparty im Finale
    sun = { 0.45, 0.80, -0.35, 0.30 },   -- Richtung zum Licht x, y, z und Staerke
    boostTxt = "SONNENMILCH-TURBO!!", startTxt = "Badehose an und los!",
    stallTxt = "Im Sand eingegraben!", puddleTxt = "PLATSCH! NASSE PFOTEN!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    beachItems = true,    -- hier gibt es die Strand-Items (core/beach_items.lua)
    launchTxt = "WELLENRITT! SCHIRM AUF!",
    camLim = { xMax = 560.0, zMax = 600.0, yMin = -0.3, yMax = 100.0 },
    -- Kamera fuer das Menue-Vorschaubild (core/dev_shot.lua): Promenade, Vulkan und Meer
    previewCam = { cx = 104, cy = 25, cz = 148, lx = 172, ly = 9, lz = 290, fov = 258 },
    skyClear = { 120, 200, 244 },
    hudCol = { 70, 206, 208 },
    padCol = { 255, 120, 150 },
    zoneNames = { "PROMENADE", "STEG", "WELLENSCHANZE", "DSCHUNGEL", "LAGUNE", "KATZENKLO", "LEUCHTTURM", "VULKAN" },
    zoneCallouts = {
      [2] = "STEG! NICHT INS WASSER SCHUBSEN!",
      [3] = "WELLENSCHANZE! SCHIRM AUF!",
      [4] = "DSCHUNGEL! PSST, DER VULKAN SCHNARCHT!",
      [5] = "LAGUNE! ERST BEI EBBE GEHT ES QUER DURCH!",
      [6] = "DAS GROESSTE KATZENKLO DER WELT!",
      [7] = "ZIELKURVE AM LEUCHTTURM!",
      [8] = "HOLTERDIEPOLTER! EINE LORENBAHN!",
    },
    build = function() G.buildStrand3D() end,
    loadAssets = function() if G.S12 then G.S12.loadAssets() end end,
    unloadAssets = function() if G.S12 then G.S12.unloadAssets() end end,
    update = function(dt, now, pl) if S().update then S().update(dt, now, pl) end end,
    drawDecorWorld = function(now) if S().drawDecorWorld then S().drawDecorWorld(now) end end,
    pushMeshes = function(now, near, cx, cy, cz) S().pushMeshes(now, near, cx, cy, cz) end,
    drawDecorScreen = function(now) if S().drawDecorScreen then S().drawDecorScreen(now) end end,
    drawMinimapDecor = function() if S().drawMinimapDecor then S().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel: start, pass{}, boost, jump (Wellenschanze), stall, wall, puddle,
  --   crab, gull, turtle, sandball, conga jeweils mit Hit/Ok, win, lose
  local QUIPS = {
    lola = {
      start = "Sommer, Sonne, Schnurren!", pass = { "Tschuess! Mein Handtuch liegt vorn!", "Lola surft vorbei!", "Platz da, ich will ans Buffet!" },
      boost = "LOLA-WELLENREITER!", jump = "HUI! UEBER DIE GANZE BUCHT!", stall = "Sand zwischen allen Zehen...",
      wall = "Aua! Wer hat das hier hingebaut?", puddle = "Igitt, nass! Warum bin ich am Meer?!",
      crabHit = "Zwick! Das ist MEIN Schwanz!", crabOk = "Ueber die Krabbe gehuepft!", gullHit = "Moewe! Das war mein Fischbroetchen!", gullOk = "Nix da, Moewe!",
      turtleHit = "Die Schildkroete hatte Vorfahrt...", turtleOk = "Tschuess, Schildi!", sandballHit = "Boing! Ball im Gesicht!", sandballOk = "Aufschlag Lola!",
      congaHit = "Na gut, ein Taenzchen!", congaOk = "Spaeter tanz ich mit!", win = "Pokal voller Vanilleeis!", lose = "Ich war nur kurz sonnenbaden.",
    },
    snuggles = {
      start = "Lange Beine, brauner Bauch!", pass = { "Mit einem Satz vorbei!", "Strandlaeufer-Schritt!", "Elegant im Sand, tschuess!" },
      boost = "LANGBEIN-WELLE!", jump = "SPAGAT UEBER DEM MEER!", stall = "Die Beine stecken bis zum Knie!",
      wall = "Autsch, mein Schienbein!", puddle = "Vier nasse Beine auf einmal!",
      crabHit = "Sie hat das lange Bein erwischt!", crabOk = "Einfach drueber gestiegen!", gullHit = "Federn in der Frisur!", gullOk = "Geduckt, mit Stil!",
      turtleHit = "Ueber die Schildkroete gestolpert!", turtleOk = "Elegant vorbei!", sandballHit = "Den haette ich halten koennen!", sandballOk = "Weitsprung ueber den Ball!",
      congaHit = "Meine Beine tanzen von allein!", congaOk = "Tango waere mir lieber!", win = "Goldmedaille im Strandlauf!", lose = "Die Liege war einfach zu bequem.",
    },
    fox = {
      start = "Fuchsbau mit Meerblick!", pass = { "Fuchsschlau vorbei!", "Ich kenne die Sandbank!", "Tschuess, Sonnenbrand!" },
      boost = "FUCHS AUF DER WELLE!", jump = "FUCHS-FLUG UEBERS MEER!", stall = "Kurz nach Muscheln gebuddelt!",
      wall = "Die Wand war schlauer als ich...", puddle = "Nasse Lunte!",
      crabHit = "Ausgetrickst. Von einer Krabbe!", crabOk = "Zu langsam mit den Scheren!", gullHit = "Dieb! Das kann sonst nur ich!", gullOk = "Zwei Diebe, ein Sieger!",
      turtleHit = "Schachmatt durch Schildkroete!", turtleOk = "Langsamer Gegner.", sandballHit = "Den hab ich nicht berechnet!", sandballOk = "Alles Physik!",
      congaHit = "Eingekesselt von Katzen!", congaOk = "Unauffaellig vorbei!", win = "Der Fuchs hat den Schatz!", lose = "Ich hab dafuer eine Muschel gefunden.",
    },
    duck = {
      start = "Quak! So viel Badewasser!", pass = { "Quak! Watschel-Welle!", "Platz fuer die Hoheit!", "Quak quak, tschuess!" },
      boost = "QUAK-JETSKI!", jump = "QUAK! EIN SEEVOGEL!", stall = "Quak... im Sand festgewatschelt!",
      wall = "Quak! Krone verbogen!", puddle = "Quak! Endlich ein Bad!",
      crabHit = "Quak! Majestaetsbeleidigung!", crabOk = "Quak! Drueber geflattert!", gullHit = "Quak! Unverschaemte Verwandtschaft!", gullOk = "Quak, Cousine!",
      turtleHit = "Quak! Der Panzer ist hart!", turtleOk = "Quak! Nach mir, bitte!", sandballHit = "Quak! Ball auf Krone!", sandballOk = "Quak! Majestaetisch gehuepft!",
      congaHit = "Quak! Der Ententanz!", congaOk = "Quak! Die Hoheit tanzt nur solo!", win = "Koenigin der sieben Meere!", lose = "Quak... ich wollte eh baden.",
    },
    orange = {
      start = "DAS IST ALLES MEIN SAND!", pass = { "WEG DA! MEINE LIEGE!", "MRAAOW! Sturmflut!", "Handtuch weg, ich komme!" },
      boost = "ORANGE FLUTWELLE!!", jump = "ICH KANN FLIEGEN! ICH KANN ALLES!", stall = "DER SAND HAT ANGEFANGEN!",
      wall = "HEY! WER STELLT DAS DA HIN?!", puddle = "WASSER! MEIN ERZFEIND!",
      crabHit = "LASS LOS! LASS SOFORT LOS!", crabOk = "Dich gibt's heute als Suppe!", gullHit = "DAS WAREN MEINE POMMES!", gullOk = "Pfoten weg von meinen Pommes!",
      turtleHit = "FAHR DOCH MAL SCHNELLER!", turtleOk = "Schnecke mit Dach!", sandballHit = "ICH PLATZ GLEICH! ODER DER BALL!", sandballOk = "Daneben, Ball!",
      congaHit = "ICH TANZE NICHT! ...ODER DOCH!", congaOk = "Aus dem Weg, Party!", win = "DIE INSEL GEHOERT JETZT MIR!", lose = "Gehirnzelle... im Strandkorb vergessen...",
    },
    baby = {
      start = "Sandkasten! Riesig!", pass = { "Hihi! Tschuess Miezi!", "Brumm! Baby-Buggy!", "Gugu! Schneller!" },
      boost = "SCHWIMMFLUEGEL-RAKETE!", jump = "HUIII! GROSSE BADEWANNE!", stall = "Sand im Schnuller!",
      wall = "Bumm! Nochmal!", puddle = "Planschi!",
      crabHit = "Aua! Rote Spinne!", crabOk = "Winke, Krabbi!", gullHit = "Piep-Piep im Gesicht!", gullOk = "Hihi! Vogel!",
      turtleHit = "Schildi! Lieb haben!", turtleOk = "Tschuess Schildi!", sandballHit = "Ball! Ball! Bumm!", sandballOk = "Hopp! Hihi!",
      congaHit = "Tanzi tanzi!", congaOk = "Winke winke, Tanzis!", win = "Gugu! Goldenes Eimerchen!", lose = "Muede... Sandburg bauen...",
    },
    dobby = {
      start = "So viel Sand! Dobby saugt alles auf, Meister!", pass = { "Dobby saugt den Strand leer!", "Turbo-Saugmodus aktiv!", "Platz da! Dobby putzt!" },
      boost = "SAND-SAUG-TURBO!", jump = "DOBBY KANN NICHT SCHWIMMEN!", stall = "Filter voll! Sand ueberall!",
      wall = "BUMP! Hindernis erkannt!", puddle = "Warnung: Fluessigkeit im Beutel!",
      crabHit = "Krabbe in der Buerste!", crabOk = "Krabbe umfahren, Meister!", gullHit = "Fliegender Staub! Hilfe!", gullOk = "Moewe nicht im Speicher.",
      turtleHit = "Langsamer Kollege im Weg!", turtleOk = "Gruss an den Kollegen!", sandballHit = "Objekt zu gross zum Saugen!", sandballOk = "Ball berechnet!",
      congaHit = "Dobby hat Rhythmus gefunden!", congaOk = "Dobby tanzt nach Feierabend!", win = "Strand ist sauber! Dobby ist frei!", lose = "Es war einfach zu viel Sand...",
    },
    peng_m = {
      start = "Fuenfunddreissig Grad, und ich im Frack.", pass = { "Gestatten, Frackklasse!", "Verbindlichsten Dank, tschuess!", "Mit Contenance vorbei!" },
      boost = "EISWUERFEL-EXPRESS!", jump = "FRACK-FLUG UEBER DIE BUCHT!", stall = "Einen Eistee, bitte!",
      wall = "Verzeihung, werte Wand!", puddle = "Endlich eine Abkuehlung!",
      crabHit = "Unerhoert! Sie kneift!", crabOk = "Angenehm, Frau Krabbe!", gullHit = "Contenance, Frau Moewe!", gullOk = "Galant ausgewichen!",
      turtleHit = "Nach Ihnen, ich bestehe darauf!", turtleOk = "Einen schoenen Tag noch!", sandballHit = "Wie ungestuem!", sandballOk = "Sportlich, sportlich!",
      congaHit = "Darf ich bitten?", congaOk = "Vielleicht beim naechsten Lied!", win = "Ein Triumph mit Sonnenbrand!", lose = "Ein Gentleman schwitzt mit Stil.",
    },
    peng_f = {
      start = "Schleife sitzt, Sonnencreme auch!", pass = { "Pirouette, tschuess!", "Schick ueberholt!", "Mit Glanz vorbei!" },
      boost = "GLITZER-BRANDUNG!", jump = "PIROUETTE UEBERS MEER!", stall = "Kurz eine Muschel bewundert!",
      wall = "Huch, wo kam die her?", puddle = "Oh, wie erfrischend!",
      crabHit = "Nicht an die Schleife!", crabOk = "Grazioes drueber!", gullHit = "Meine Schleife ist kein Nest!", gullOk = "Ein Knicks fuer die Moewe!",
      turtleHit = "Verzeihung, kleine Freundin!", turtleOk = "Wie putzig!", sandballHit = "Oh! Ein Ball!", sandballOk = "Wie im Ballett!",
      congaHit = "Tanzen! Endlich!", congaOk = "Ich komme gleich nach!", win = "Miss Schnurrstrand, das bin ich!", lose = "Ein Zitroneneis troestet.",
    },
    owl = {
      start = "Nachtaktiv, und dann mittags am Strand!", pass = { "Lichtschutzfaktor 50, Tempo 100!", "Ebbe und Flut? Reine Mathematik!", "Meine Band spielt am Steg!" },
      boost = "BRANDUNGS-RIFF! WUMMS!", jump = "WELLENGLEICHUNG GELOEST!", stall = "Sand im Lueftungsschlitz!",
      wall = "Das war in keiner Karte!", puddle = "Salzwasser! Meine Elektronik!",
      crabHit = "Gezwickt! Seitlich, wie unlogisch!", crabOk = "Krabbe korrekt umfahren!", gullHit = "Moewe! Das ist mein Luftraum!", gullOk = "Amateurfliegerin!",
      turtleHit = "Schildkroete im Hauptspeicher!", turtleOk = "Achtung, ein langsamer Download!", sandballHit = "Den Winkel hatte ich anders!", sandballOk = "Pariert! Mit Trigonometrie!",
      congaHit = "Conga? Nur mit Doppelbass!", congaOk = "Falscher Takt, Leute!", win = "Ein Sieg fuer die Wissenschaft!", lose = "Sonne im Auge. Wissenschaftlich belegt!",
    },
    unicorn = {
      start = "Eincremen! Auch hinter den Ohren!", pass = { "Ich reservier schon mal den Strandkorb!", "Baden erst nach dem Ueberholen!", "Mein Handtuch lag hier zuerst!" },
      boost = "SEEPFERDCHEN-ABZEICHEN! IN GOLD!", jump = "SCHUBKARREN-SPRUNG! PLATSCH!", stall = "Sand im Huf! Einen Moment!",
      wall = "Die Sandburg war gleich fertig!", puddle = "Wie tief? Nur bis zum Knie!",
      crabHit = "Wir zwicken nicht! Auch du nicht!", crabOk = "Seitwaerts laeuft's bei dir!", gullHit = "Das war MEIN Broetchen!", gullOk = "Ab mit dir, du Pommesdieb!",
      turtleHit = "Verzeihung! Vorfahrt fuer Panzer!", turtleOk = "Immer mit der Ruhe, Schildi!", sandballHit = "Wer Sand wirft, macht Pause!", sandballOk = "Daneben! Und Sand bleibt unten!",
      congaHit = "Polonaese! Aber in Zweierreihe!", congaOk = "Schoen die Schultern festhalten!", win = "Gewonnen! Eine Runde Wassereis!", lose = "Ich war im Kopf schon im Liegestuhl!",
    },
    ferret = {
      start = "Strandtag! So viel Wasserkraft!", pass = { "Hihi, ich hol schon mal Eis fuer alle!", "Komm mit, ich brech dir den Wind!", "Bis gleich an der Eisbude!" },
      boost = "FLUTWELLE! WUSCH!", jump = "ICH SEH DAS MEER! HUI!", stall = "Sand in der Turbine! Moment!",
      wall = "Ups! War das deine Burg?", puddle = "Platsch! Endlich mein Fachgebiet!",
      crabHit = "Autsch! Fester Haendedruck!", crabOk = "Huhu, Krabbe!", gullHit = "Nimm ruhig das Broetchen!", gullOk = "Tolles Fluegelprofil, Moewe!",
      turtleHit = "Entschuldige, Schildi!", turtleOk = "Du schaffst das, Schildi!", sandballHit = "Hihi, Punkt fuer dich!", sandballOk = "Fast! Nochmal mit Rueckenwind!",
      congaHit = "Oh ja, ich tanze mit!", congaOk = "Haltet mir einen Platz frei!", win = "Gewonnen! Eis fuer alle!", lose = "Egal, wer gewinnt: Eis!",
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
