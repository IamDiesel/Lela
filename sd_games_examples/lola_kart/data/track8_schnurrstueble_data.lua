-- Lola-Kart 3D · Strecke 8 "Schnurrstueble-Weihnacht": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS inklusive optionaler Track-Hooks, die von den
-- gemeinsamen Modulen generisch abgefragt werden (kein trackIdx-Sonderfall noetig):
--   build, loadAssets, unloadAssets, camLim, skyClear, zoneNames, zoneCallouts,
--   launchTxt, hudCol, padCol, drawDecorWorld, drawDecorScreen, drawMinimapDecor
--
-- Fahrer-Sprueche fuer diese Strecke liefert G.trackQuip(drvIdx, key, fallback).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function J8() return G.J8 or {} end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 8, name = "Schnurrstueble-Weihnacht", short = "Stueble", gantry = "SCHNURRSTUEBLE-CUP",
    laps = { 2, 3, 3 },
    sun = { -0.40, 0.80, 0.45, 0.26 },   -- Richtung zum Licht x, y, z und Staerke
    boostTxt = "ZUCKERSTANGEN-TURBO!!", startTxt = "Ab ins Winterwunderland!",
    stallTxt = "Im Tiefschnee stecken geblieben!", puddleTxt = "Pfffft! Schneewehe!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "SCHNURRSTUEBLE-SCHANZE!!",
    iceTxt = "GLATTEIS! Gaaanz vorsichtig...",
    -- Kamera-Grenzen (Welt groesser als bei Strecke 1-7)
    camLim = { xMax = 560.0, zMax = 650.0, yMin = -2.0, yMax = 95.0 },
    skyClear = { 18, 26, 70 },
    hudCol = { 120, 200, 255 },
    padCol = { 214, 36, 52 },
    zoneNames = {
      "STUEBLE-VORPLATZ", "GLUEHWEIN-WIESE", "STUEBLE-SCHANZE", "TALSTRASSE",
      "ABZWEIG STUEBLE", "ZIMTWALD-KEHRE", "LATERNEN-AUFFAHRT", "LICHTER-ZIEL",
    },
    zoneCallouts = {
      [2] = "HINTERS STUEBLE! GLUEHWEIN-WIESE!",
      [3] = "AB AUF DIE SCHANZE! VOLLGAS!",
      [4] = "TALSTRASSE! VORSICHT, RENTIER-WECHSEL!",
      [5] = "RECHTS ZUM SCHNURRSTUEBLE!",
      [6] = "ZIMTWALD-KEHRE! ACHTUNG RODLER!",
      [7] = "DEN LATERNEN NACH!",
      [8] = "DIE LICHTER VOM STUEBLE!",
    },
    build = function() G.buildSchnurr3D() end,
    loadAssets = function() if G.J8 then G.J8.loadAssets() end end,
    unloadAssets = function() if G.J8 then G.J8.unloadAssets() end end,
    drawDecorWorld = function(now) if J8().drawDecorWorld then J8().drawDecorWorld(now) end end,
    pushMeshes = function(now, near) J8().pushMeshes(now, near) end,
    drawDecorScreen = function(now) if J8().drawDecorScreen then J8().drawDecorScreen(now) end end,
    drawMinimapDecor = function() if J8().drawMinimapDecor then J8().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel:
  --   start, boost, jump (Schanze), puddle (Schneewehe), ice, stall, wall, pass{},
  --   snowballHit/Ok, reindeerHit/Ok, rodlerHit/Ok, win, lose
  local QUIPS = {
    lola = {
      start = "Schnee! Kurze Beine, tiefe Spuren!",
      pass = { "Miau! Frohe Weihnachten, tschuess!", "Kurze Beine, schnelle Kufen!", "Lola bringt die Bescherung!" },
      boost = "ZUCKERSTANGEN-MIAU-TURBO!", jump = "HUI! LOLA KANN SKISPRINGEN!",
      puddle = "Iiih! Kalte Pfoten im Schnee!", ice = "Krallen raus! Glatteis!",
      stall = "Im Schnee versunken... nur die Ohren gucken raus!", wall = "Miau! Leitplanke!",
      snowballHit = "PFFT! Schnee im Fell!", snowballOk = "Daneben, Schneemann!",
      reindeerHit = "Huch! Das Rentier ist ja riesig!", reindeerOk = "Frohe Weihnachten, Rentier!",
      rodlerHit = "Rodler im Weg! Miau!", rodlerOk = "Ueber den Rodel gehuepft!",
      win = "Ab vor den Kachelofen!", lose = "Erst mal ein warmes Milchbad...",
    },
    snuggles = {
      start = "Mit langen Beinen durch den Tiefschnee!",
      pass = { "Lange Beine, kurze Rede: tschuess!", "Elegant durchs Winterwunderland!", "Kater-Schritt im Schnee!" },
      boost = "LANGBEIN-ZUCKERSTANGEN-TURBO!", jump = "DER LAENGSTE SATZ VON DER SCHANZE!",
      puddle = "Bah! Schnee bis zum Bauch!", ice = "Selbst lange Beine rutschen hier...",
      stall = "Feststecken? Ich? Ich posiere nur!", wall = "Autsch! Die Leitplanke hat Ecken!",
      snowballHit = "Fauch! Wer wirft da?!", snowballOk = "Zu langsam fuer meine Beine!",
      reindeerHit = "Ein Rentier mit noch laengeren Beinen?!", reindeerOk = "Rentier mit Stil umrundet!",
      rodlerHit = "Rodel unter meinen Pfoten!", rodlerOk = "Mit einem Schritt ueber den Rodler!",
      win = "Der Platz am Kamin gehoert mir!", lose = "Mehr Thunfisch im Advent!",
    },
    fox = {
      start = "Ein Fuchs im Schnee hinterlaesst die beste Spur!",
      pass = { "Fuchsschlau durch den Winterwald!", "Ich kenne den Zimtwald!", "Rotes Fell, weisser Schnee, tschuess!" },
      boost = "FUCHS-SCHLITTEN-SPRINT!", jump = "FUCHS-SPRUNG VON DER SCHANZE!",
      puddle = "Mausesprung in die Schneewehe!", ice = "Glatteis? Fuchs auf leisen Pfoten!",
      stall = "Kurz nach Maeusen unter dem Schnee gelauscht!", wall = "Die Planke war schlauer als ich...",
      snowballHit = "Volltreffer auf die Lunte!", snowballOk = "Ausgefuchst, Schneemann!",
      reindeerHit = "Das Rentier hat mich ausgetrickst!", reindeerOk = "Rentier ueberlistet!",
      rodlerHit = "Rodler auf meiner Faehrte!", rodlerOk = "Flink am Rodler vorbei!",
      win = "Der Hochsitz-Jaeger hat mich nicht gesehen!", lose = "Ab in den warmen Bau...",
    },
    duck = {
      start = "Quak! Winterkrone sitzt!",
      pass = { "Quak! Watschel-Weihnacht!", "Platz fuer die Schnee-Hoheit!", "Gefrorener Teich? Mein Revier!" },
      boost = "QUAK-ZUCKERSTANGEN-TURBO!", jump = "QUAK! ICH FLIEGE DOCH NACH SUEDEN!",
      puddle = "Quak! Schnee im Gefieder!", ice = "Endlich Schlittschuh-Watscheln!",
      stall = "Quak... festgefroren!", wall = "Quak! Krone gegen Leitplanke!",
      snowballHit = "QUAK! Kalter Gruss!", snowballOk = "Hoheitsvoll ausgewichen!",
      reindeerHit = "Quak! Rentier-Hoheit hat Vorfahrt!", reindeerOk = "Koenigliches Rentier gegruesst!",
      rodlerHit = "Quak! Mein Platz auf dem Rodel!", rodlerOk = "Ueber den Rodel geflattert!",
      win = "Majestaetisch durch den Schnee!", lose = "Quak... mir ist kalt am Schnabel.",
    },
    orange = {
      start = "Schnee?! Egal! Vollgas!",
      pass = { "Aus dem Weg, Schneemaenner!", "Ein Oranger kennt keinen Winter!", "MRAAOW! Bescherung von hinten!" },
      boost = "ORANGE-GLUEHWEIN-TURBO!!", jump = "HAAAA! WER BRAUCHT SCHON BREMSEN?!",
      puddle = "SCHNEE IST NUR KALTES WASSER! IGITT!", ice = "WARUM IST DER BODEN SO RUTSCHIG?!",
      stall = "Wer hat hier so viel Schnee hingeschuettet?!", wall = "HEY! DIE PLANKE STAND VORHIN NICHT DA!",
      snowballHit = "KAMPF DEM SCHNEEMANN!!", snowballOk = "Ha! Daneben, Karottennase!",
      reindeerHit = "RENTIER! ICH WILL DEIN GEWEIH!", reindeerOk = "Das Rentier hat Angst vor mir!",
      rodlerHit = "RODLER?! DAS IST MEINE STRASSE!", rodlerOk = "Ueber den Rodler drueber! Boss!",
      win = "Alle Weihnachtsplaetzchen gehoeren mir!", lose = "Gehirnzelle eingefroren...",
    },
    baby = {
      start = "Schnee! Brumm brumm! Gaga!",
      pass = { "Hihi! Schneeflocken fangen!", "Brumm! Weihnachtsmann-Tempo!", "Gugu! Tschuess, Schneemann!" },
      boost = "PLAETZCHEN-RAKETE!", jump = "HUIII! BABY KANN FLIEGEN!",
      puddle = "Hihi! Schneeengel machen!", ice = "Rutschi rutschi! Hihi!",
      stall = "Schnuller im Schnee verloren!", wall = "Bumm! Nochmal!",
      snowballHit = "Uaaah! Kalt im Gesicht!", snowballOk = "Hihi, nicht getroffen!",
      reindeerHit = "Grosses Brumm-Tier! Uaaah!", reindeerOk = "Rentier winke winke!",
      rodlerHit = "Ich will auch rodeln!", rodlerOk = "Hihi! Rodel-Hops!",
      win = "Gugu! Goldene Rassel unterm Baum!", lose = "Muede... Mittagsschlaf im Schlitten...",
    },
    dobby = {
      start = "Dobby hat Winterreifen und 100% Akku!",
      pass = { "Dobby saugt die Schneeflocken weg!", "Schneeschieber-Modus aktiv!", "Platz da! Dobby raeumt!" },
      boost = "SCHNEEFRAES-TURBO! WRUUUM!", jump = "FLIEGENDER SCHNEESAUGER!",
      puddle = "BZZZT! Schnee im Staubbehaelter!", ice = "Fehler 101: Buersten ohne Grip!",
      stall = "Akku kalt... Leistung gedrosselt...", wall = "BUMP! Leitplanke erkannt!",
      snowballHit = "Schneeball im Saugschacht!", snowballOk = "Schneeball umgangen, Meister!",
      reindeerHit = "Huch! Ein Rentier im Saugpfad!", reindeerOk = "Rentier freundlich umfahren!",
      rodlerHit = "Rodler blockiert den Saugweg!", rodlerOk = "Rodler-Sensor: ausgewichen!",
      win = "Meister! Dobby hat die Bescherung gewonnen!", lose = "Dobby braucht eine warme Ladestation...",
    },
    peng_m = {
      start = "Endlich ein Klima fuer einen Gentleman!",
      pass = { "Gestatten, Eisklasse!", "Auf Schnee gleite ich wie auf Seide!", "Winterliche Empfehlung, tschuess!" },
      boost = "ANTARKTIS-ZUCKERSTANGEN-EXPRESS!", jump = "FRACK-FLUG VON DER SCHANZE!",
      puddle = "Ah, wie daheim!", ice = "Glatteis? Mein Heimvorteil!",
      stall = "Kurz die Aussicht genossen!", wall = "Verzeihung, Leitplanke!",
      snowballHit = "Unerhoert! Schnee auf dem Frack!", snowballOk = "Mit Contenance ausgewichen!",
      reindeerHit = "Pardon, Herr Rentier!", reindeerOk = "Ein hoeflicher Gruss ans Rentier!",
      rodlerHit = "Ein Rodler ohne Manieren!", rodlerOk = "Galant ueber den Rodel!",
      win = "Ein Triumph im Pulverschnee!", lose = "Ein Gentleman schaetzt auch Gluehwein.",
    },
    peng_f = {
      start = "Schleife sitzt, Schnee glitzert!",
      pass = { "Pirouette im Pulverschnee!", "Schick in den Advent, tschuess!", "Winterzauber mit Tempo!" },
      boost = "GLITZER-SCHNEE-TURBO!", jump = "PIROUETTE VON DER SCHANZE!",
      puddle = "Herrlich, ein Schneebad!", ice = "Eiskunstlauf-Zeit!",
      stall = "Kurz die Schneeflocken bewundert!", wall = "Huch, die Planke kam ploetzlich!",
      snowballHit = "Oh je, meine Schleife ist voller Schnee!", snowballOk = "Grazioes ausgewichen!",
      reindeerHit = "Oh! Ein Rentier mit Glocke!", reindeerOk = "Ein Knicks fuers Rentier!",
      rodlerHit = "Vorsicht mit dem Rodel, Liebes!", rodlerOk = "Elegant ueber den Rodel getanzt!",
      win = "Koenigin des Schnurrstueble!", lose = "Ein Punsch waermt auch den Verlierer.",
    },
    owl = {
      start = "Kein Kristall gleicht dem anderen. Los!",
      pass = { "Reibung? Alles Kopfrechnen!", "Stille Nacht? Nicht mit mir!", "Eine Schneeeule waere jetzt neidisch!" },
      boost = "STROMGITARREN-GLOECKCHEN-TURBO!", jump = "K-PUNKT GENAU BERECHNET!",
      puddle = "Schnee ist auch nur Wasser. Leider.", ice = "Haftreibung null! Faszinierend!",
      stall = "System eingefroren!", wall = "Die Planke ist nicht normgerecht!",
      snowballHit = "Treffer! Ein Zufallswert!", snowballOk = "Flugbahn vorhergesagt!",
      reindeerHit = "Rentiere fliegen? Dieses jedenfalls nicht!", reindeerOk = "Gruesst mir die Rentier-Band!",
      rodlerHit = "Rodler haben hier Nachrang!", rodlerOk = "Ueberfluegelt! Wortwoertlich!",
      win = "Zugabe unterm Tannenbaum!", lose = "Der Schnee war falsch gerundet!",
    },
    unicorn = {
      start = "Muetze auf, Schal zu, Handschuhe an!",
      pass = { "Schneeballschlacht erst in der Pause!", "Wer friert, faehrt zu langsam!", "Ich hol schon mal den Kakao!" },
      boost = "SCHLITTEN-SCHUBS! JUHU!", jump = "GANZ HOCH! WINKT MAL ALLE!",
      puddle = "Schnee im Schuh! Der Klassiker!", ice = "Kleine Schritte! Kleine Schritte!",
      stall = "Moment, mir fehlt ein Handschuh!", wall = "Die Planke wollte auch mitspielen!",
      snowballHit = "Wer war das? Ich zaehle bis drei!", snowballOk = "Nicht ins Gesicht, hatten wir gesagt!",
      reindeerHit = "Oh! Verwandtschaft!", reindeerOk = "Schoenes Geweih! Ich bleib beim Horn!",
      rodlerHit = "Entschuldigung! Pflaster? Pusten?", rodlerOk = "Festhalten, ihr macht das super!",
      win = "Gewonnen! Kinderpunsch fuer alle!", lose = "Im Warten bin ich Profi. Kakao!",
    },
    ferret = {
      start = "Frische Luft! Perfekte Stroemung!",
      pass = { "Komm in meinen Windschatten, da ist es warm!", "Ganz laminar vorbei! Juhu!", "Frohes Fest, bis gleich!" },
      boost = "SCHNEESTURM VON HINTEN!", jump = "ICH FLIEGE WIE EINE FLOCKE!",
      puddle = "Uiuiui, Pulverschnee im Kittel!", ice = "Reibung gleich null! Wie im Lehrbuch!",
      stall = "Turbine eingefroren! Moment!", wall = "Ups, Planke! Tschuldigung!",
      snowballHit = "Guter Wurf! Schoene Flugbahn!", snowballOk = "Fast! Wind von links beachten!",
      reindeerHit = "Oh, bist du flauschig!", reindeerOk = "Hallo Rentier! Tschuess Rentier!",
      rodlerHit = "Entschuldige! Alles heil?", rodlerOk = "Tolle Rodellinie! Weiter so!",
      win = "Gewonnen! Ich geb Kakao aus!", lose = "Macht nix, der Kakao ist warm!",
    },
  }

  --- Strecken-spezifischer Spruch; faellt auf G.getQuip bzw. `fallback` zurueck.
  -- Liefert fuer Strecke 8 die Winter-Sprueche, fuer alle anderen Strecken das bisherige Verhalten.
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
