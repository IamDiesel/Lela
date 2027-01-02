-- Lola-Kart 3D · Strecke 15 "Freibad Wasserscheu": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS samt Hooks (Bau, Laufzeit, Zeichnen); der Code dazu steht in
-- tracks/track15_freibad.lua (Namensraum G.S15).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function S() return G.S15 or {} end
  --- Wie beim Tempel: Der Code wird erst geladen, wenn die Strecke gefahren wird, und danach wieder vergessen (Speicher auf dem Tab5).
  local function load()
    if not G.S15 then game.load_module("tracks/track15_freibad.lua", true)(G) end
    return G.S15
  end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 15, name = "Freibad Wasserscheu", short = "Freibad", gantry = "FREIBAD WASSERSCHEU",
    laps = { 2, 3, 3 },   -- Erkunden, Wellengang, Badeschluss; bei 2 Runden kommt beides zusammen
    sun = { 0.46, 0.76, -0.46, 0.34 },
    boostTxt = "PLANSCH-TURBO!!", startTxt = "Das Drehkreuz ist auf!",
    stallTxt = "Badekappe im Auspuff!", puddleTxt = "PLATSCH! NASSE PFOTEN!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "AAAB... SPRUNG!",
    camLim = { xMax = 760.0, zMax = 640.0, yMin = -20.0, yMax = 160.0 },
    previewCam = { cx = 190, cy = 62, cz = 96, lx = 350, ly = 14, lz = 250, fov = 262 },
    skyClear = { 96, 190, 244 },
    hudCol = { 90, 214, 240 },
    padCol = { 255, 190, 60 },
    zoneNames = { "EINGANG", "FUSSBECKEN", "BABYBECKEN", "RUTSCHENBERG", "ROSA RUTSCHE", "STROEMUNGSKANAL", "KIOSK", "LIEGEWIESE", "BEACHVOLLEYBALL", "SPIELPLATZ", "WELLENBAD", "ZEHNER", "SPRUNGBECKEN", "RAUPENTUNNEL", "SCHWARZES LOCH", "KAMIKATZE", "LEERES BECKEN" },
    zoneCallouts = {
      [2] = "FUSSBECKEN! BITTE ALLE VIER PFOTEN!",
      [3] = "BABYBECKEN! WARUM IST DAS WASSER SO WARM?",
      [4] = "RUTSCHENBERG! NICHT DRAENGELN!",
      [5] = "ROSA RUTSCHE! HUIII!",
      [6] = "STROEMUNGSKANAL! IN DER MITTE SCHIEBT ES!",
      [7] = "KIOSK! POMMES GEGEN WESPEN!",
      [8] = "LIEGEWIESE! HANDTUCH HEISST MEINS!",
      [9] = "BEACHVOLLEYBALL! KOPF RUNTER!",
      [10] = "SPIELPLATZ! DIE WIPPE HEBT AB!",
      [11] = "WELLENBAD! NUR FUER MUTIGE PFOTEN!",
      [12] = "DER ZEHNER! NICHT NACH UNTEN SCHAUEN!",
      [17] = "DAS WASSER IST WEG! ALLES LIEGT NOCH DA!",
    },
    build = function() load() G.buildFreibad3D() end,
    loadAssets = function() load().loadAssets() end,
    unloadAssets = function() if G.S15 then G.S15.unloadAssets() G.S15, G.buildFreibad3D = nil, nil end end,
    update = function(dt, now, pl) if S().update then S().update(dt, now, pl) end end,
    pushMeshes = function(now, near, cx, cy, cz) S().pushMeshes(now, near, cx, cy, cz) end,
    drawMinimapDecor = function() if S().drawMinimapDecor then S().drawMinimapDecor() end end,
    aiLane = function(r, i) if S().leben and S().leben.aiLane then return S().leben.aiLane(r, i) end end,
    airTrick = function(r, pressed, now) return S().leben and S().leben.airTrick and S().leben.airTrick(r, pressed, now) end,
    canFlip = function(r) return S().leben and S().leben.canFlip and S().leben.canFlip(r) end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel: start, pass{}, boost, jump (Sprung vom Zehner), stall, wall, puddle, ball (Strandball, Hit/Ok),
  --   wespe (Wespenstich), eimer (Wassereimer), pfiff (Kralles Trillerpfeife oder Rettungsring), bauch (Bauchplatscher), win, lose
  local QUIPS = {
    lola = {
      start = "Ich bade nicht. Ich erscheine.", pass = { "Diese Liege gehoert mir!", "Platz da, Strandprinzessin!", "Nicht spritzen, mein Fell!" },
      boost = "LOLA IM STURZFLUG!", jump = "ICH SPRINGE! MIT KROENCHEN!", stall = "Kroenchen ins Becken gefallen...", wall = "Aua! Wer stellt hier Zaeune auf?", puddle = "Nass! Ich bin NASS!",
      ballHit = "Nicht ins Gesicht!", ballOk = "Lola spielt nicht mit dem Volk!", wespeHit = "Die war eifersuechtig!", eimerHit = "Meine Frisur! Drei Stunden!", pfiffHit = "Mich pfeift niemand an!",
      bauch = "Das war Absicht. Kunst.", win = "Und ich bin fast trocken geblieben!", lose = "Ich war schon frueher beim Fototermin.",
    },
    snuggles = {
      start = "Badekappe sitzt. Zylinder darueber.", pass = { "Verzeihung, Bahn eins bitte!", "Nach mir, werte Schwimmer!", "Langbein krault vorbei!" },
      boost = "MIT SCHWUNG INS VERGNUEGEN!", jump = "EIN GENTLEMAN SPRINGT KOPFUEBER!", stall = "Monokel beschlagen, Moment!", wall = "Pardon, werter Zaun!", puddle = "Und das im Badeanzug von 1910!",
      ballHit = "Der Ball war im Abseits!", ballOk = "Elegant ausgewichen!", wespeHit = "Impertinentes Insekt!", eimerHit = "Eine Dusche war nicht bestellt!", pfiffHit = "Mein Herr! Dieser Ton!",
      bauch = "Haltungsnote: bedauerlich.", win = "Ein Sprung von Welt!", lose = "Ich habe noch die Handtuecher gefaltet.",
    },
    fox = {
      start = "Eintritt? Ich kenn den Zaun!", pass = { "Psst, Hintereingang!", "War das dein Handtuch?", "Abkuerzung, Freunde!" },
      boost = "FUCHS IM FREIBAD!", jump = "FLUCHT UEBER DEN ZEHNER!", stall = "Nur kurz die Schliessfaecher geprueft!", wall = "Hier war gestern noch ein Loch!", puddle = "Spuren verwischt!",
      ballHit = "Autsch! Zeugen?", ballOk = "Den sah ich kommen!", wespeHit = "Die wollte meine Pommes!", eimerHit = "Eine Falle! Klassiker!", pfiffHit = "Ich war es nicht, Herr Kralle!",
      bauch = "Der Plan hatte eine Luecke.", win = "Der Pokal passt genau in die Badetasche!", lose = "Ich musste noch Liegen reservieren.",
    },
    duck = {
      start = "Quak! Endlich mein Element!", pass = { "Quak! Ente hat Vorschwimm!", "Quak, Bahn frei!", "Quak! Brot am Kiosk?" },
      boost = "QUAK! SCHWIMMFLUEGEL AN!", jump = "QUAK! ENTE KOPFUEBER!", stall = "Quak... Pommes im Schnabel!", wall = "Quak! Wer zaeunt Wasser ein?", puddle = "Quak! Herrlich!",
      ballHit = "Quak! Der Ball ist kein Ei!", ballOk = "Quak! Weggetaucht!", wespeHit = "Quak! Die piekst!", eimerHit = "Quak! Nochmal bitte!", pfiffHit = "Quak! Ich darf hier wohnen!",
      bauch = "Quak! Platt wie eine Flunder!", win = "Quak! Seepferdchen in Gold!", lose = "Quak... das Wasser war so schoen.",
    },
    orange = {
      start = "WASSER?! WER HAT WASSER BESTELLT?!", pass = { "WEG DA! MEINE LIEGE!", "MRAAOW! Vom Beckenrand gedraengelt!", "Handtuch weg, Platz weg!" },
      boost = "WASSERBOMBE! ALLE RAUS!!", jump = "ICH HASSE WASSEEEER!", stall = "WER HAT MEINE BADEHOSE?!", wall = "HEY! DUMMER ZAUN!", puddle = "NASS! NASS! NASS!",
      ballHit = "DER BALL HAT ANGEFANGEN!", ballOk = "Ha! Daneben!", wespeHit = "MEIN HINTERTEIL! SCHON WIEDER!", eimerHit = "WER WAR DAS MIT DEM EIMER?!", pfiffHit = "PFEIF DOCH SELBER!",
      bauch = "ZWEI PUNKTE?! SCHIEBUNG!", win = "DAS FREIBAD GEHOERT JETZT MIR!", lose = "Gehirnzelle... im Abfluss...",
    },
    baby = {
      start = "Planschi! Planschi!", pass = { "Hihi! Spritz!", "Brumm brumm, Boot!", "Winke, Entchen!" },
      boost = "SCHNULLER-RAKETE!", jump = "HUIII! TIEF!", stall = "Schwimmwindel voll!", wall = "Bumm! Zaun!", puddle = "Platsch! Nochmal!",
      ballHit = "Ball! Aua!", ballOk = "Hihi, Ball weg!", wespeHit = "Summ macht Aua!", eimerHit = "Dusche! Hihi!", pfiffHit = "Mann pfeift!",
      bauch = "Baby macht Platsch!", win = "Baby hat Seepferdchen!", lose = "Baby hat Sandkuchen gebacken.",
    },
    dobby = {
      start = "Dobby hat eine Badesocke!", pass = { "Dobby bittet um Verzeihung!", "Dobby darf rennen? Dobby rennt!", "Nicht rutschig fuer Dobby!" },
      boost = "DOBBY TAUCHT INS GLUECK!", jump = "DOBBY SPRINGT FREIWILLIG, SIR!", stall = "Dobbys Socke ist im Filter!", wall = "Boeser Dobby! Boeser Zaun!", puddle = "Dobbys Socke schwimmt weg!",
      ballHit = "Dobby hat den Ball gefangen! Mit dem Kopf!", ballOk = "Dobby duckt sich!", wespeHit = "Au! Dobby mag keine Wespen!", eimerHit = "Dobby wurde gewaschen!", pfiffHit = "Dobby ist nicht gerannt, Sir!",
      bauch = "Dobbys Bauch ist ganz rot!", win = "Dobby bekommt einen goldenen Schwimmreif!", lose = "Dobby hat die verlorenen Socken sortiert.",
    },
    peng_m = {
      start = "Endlich kaltes Wasser. Noot.", pass = { "Noot noot, Bahn frei!", "Zu warm hier, schnell weiter!", "Bauchrutschen hab ich erfunden!" },
      boost = "NOOT! EISKALT VORBEI!", jump = "PINGUIN IM FREIEN FALL! NOOT!", stall = "Kurz im Eisfach vom Kiosk gewesen.", wall = "Zaun am Becken? Foul!", puddle = "Aaah. Noch kaelter bitte!",
      ballHit = "Kopfball! Noot!", ballOk = "Abseits, Ball!", wespeHit = "Noot! Unsportlich!", eimerHit = "Danke! Endlich kuehl!", pfiffHit = "Gelbe Karte? Wofuer?!",
      bauch = "Auf Eis rutscht das besser!", win = "Noot! Vereinsrekord!", lose = "Ich stand noch fuer Fischstaebchen an.",
    },
    peng_f = {
      start = "Handtasche wasserdicht, los!", pass = { "Schatz, creme dich ein!", "Ellenbogen raus, Damenkraulen!", "Die Liege war reserviert!" },
      boost = "NOOT! KOEPPER IM FRACK!", jump = "HALT MEINE HANDTASCHE!", stall = "Sonnencreme ausgelaufen!", wall = "Wer baut denn hier Zaeune?", puddle = "Mein Frack ist wasserfest!",
      ballHit = "Wer wirft hier Baelle?!", ballOk = "Nicht mit mir, junger Ball!", wespeHit = "Na warte, du Brummer!", eimerHit = "Wer hat DICH denn erzogen, Eimer?", pfiffHit = "Junger Mann, nicht in diesem Ton!",
      bauch = "Kein Wort zu meinem Mann!", win = "Noot! Und die Frisur haelt!", lose = "Ich musste Kralle Manieren beibringen.",
    },
    girl = {
      start = "Aufgewaermt und abgeduscht!", pass = { "Kraul-Kick, vorbei!", "Mir nach, Schwimmgruppe!", "Schneller als der Wasserball!" },
      boost = "FLIEGENDER DELFIN!", jump = "HAIII-JA! VOM ZEHNER!", stall = "Schwimmbrille richten, weiter!", wall = "Der Zaun war staerker. Noch!", puddle = "Nasse Fuesse, trockener Humor!",
      ballHit = "Guter Aufschlag!", ballOk = "Geblockt!", wespeHit = "Autsch! Kleiner Gegner, grosser Stich!", eimerHit = "Abhaertung! Gehoert dazu!", pfiffHit = "Ich renne nicht, ich trainiere!",
      bauch = "Landung ueben wir nochmal!", win = "Goldmedaille im Turmspringen!", lose = "Ich hab noch einem Kaetzchen Schwimmen beigebracht.",
    },
    boy = {
      start = "Wasserlevel! Diesmal will ich es!", pass = { "Speedrun durchs Freibad!", "Skippe die Umkleide!", "GG, Beckenrand!" },
      boost = "SPLASH-COMBO x10!", jump = "SPRUNGTASTE GEDRUECKT HALTEN!", stall = "Lag im Nichtschwimmerbecken!", wall = "Kollision funktioniert. Aua!", puddle = "Wasserschaden!",
      ballHit = "Volltreffer vom Endboss Ball!", ballOk = "Hitbox gelesen!", wespeHit = "Vergiftet! Wo ist der Heiltrank?", eimerHit = "Umgebungsschaden!", pfiffHit = "Der Endgegner hat eine Pfeife!",
      bauch = "Landung verbuggt!", win = "Perfektes Ende freigeschaltet!", lose = "Ich hab alle Rutschen auf hundert Prozent.",
    },
    owl = {
      start = "Wassertemperatur: 23 Komma vier!", pass = { "Auftrieb berechnet, ueberholt!", "Chlorgehalt optimal!", "Physikalisch gesehen: hinter mir!" },
      boost = "WELLENBAD-METAL! WUMMS!", jump = "FALLZEIT: EINE KOMMA VIER SEKUNDEN!", stall = "Brille beschlagen! Moment!", wall = "Holzzaun! Haerte zwei. Aua!", puddle = "Verdunstungskaelte! Brr!",
      ballHit = "Impulserhaltung! Autsch!", ballOk = "Flugparabel vorhergesagt!", wespeHit = "Vespula vulgaris! Autsch!", eimerHit = "Zehn Liter aus vier Metern!", pfiffHit = "132 Dezibel! Unerhoert!",
      bauch = "Oberflaechenspannung unterschaetzt!", win = "Eintauchwinkel: exakt 90 Grad!", lose = "Ich habe die Fliesen gezaehlt. Alle.",
    },
    unicorn = {
      start = "Es war einmal eine kleine Nixe...", pass = { "Und das Einhorn schwamm voraus!", "Glitzer ist wasserfest!", "Kapitel drei: Ich bin vorn!" },
      boost = "REGENBOGEN IM RASENSPRENGER!", jump = "UND SIE SPRANG DURCH DIE WOLKEN!", stall = "Ein Kaetzchen reitet auf meinem Horn!", wall = "Oh! Ein Zaun ohne Maerchen!", puddle = "Meine Maehne kringelt sich!",
      ballHit = "Der Ball steckt fast auf dem Horn!", ballOk = "Kein Ball in dieser Geschichte!", wespeHit = "Oh weh, ein Bienchen in Boese!", eimerHit = "Eine Zauberdusche!", pfiffHit = "Und der Kater pfiff drei Mal...",
      bauch = "Und sie fiel... etwas flach.", win = "Und alle Katzen lernten schwimmen!", lose = "Ich habe am Beckenrand vorgelesen.",
    },
    ferret = {
      start = "Rutschen sind Tunnel mit Wasser!", pass = { "Ich kenn das Rohr dahinten!", "Komm mit, da wird es nass!", "Entschuldige, Rutschvorfahrt!" },
      boost = "FRETTCHEN-WASSERKRAFT!", jump = "FALLENERGIE! TURBINENTRAUM!", stall = "Nur kurz die Pumpe bewundert!", wall = "Ups! Kein Tunnel!", puddle = "Guter Pegelstand heute!",
      ballHit = "Der Ball wollte nur spielen!", ballOk = "Schoene Flugbahn, Ball!", wespeHit = "Aua! Gehoert wohl zum Naturschutz!", eimerHit = "Ausgleichsbehaelter! Genial!", pfiffHit = "Ich renne nur energiesparend!",
      bauch = "Viel Flaeche, wenig Tiefgang!", win = "Gewonnen! Eis fuer alle!", lose = "Ich hab mir die Umwaelzpumpe angesehen.",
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
