-- Lola-Kart 3D · Strecke 10 "Lolas Traum": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS inklusive der generischen Track-Hooks:
--   build, loadAssets, unloadAssets, update (Rundenwechsel, Schaefchen, Sternschnuppen, Mond-Sog,
--   Auffang-Korb, Traum-Motive), camLim, skyClear, zoneNames, zoneCallouts, launchTxt, fallTxt,
--   hudCol, padCol, drawDecorWorld, drawDecorScreen, drawMinimapDecor
--
-- Fahrer-Sprueche fuer diese Strecke liefert G.trackQuip(drvIdx, key, fallback).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function Z10() return G.Z10 or {} end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 10, name = "Lolas Traum", short = "Traum", gantry = "LOLAS TRAUM",
    laps = { 3, 3, 4 },   -- 3 Runden: Einschlummern, Tiefschlaf, Wecker
    sun = { -0.35, 0.85, 0.40, 0.20 },   -- Richtung zum Licht x, y, z und Staerke
    boostTxt = "STERNEN-TURBO!!", startTxt = "Gaaaehn... 3... 2... 1... SCHNARCH!",
    stallTxt = "In der Bettdecke verheddert!", puddleTxt = "Milchkrater! Erst mal schlecken...",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "KARTON-RAKETE! AB INS ALL!",
    fallTxt = "WAAAH! Vom Traum gefallen!",
    camLim = { xMax = 560.0, zMax = 760.0, yMin = -40.0, yMax = 90.0 },
    skyClear = { 14, 12, 44 },
    hudCol = { 200, 170, 250 },
    padCol = { 240, 180, 40 },
    zoneNames = {
      "KOERBCHEN-START", "SCHAEFCHEN-WOLKEN", "WOLLFADEN-BRUECKE", "MILCHSTRASSE",
      "KARTON-RAKETE", "MILCHMOND", "STERNBILD-KURVEN", "WECKER-KURVE",
    },
    zoneCallouts = {
      [2] = "SCHAEFCHEN ZAEHLEN! EINS... ZWEI...",
      [3] = "WOLLFADEN! NICHT RUNTERFALLEN!",
      [4] = "MILCHSTRASSE! MIT DER STROEMUNG!",
      [5] = "KARTON-RAKETE! SCHIRM BEREIT!",
      [6] = "MILCHMOND! NICHT ZU NAH RAN!",
      [7] = "STERNBILDER! GROSSER FISCH, KLEINE MAUS...",
      [8] = "WECKER-KURVE! GLEICH WACHT LOLA AUF!",
    },
    build = function() G.buildDream3D() end,
    loadAssets = function() if G.Z10 then G.Z10.loadAssets() end end,
    unloadAssets = function() if G.Z10 then G.Z10.unloadAssets() end end,
    update = function(dt, now, pl) if Z10().update then Z10().update(dt, now, pl) end end,
    drawDecorWorld = function(now) if Z10().drawDecorWorld then Z10().drawDecorWorld(now) end end,
    pushMeshes = function(now, near) Z10().pushMeshes(now, near) end,
    drawDecorScreen = function(now) if Z10().drawDecorScreen then Z10().drawDecorScreen(now) end end,
    drawMinimapDecor = function() if Z10().drawMinimapDecor then Z10().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel:
  --   start, boost, jump (Karton-Rakete), stall, wall, puddle (Milchkrater), pass{}, fall (Absturz),
  --   basket (Landung im blauen Korb), sheepHit/sheepOk, pillowHit/pillowOk, star (Sternschnuppe),
  --   fish (Fischregen), mouse (Spielzeugmaus), moonSuck (Staubsauger-Mond), wake (Wecker klingelt), win, lose
  local QUIPS = {
    lola = {
      start = "Gaaaehn... mein Traum, meine Strecke!",
      pass = { "Im Traum bin ich die Schnellste!", "Schnurr-Turbo, tschuess!", "Traeum weiter, ich bin vorn!" },
      boost = "LOLA-STERNEN-TURBO!", jump = "HUI! LOLA-1 HEBT AB!",
      stall = "In der Kuscheldecke verheddert...", wall = "Weich gepolstert, zum Glueck!",
      puddle = "Milch! Kurz schlecken... nur ein bisschen...", fall = "Miau! Aus dem Traum gepurzelt!",
      basket = "BOING! Mein blauer Korb!", sheepHit = "Ins Schaefchen gekuschelt!", sheepOk = "Ein Schaefchen... gaehn...",
      pillowHit = "Kissenschlacht! Pfff!", pillowOk = "Kissen verfehlt mich!",
      star = "Ich wuensch mir... ein Item!", fish = "FISCH VOM HIMMEL! Bester Traum!",
      mouse = "Hab dich, kleine Maus!", moonSuck = "DER MOND SAUGT! Krallen raus!",
      wake = "RIIING! Nicht aufwachen... erst ins Ziel!",
      win = "Gewonnen! Und jetzt weiterschlafen.", lose = "Zzz... noch fuenf Minuten...",
    },
    snuggles = {
      start = "Selbst im Traum mit langen Beinen!",
      pass = { "Mit einem Traumschritt vorbei!", "Elegant durch die Wolken!", "Langbein-Express!" },
      boost = "LANGBEIN-STERNEN-TURBO!", jump = "SPAGAT IM ALL!",
      stall = "Feststecken? Ich traeume nur!", wall = "Autsch, aber flauschig!",
      puddle = "Milch an den Pfoten!", fall = "Die Beine waren zu lang!",
      basket = "BOING! Weich gelandet!", sheepHit = "Ein Schaf an den Beinen!", sheepOk = "Ueber das Schaf geschritten!",
      pillowHit = "Kissen gegen Beine, unfair!", pillowOk = "Elegant am Kissen vorbei!",
      star = "Sternschnuppe! Wunsch: laengere Beine!", fish = "Fisch im Flug gefangen!",
      mouse = "Maus mit einem Schritt gefangen!", moonSuck = "Der Mond will meine Beine!",
      wake = "Der Wecker! Schnell, lange Schritte!",
      win = "Traumhaft gewonnen!", lose = "Ich habe nur schoen getraeumt.",
    },
    fox = {
      start = "Ein Fuchs in Lolas Traum? Schlau!",
      pass = { "Fuchsschlau durch die Wolken!", "Tschuess, Traumtaenzer!", "Ich kenne jeden Traumpfad!" },
      boost = "FUCHS-STERNEN-SPRINT!", jump = "FUCHS IM WELTALL!",
      stall = "Kurz nach Traum-Maeusen gelauscht!", wall = "Das Polster war schlauer...",
      puddle = "Milch? Fuer Fuechse? Na gut.", fall = "Das war eine Traum-Falle!",
      basket = "BOING! Clever gelandet!", sheepHit = "Das Schaf hat mich ausgetrickst!", sheepOk = "Schaf ueberlistet!",
      pillowHit = "Kissen in der Lunte!", pillowOk = "Ausgefuchst, Kissen!",
      star = "Sternschnuppe geschnappt!", fish = "Fisch geschnappt, fuchsschnell!",
      mouse = "Maus! Endlich mal eine erwischt!", moonSuck = "Der Mond hat Hunger auf Fuechse!",
      wake = "Wecker? Ein Fuchs schlaeft nie ganz!",
      win = "Fuchs gewinnt den Traum!", lose = "Ab in den Bau, weiterschlafen...",
    },
    duck = {
      start = "Quak! Ich traeume vom Teich!",
      pass = { "Quak! Watschel durch die Wolken!", "Platz fuer die Traum-Hoheit!", "Quak quak, tschuess!" },
      boost = "QUAK-STERNEN-TURBO!", jump = "QUAK! ICH FLIEGE WIRKLICH!",
      stall = "Quak... in der Decke festgewatschelt!", wall = "Quak! Weiches Polster!",
      puddle = "Quak! Milch statt Teich?", fall = "Quak! Ich kann doch fliegen... oder?",
      basket = "QUAK! Weich gelandet!", sheepHit = "Quak! Wolle im Gefieder!", sheepOk = "Hoheitsvoll am Schaf vorbei!",
      pillowHit = "Quak! Federn gegen Federn!", pillowOk = "Ueber das Kissen geflattert!",
      star = "Quak! Ein Stern fuer die Krone!", fish = "QUAK! Fische regnen! Paradies!",
      mouse = "Quak! Maus gefangen?!", moonSuck = "QUAK! Der Mond saugt an meinen Federn!",
      wake = "Quak! Wer hat den Wecker gestellt?!",
      win = "Majestaetisch durch den Traum!", lose = "Quak... ich traeum lieber vom Teich.",
    },
    orange = {
      start = "SCHLAFEN? ICH? NIEMALS! GAS!",
      pass = { "Aus dem Weg, Traumtaenzer!", "MRAAOW! Auch im Traum von hinten!", "Kurven gibts im Traum nicht!" },
      boost = "ORANGE-STERNEN-RAKETE!!", jump = "HAAAA! WELTRAUM-KATER!",
      stall = "Wer hat hier eine Decke hingelegt?!", wall = "HEY! DAS POLSTER STAND VORHIN NICHT DA!",
      puddle = "MILCH! MEINE MILCH!", fall = "WAAAH! WO IST DER BODEN HIN?!",
      basket = "BOING! NOCHMAL! NOCHMAL!", sheepHit = "SCHAF! MEINS!", sheepOk = "Schafe zaehlen? Ich zaehle nur bis eins!",
      pillowHit = "KISSEN! ICH FAUCH DICH AN!", pillowOk = "Ha! Kissen hat Angst vor mir!",
      star = "STERN! FUER MICH! ALLES FUER MICH!", fish = "FISCH! FISCH! FISCH!",
      mouse = "MAUS! Moment... die ist ja aus Plastik.", moonSuck = "DER MOND SAUGT MEINE GEHIRNZELLE!",
      wake = "WAS KLINGELT DA?! EGAL, GAS!",
      win = "Alle Traum-Leckerli gehoeren mir!", lose = "Gehirnzelle... schlaeft noch...",
    },
    baby = {
      start = "Heia machen... brumm brumm!",
      pass = { "Hihi! Tschuess Traum-Miezi!", "Brumm! Baby-Traum-Tempo!", "Gugu! Schneller!" },
      boost = "SCHNULLER-STERNEN-RAKETE!", jump = "HUIII! ZU DEN STERNEN!",
      stall = "Schnuller in die Wolke gefallen!", wall = "Bumm! Weich! Nochmal!",
      puddle = "Milch! Flaesschen!", fall = "Uaaah! Runtergepurzelt!",
      basket = "Hihi! Boing boing!", sheepHit = "Maeh! Kuscheln!", sheepOk = "Winke winke, Schaefchen!",
      pillowHit = "Kissen! Hihi!", pillowOk = "Kissen fliegt vorbei!",
      star = "Sternchen! Haben!", fish = "Fischi! Hihi!",
      mouse = "Mausi gefangen!", moonSuck = "Uaaah! Der Mond pustet nicht, der saugt!",
      wake = "Uaaah! Wecker! Noch nicht aufwachen!",
      win = "Gugu! Goldene Rassel im Traum!", lose = "Muede... weiterschlafen...",
    },
    dobby = {
      start = "Dobby traeumt von sauberen Wolken, Meister!",
      pass = { "Dobby saugt den Traum-Abstand weg!", "Turbo-Saugmodus aktiv!", "Platz da! Dobby putzt das Weltall!" },
      boost = "SAUG-TURBO! WRUUUM!", jump = "DOBBY IST EIN RAUMSCHIFF!",
      stall = "Buerste in der Decke... Bitte reinigen!", wall = "BUMP! Weiches Hindernis erkannt!",
      puddle = "Milch auf dem Boden! Dobby muss saugen!", fall = "Fehler: Boden nicht gefunden!",
      basket = "BOING! Dobby wurde aufgefangen!", sheepHit = "Wolle in der Buerste!", sheepOk = "Schaf umfahren, Meister!",
      pillowHit = "Kissen-Fussel! Hilfe!", pillowOk = "Kissen ausgewichen, Meister!",
      star = "Sternenstaub gesaugt!", fish = "Fisch gesaugt... Dobby bringt ihn Lola!",
      mouse = "Maus-Sensor: Maus erkannt!", moonSuck = "DER MOND IST DOBBYS GROSSER BRUDER?!",
      wake = "Wecker erkannt! Dobby beeilt sich, Meister!",
      win = "Dobby ist ein freier Traum-Sieger!", lose = "Dobby braucht die Ladestation...",
    },
    peng_m = {
      start = "Ein Gentleman traeumt in Frack!",
      pass = { "Gestatten, Traumklasse!", "Verbindlichsten Dank, tschuess!", "Mit Contenance durchs All!" },
      boost = "ANTARKTIS-STERNEN-EXPRESS!", jump = "FRACK-FLUG INS WELTALL!",
      stall = "Kurz die Sterne betrachtet!", wall = "Verzeihung, Polster!",
      puddle = "Milch auf dem Frack, unerhoert!", fall = "Ein Gentleman faellt mit Stil!",
      basket = "Welch weiche Landung!", sheepHit = "Unerhoert, ein Schaf!", sheepOk = "Hoeflicher Gruss ans Schaf!",
      pillowHit = "Ein Kissen? Wie unhoeflich!", pillowOk = "Galant ausgewichen!",
      star = "Ein Wunsch, wie apart!", fish = "Ein Fisch vom Himmel! Vorzueglich!",
      mouse = "Eine Maus, nun ja.", moonSuck = "Der Mond hat keine Manieren!",
      wake = "Der Wecker, wie unpuenktlich!",
      win = "Ein Triumph unter Sternen!", lose = "Ein Gentleman verliert im Schlaf.",
    },
    peng_f = {
      start = "Schleife sitzt, der Traum beginnt!",
      pass = { "Pirouette durch die Wolken!", "Schick ueberholt!", "Mit Sternenglanz vorbei!" },
      boost = "GLITZER-STERNEN-TURBO!", jump = "PIROUETTE IM ALL!",
      stall = "Kurz die Sterne bewundert!", wall = "Huch, weiches Polster!",
      puddle = "Oh, Milch auf den Fuessen!", fall = "Huch! Ich bin gepurzelt!",
      basket = "Boing! Wie ein Trampolin!", sheepHit = "Oh je, Wolle in der Schleife!", sheepOk = "Ein Knicks fuers Schaefchen!",
      pillowHit = "Kissen auf die Schleife!", pillowOk = "Grazioes am Kissen vorbei!",
      star = "Sternschnuppe! Ich wuensch mir Glitzer!", fish = "Ein Fisch im Flug, wie im Ballett!",
      mouse = "Maus gefangen, wie putzig!", moonSuck = "Der Mond will meine Schleife!",
      wake = "Oh nein, der Wecker! Schnell ins Ziel!",
      win = "Koenigin der Traeume!", lose = "Ein Fischbroetchen und weiterschlafen.",
    },
    owl = {
      start = "Eulen traeumen tagsueber. Bitte leise!",
      pass = { "Selbst im Traum habe ich recht!", "Logisch ueberholt!", "Das ist mein Solo!" },
      boost = "TRAUMTHEATER-SOLO! VOLLGAS!", jump = "ZUENDUNG! ALLE WERTE NORMAL!",
      stall = "Endlosschleife... gleich hab ich's!", wall = "Weiche Wand? Physikalisch Unfug!",
      puddle = "Milch im Orbit? Unlogisch!", fall = "Absturz! Speichern nicht vergessen!",
      basket = "BOING! Elastischer Stoss, klar!", sheepHit = "Schaf Nummer 404!", sheepOk = "Schafe zaehlen? Schon erledigt!",
      pillowHit = "Pfff! Alles Federn von Kollegen!", pillowOk = "Kissen abgefangen, theoretisch!",
      star = "Eigentlich ist das ein Meteor!", fish = "Fischregen, Wahrscheinlichkeit null!",
      mouse = "Eine Maus! Ganz ohne Kabel!", moonSuck = "DER MOND HAT KEINEN SAUGMODUS!",
      wake = "Wecker? Ich habe Schlummern programmiert!",
      win = "Luzides Fahren. Kann nicht jeder.", lose = "War ja nur ein Traum. Zaehlt nicht!",
    },
    unicorn = {
      start = "Zaehne geputzt? Dann ab ins Traumland!",
      pass = { "Pssst! Ich ueberhole ganz leise!", "Wer zuerst schlaeft, gewinnt!", "Noch ein Kapitel, dann Licht aus!" },
      boost = "REGENBOGEN! ENDLICH MEIN REVIER!", jump = "ZEHN, NEUN, ACHT... HUI!",
      stall = "Nur eine Seite vorlesen...", wall = "Weiche Waende! Sehr vernuenftig!",
      puddle = "Warme Milch! Genau richtig!", fall = "Plumps! Nichts passiert, weiter geht's!",
      basket = "BOING! Aber nacheinander!", sheepHit = "Schaf Nummer drei, bitte hinlegen!", sheepOk = "Eins, zwei, viele Schafe!",
      pillowHit = "Kissenschlacht? Ich kenne keine Gnade!", pillowOk = "Daneben! Kissen aufschuetteln!",
      star = "Ich wuensch mir: er repariert die Spuele!", fish = "Es regnet Abendbrot!",
      mouse = "Maeuschen, du gehoerst ins Bett!", moonSuck = "DER MOND WAR SICHER SEINE IDEE!",
      wake = "Aufstehen! Wer hat den Wecker gebaut?",
      win = "Ausgetraeumt! Ich hab gewonnen!", lose = "Schlaf drueber. Morgen gewinnen wir!",
    },
    ferret = {
      start = "Ich traeume von perfekter Stroemung!",
      pass = { "Auf Wolke sieben vorbei!", "Darf ich? Danke, traumhaft!", "Schoenen Traum noch!" },
      boost = "STERNENWIND! WUSCH!", jump = "AUFTRIEB BIS ZUM MOND!",
      stall = "Die Rechnung laeuft noch...", wall = "Uff! Weiche Wand, lieber Traum!",
      puddle = "Milch! Schoen zaehfluessig!", fall = "Huch! Kein Auftrieb mehr!",
      basket = "BOING! Darf ich nochmal?", sheepHit = "Entschuldige, Schaefchen!", sheepOk = "Gute Nacht, Schaefchen!",
      pillowHit = "Kissenschlacht! Ich mach mit!", pillowOk = "Daneben! Hoher Luftwiderstand!",
      star = "Ich wuensch mir: alle gewinnen!", fish = "Fische! Die Besten der Stroemung!",
      mouse = "Willst du mitfahren, Maus?", moonSuck = "WAS FUER EIN SOG!",
      wake = "Nur noch eine Simulation! Bitte!",
      win = "Traumhaft! Und jetzt kuscheln!", lose = "Schoen war's! Gleich nochmal traeumen!",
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
