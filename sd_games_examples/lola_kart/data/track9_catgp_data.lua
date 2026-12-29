-- Lola-Kart 3D · Strecke 9 "Katzen-Grand-Prix": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS inklusive der generischen Track-Hooks:
--   build, loadAssets, unloadAssets, update (Rundenwechsel, Laser, Dobby, Wuermer),
--   camLim, skyClear, zoneNames, zoneCallouts, launchTxt, iceTxt, hudCol, padCol,
--   drawDecorWorld, drawDecorScreen, drawMinimapDecor
--
-- Fahrer-Sprueche fuer diese Strecke liefert G.trackQuip(drvIdx, key, fallback).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function K9() return G.K9 or {} end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 9, name = "Katzen-Grand-Prix", short = "Katzen-GP", gantry = "KATZEN-GRAND-PRIX",
    laps = { 3, 3, 4 },   -- 3 Runden: Laser, Katzenklappe, Regen bekommen je eine eigene
    sun = { 0.50, 0.75, -0.45, 0.32 },   -- Richtung zum Licht x, y, z und Staerke
    boostTxt = "FUTTERNAPF-TURBO!!", startTxt = "Pfoten an die Startlinie!",
    stallTxt = "Im Blumenbeet verheddert!", puddleTxt = "Platsch! Nasse Pfoten!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "GOLDFISCH-SCHANZE! SCHIRM AUF!",
    iceTxt = "KATZENMINZE-RAUSCH! Alles dreht sich...",
    camLim = { xMax = 420.0, zMax = 720.0, yMin = -4.0, yMax = 60.0 },
    skyClear = { 120, 190, 246 },
    hudCol = { 250, 204, 60 },
    padCol = { 226, 52, 64 },
    zoneNames = {
      "START-ZIEL-GERADE", "SCHNURR-SCHIKANE", "GURKEN-KURVE", "KATZENMINZE-WIESE",
      "GOLDFISCH-SCHANZE", "GARTENHUETTE", "DOBBY-ALLEE", "ZIELKURVE",
    },
    zoneCallouts = {
      [2] = "SCHNURR-SCHIKANE! LINKS, RECHTS, LINKS!",
      [3] = "GURKEN-KURVE! NICHT ERSCHRECKEN!",
      [4] = "KATZENMINZE! TIEF EINATMEN!",
      [5] = "AB UEBER DEN GOLDFISCHTEICH!",
      [6] = "GARTENHUETTE! IST DIE KLAPPE OFFEN?",
      [7] = "DOBBY-ALLEE! ACHTUNG SAUGROBOTER!",
      [8] = "ZIELKURVE! DIE FANS TOBEN!",
    },
    build = function() G.buildCatGP3D() end,
    loadAssets = function() if G.K9 then G.K9.loadAssets() end end,
    unloadAssets = function() if G.K9 then G.K9.unloadAssets() end end,
    update = function(dt, now, pl) if K9().update then K9().update(dt, now, pl) end end,
    drawDecorWorld = function(now) if K9().drawDecorWorld then K9().drawDecorWorld(now) end end,
    pushMeshes = function(now, near) K9().pushMeshes(now, near) end,
    drawDecorScreen = function(now) if K9().drawDecorScreen then K9().drawDecorScreen(now) end end,
    drawMinimapDecor = function() if K9().drawMinimapDecor then K9().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel:
  --   start, boost, jump (Teich-Schanze), ice (Katzenminze), stall, wall, pass{},
  --   dobbyHit/dobbyOk (Saugroboter), yarnHit/yarnOk (Wollknaeuel), laser, worm, win, lose
  local QUIPS = {
    lola = {
      start = "Mein Grand Prix! Mein Garten!",
      pass = { "Miau! Kurze Beine, lange Fuehrung!", "Lola hat Vorfahrt!", "Tschuess! Ich muss Wuermer jagen!" },
      boost = "LOLA-NAPF-TURBO!", jump = "HUI! UEBER DIE GOLDFISCHE!",
      ice = "Katzenminze... alles so schoen bunt...", stall = "Im Beet verheddert... nur die Ohren gucken raus!",
      wall = "Miau! Wer hat da einen Reifen hingestellt?",
      dobbyHit = "Dobby! Du hast mich angesaugt!", dobbyOk = "Tschuess Dobby, saug weiter!",
      yarnHit = "Wollknaeuel! Muss... spielen...", yarnOk = "Heute nicht, Wollknaeuel!",
      laser = "DER ROTE PUNKT! ERWISCHT!", worm = "WURM! Lola ist die Wurm-Koenigin!",
      win = "Pokal und ein Wurm zum Nachtisch!", lose = "Ich war nur kurz Wuermer jagen...",
    },
    snuggles = {
      start = "Lange Beine, sonniger Nachmittag: perfekt!",
      pass = { "Mit einem Schritt vorbei!", "Elegant wie immer, tschuess!", "Kater-Schritt auf Asphalt!" },
      boost = "LANGBEIN-NAPF-TURBO!", jump = "DER WEITESTE SATZ UEBERS WASSER!",
      ice = "Katzenminze... ich bin ganz entspannt...", stall = "Feststecken? Ich posiere nur!",
      wall = "Autsch! Reifenstapel!",
      dobbyHit = "Dobby, du hast meine Beine gesaugt!", dobbyOk = "Ueber Dobby hinweggeschritten!",
      yarnHit = "Wolle an den langen Beinen!", yarnOk = "Elegant am Knaeuel vorbei!",
      laser = "Laserpunkt mit langen Beinen erwischt!", worm = "Ein Wurm? Wie unelegant... lecker!",
      win = "Der Pokal passt zu meinen Beinen!", lose = "Ich bin nur zum Posieren hier.",
    },
    fox = {
      start = "Ein Fuchs im Katzengarten? Schlau!",
      pass = { "Fuchsschlau vorbei!", "Tschuess, Stubentiger!", "Ich kenne jede Abkuerzung!" },
      boost = "FUCHS-NAPF-SPRINT!", jump = "FUCHS-SPRUNG UEBER DEN TEICH!",
      ice = "Katzenminze wirkt auch bei Fuechsen?!", stall = "Kurz nach Maeusen gelauscht!",
      wall = "Die Reifen waren schlauer als ich...",
      dobbyHit = "Der Saugroboter hat mich ausgetrickst!", dobbyOk = "Saugroboter ueberlistet!",
      yarnHit = "Wolle in der Lunte!", yarnOk = "Ausgefuchst, Wollknaeuel!",
      laser = "Den Punkt hab ich gefangen!", worm = "Wurm geschnappt, fuchsschnell!",
      win = "Fuchs gewinnt den Katzen-Grand-Prix!", lose = "Ab in den Bau...",
    },
    duck = {
      start = "Quak! Ein Teich auf der Strecke? Heimspiel!",
      pass = { "Quak! Watschel-Ueberholung!", "Platz fuer die Hoheit!", "Quak quak, tschuess!" },
      boost = "QUAK-NAPF-TURBO!", jump = "QUAK! ICH KANN FLIEGEN!",
      ice = "Quak... die Minze riecht komisch...", stall = "Quak... im Beet festgewatschelt!",
      wall = "Quak! Krone gegen Reifen!",
      dobbyHit = "Quak! Dobby hat mich gesaugt!", dobbyOk = "Hoheitsvoll am Roboter vorbei!",
      yarnHit = "Quak! Wolle im Gefieder!", yarnOk = "Ueber das Knaeuel geflattert!",
      laser = "Quak! Roter Punkt geschnappt!", worm = "QUAK! Ein Wurm! Mein Lieblingsessen!",
      win = "Majestaetisch zum Sieg!", lose = "Quak... ich geh baden.",
    },
    orange = {
      start = "Gas geben! Was ist ein Bremspedal?",
      pass = { "Aus dem Weg!", "MRAAOW! Von hinten!", "Ein Oranger kennt keine Kurven!" },
      boost = "ORANGE-NAPF-RAKETE!!", jump = "HAAAA! WER BRAUCHT SCHON WASSER?!",
      ice = "DIE STRASSE TANZT! ODER ICH?!", stall = "Wer hat hier Blumen hingepflanzt?!",
      wall = "HEY! DIE REIFEN STANDEN VORHIN NICHT DA!",
      dobbyHit = "SAUGROBOTER! ICH FAUCH DICH AN!", dobbyOk = "Ha! Dobby hat Angst vor mir!",
      yarnHit = "WOLLE! MEINE! ALLES MEINE!", yarnOk = "Knaeuel? Spaeter!",
      laser = "PUNKT! PUNKT! PUNKT! ERWISCHT!", worm = "WURM! Moment... was mach ich hier?",
      win = "Alle Leckerli gehoeren mir!", lose = "Gehirnzelle... sucht noch den Laser...",
    },
    baby = {
      start = "Brumm brumm! Miezi-Rennen!",
      pass = { "Hihi! Tschuess Miezi!", "Brumm! Baby-Tempo!", "Gugu! Schneller!" },
      boost = "SCHNULLER-RAKETE!", jump = "HUIII! UEBERS WASSER!",
      ice = "Alles dreht sich! Hihi!", stall = "Schnuller ins Beet gefallen!",
      wall = "Bumm! Nochmal!",
      dobbyHit = "Uaaah! Der Sauger!", dobbyOk = "Winke winke, Dobby!",
      yarnHit = "Wolle! Haben!", yarnOk = "Hihi, Ball rollt vorbei!",
      laser = "Rotes Licht! Hihi!", worm = "Iiih! Wurm! Hihi!",
      win = "Gugu! Goldene Rassel!", lose = "Muede... Mittagsschlaf...",
    },
    dobby = {
      start = "Dobby faehrt heute selbst, Meister!",
      pass = { "Dobby saugt den Abstand weg!", "Turbo-Saugmodus aktiv!", "Platz da! Dobby putzt!" },
      boost = "SAUG-TURBO! WRUUUM!", jump = "FLIEGENDER STAUBSAUGER!",
      ice = "Fehler 404: Bodenhaftung nicht gefunden!", stall = "Buerste verheddert... Bitte reinigen!",
      wall = "BUMP! Hindernis erkannt!",
      dobbyHit = "Ein Zwilling?! Dobby ist verwirrt!", dobbyOk = "Hallo Bruder! Dobby winkt!",
      yarnHit = "Wolle in der Buerste! Hilfe!", yarnOk = "Wollknaeuel umfahren, Meister!",
      laser = "Laser-Sensor: Punkt gesaugt!", worm = "Dobby rettet den Wurm, Meister!",
      win = "Dobby ist ein freier Sieger!", lose = "Dobby braucht die Ladestation...",
    },
    peng_m = {
      start = "Ein Gentleman faehrt auch bei Sonne!",
      pass = { "Gestatten, Frackklasse!", "Verbindlichsten Dank, tschuess!", "Mit Contenance vorbei!" },
      boost = "ANTARKTIS-NAPF-EXPRESS!", jump = "FRACK-FLUG UEBER DEN TEICH!",
      ice = "Diese Minze ist... bemerkenswert...", stall = "Kurz die Aussicht genossen!",
      wall = "Verzeihung, Reifenstapel!",
      dobbyHit = "Unerhoert, ein Roboter!", dobbyOk = "Hoeflicher Gruss an den Roboter!",
      yarnHit = "Wolle am Frack! Unerhoert!", yarnOk = "Galant ausgewichen!",
      laser = "Ein roter Punkt, wie apart!", worm = "Ein Wurm... nun ja, wenn es sein muss.",
      win = "Ein Triumph im Sonnenschein!", lose = "Ein Gentleman verliert mit Stil.",
    },
    peng_f = {
      start = "Schleife sitzt, die Sonne scheint!",
      pass = { "Pirouette, tschuess!", "Schick ueberholt!", "Mit Glanz vorbei!" },
      boost = "GLITZER-NAPF-TURBO!", jump = "PIROUETTE UEBERS WASSER!",
      ice = "Hui, alles tanzt mit mir!", stall = "Kurz die Blumen bewundert!",
      wall = "Huch, die Reifen kamen ploetzlich!",
      dobbyHit = "Oh je, meine Schleife ist im Sauger!", dobbyOk = "Ein Knicks fuer Dobby!",
      yarnHit = "Wolle in der Schleife!", yarnOk = "Grazioes am Knaeuel vorbei!",
      laser = "Punkt gefangen, wie im Ballett!", worm = "Oh, ein Wurm! Wie putzig!",
      win = "Koenigin des Katzen-Grand-Prix!", lose = "Ein Fischbroetchen troestet.",
    },
    owl = {
      start = "Grand Prix! Ich kenne alle Paragraphen!",
      pass = { "Regelkonform ueberholt!", "Windschatten, Kapitel drei!", "Mein Funkspruch lautet: tschuess!" },
      boost = "NAPF-VERSTAERKER AUF ELF!", jump = "TEICH UEBERFLOGEN! ROUTINE!",
      ice = "Katzenminze wirkt nicht auf... oooh, Sterne!", stall = "Boxenstopp wegen Denkpause!",
      wall = "Ein Reifenstapel. Wie analog!",
      dobbyHit = "Dobby braucht dringend ein Update!", dobbyOk = "Dobbys Wegfindung ist ausbaufaehig!",
      yarnHit = "Ein Knoten im Programm!", yarnOk = "Knoten geloest, bevor er da war!",
      laser = "650 Nanometer! Trotzdem erwischt!", worm = "Ein Wurm im System! Lecker!",
      win = "Pole, Sieg und recht behalten!", lose = "Ich lege Protest ein. Schriftlich!",
    },
    unicorn = {
      start = "Startaufstellung? Zweierreihe, bitte!",
      pass = { "Ich uebernehm die Fuehrung. Wie zu Hause!", "Zug um Zug nach vorn!", "Schoen blinken beim Staunen!" },
      boost = "NAPF-BONUS! DOPPELTE PUNKTE!", jump = "HUI! FISCHE GUCKEN!",
      ice = "Karussell! Nur ohne Musik!", stall = "Boxenstopp: einmal Nase putzen!",
      wall = "Reifen stapeln? Gern, aber spaeter!",
      dobbyHit = "Dobby, wir rempeln nicht!", dobbyOk = "Fein gesaugt, Dobby!",
      yarnHit = "Bastelstunde war anders geplant!", yarnOk = "Das Knaeuel bleibt in der Bastelecke!",
      laser = "Erwischt! Du bist dran!", worm = "Den Wurm lassen wir schoen leben!",
      win = "Siegerehrung! Und alle klatschen!", lose = "Gut verloren ist halb gewonnen!",
    },
    ferret = {
      start = "Grosser Preis! Mein liebster Sonntag!",
      pass = { "Windschatten, raus, vorbei! Danke!", "Schoene Linie faehrst du!", "Genau so stand es in der Simulation!" },
      boost = "DRS AUF! WUSCH!", jump = "HUI! HALLO GOLDFISCHE!",
      ice = "Uebersteuern! Lehrbuchhaft!", stall = "Boxenstopp ohne Box! Kommt vor!",
      wall = "Ups! Der Frontfluegel!",
      dobbyHit = "Sorry, Dobby! Alles gut?", dobbyOk = "Huhu, Dobby! Toller Luftstrom!",
      yarnHit = "Wickelwirbel! Wie im Lehrbuch!", yarnOk = "Rolle, rolle, tschuess!",
      laser = "Messstrahl gefunden!", worm = "Hallo Wurm! Sehr stromlinienfoermig!",
      win = "Zielflagge! Wir teilen den Pokal!", lose = "Tolles Rennen! Alle abklatschen!",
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
