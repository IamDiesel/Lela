-- Lola-Kart 3D · Strecke 14 "Schnurrtempel": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS samt Hooks (Bau, Laufzeit, Zeichnen); der Code dazu steht in
-- tracks/track14_tempel.lua (Namensraum G.S14).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function S() return G.S14 or {} end
  --- Der Code der Strecke wird erst geladen, wenn sie gefahren wird, und danach wieder vergessen: Auf dem Tab5 teilen
  --- sich alle Strecken 5 MB, auch wer die Burg faehrt, wuerde sonst dafuer bezahlen.
  local function load()
    if not G.S14 then game.load_module("tracks/track14_tempel.lua", true)(G) end
    return G.S14
  end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 14, name = "Schnurrtempel", short = "Tempel", gantry = "SCHNURRTEMPEL",
    laps = { 2, 3, 3 },   -- Erkunden, umgestuerzter Urwaldriese, Hochwasser; bei 2 Runden kommt beides zusammen
    sun = { 0.42, 0.72, -0.55, 0.30 },
    boostTxt = "SCHNURR-TURBO!!", startTxt = "Auf zur goldenen Katze!",
    stallTxt = "Liane verheddert!", puddleTxt = "PLATSCH! NASSE PFOTEN!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "FESTHALTEN! LIANE!",
    camLim = { xMax = 640.0, zMax = 860.0, yMin = -60.0, yMax = 160.0 },
    -- Kamera fuer das Menue-Vorschaubild (core/dev_shot.lua)
    previewCam = { cx = 346, cy = 24, cz = 398, lx = 298, ly = 53, lz = 610, fov = 262 },
    skyClear = { 120, 200, 235 },
    hudCol = { 250, 206, 80 },
    padCol = { 40, 180, 170 },
    caveLight = { .46, .50, .68, lamps = 1.0, head = .4, thick = { .70, .80, .66 } },     -- Farbstich und Lampenstaerke unter Tage (render/atmosphere.lua)
    zoneNames = { "PRACHTALLEE", "DSCHUNGELPFAD", "HAENGEBRUECKE", "FUNKELHOEHLE", "TEMPELGALERIE", "TEMPELHOF", "SCHATZKAMMER", "KRISTALLGROTTE", "LIANENSPRUNG", "DSCHUNGELUFER", "WURZELTUNNEL", "PENDELSTEG", "BAUMRIESE", "WIPFELPFAD" },
    zoneCallouts = {
      [2] = "DSCHUNGELPFAD! NICHT AUF DIE PLATTEN!",
      [3] = "HAENGEBRUECKE! SIE HAELT. MEISTENS.",
      [4] = "FUNKELHOEHLE! ALLES GLITZERT!",
      [5] = "TEMPELGALERIE! ACHTUNG, GRAETEN!",
      [6] = "DER TEMPELHOF! VERBEUGEN!",
      [7] = "SCHATZKAMMER! NUR GUCKEN!",
      [8] = "KRISTALLGROTTE! PSST!",
      [10] = "DSCHUNGELUFER! DAS FAULTIER GRUESST!",
      [11] = "WURZELTUNNEL! KOPF EINZIEHEN!",
      [13] = "UEBER DEN BAUMRIESEN! IMMER AM STAMM ENTLANG!",
      [14] = "WIPFELPFAD! HIER WOHNEN DIE AFFEN!",
    },
    build = function() load() G.buildTemple3D() end,
    loadAssets = function() load().loadAssets() end,
    unloadAssets = function() if G.S14 then G.S14.unloadAssets() G.S14, G.buildTemple3D = nil, nil end end,
    update = function(dt, now, pl) if S().update then S().update(dt, now, pl) end end,
    pushMeshes = function(now, near, cx, cy, cz) S().pushMeshes(now, near, cx, cy, cz) end,
    lights = function(now, cs, roof, power, split) if S().leben then S().leben.lights(now, cs, roof, power, split) end end,
    drawDecorWorld = function() if S().drawFar then S().drawFar() end end,
    drawMinimapDecor = function() if S().drawMinimapDecor then S().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel: start, pass{}, boost, jump (Lianenschwung), stall, wall, puddle, graete (Pendelgraeten, Hit/Ok),
  --   wolle (Wolle der Statue, Hit/Ok), pfeilHit (Pustepfeil), win, lose
  local QUIPS = {
    lola = {
      start = "Endlich! Mein Denkmal!", pass = { "Platz fuer die Tempelgoettin!", "Bitte an der Statue anstellen!", "Tschuess, Pilger!" },
      boost = "LOLA, DIE GOLDENE!", jump = "TARZAN HATTE KEIN KROENCHEN!", stall = "Kurz fuer die Statue posiert...",
      wall = "Aua! Tausend Jahre alt und immer noch hart!", puddle = "Meine Pfoten! Meine schoenen Pfoten!",
      graeteHit = "Bah! Der Fisch ist abgelaufen!", graeteOk = "Danke, ich hab schon gegessen!", wolleHit = "Wolle! Ich kann nicht widerstehen!", wolleOk = "Spaeter spielen, jetzt gewinnen!",
      pfeilHit = "Pieks! Wer war das?!",
      win = "Die Statue sieht mir sehr aehnlich!", lose = "Ich hab der Statue Modell gestanden.",
    },
    snuggles = {
      start = "Tropenhut sitzt. Darf ich bitten?", pass = { "Verzeihung, Expedition Langbein!", "Nach mir, werte Forscher!", "Mit langem Schritt durchs Dickicht!" },
      boost = "LANGBEIN DURCHS DICKICHT!", jump = "EIN GENTLEMAN SCHWINGT STILVOLL!", stall = "Liane im Zylinder, einen Moment!",
      wall = "Pardon, ehrwuerdige Mauer!", puddle = "Und das in guten Gamaschen!",
      graeteHit = "Mein Fischbesteck, bitte!", graeteOk = "Elegant am Dinner vorbei!", wolleHit = "Wer strickt mir daraus einen Schal?", wolleOk = "Keine Masche hat mich erwischt!",
      pfeilHit = "Autsch! Wie unhoeflich!",
      win = "Dr. Snuggles, nehme ich an!", lose = "Ich habe noch Tee mit dem Faultier getrunken.",
    },
    fox = {
      start = "Schatzkarte? Hab ich im Kopf!", pass = { "Abkuerzung, Freunde!", "Der Schatz wartet nicht!", "Pssst, ich war nie hier!" },
      boost = "FUCHS AUF SCHATZJAGD!", jump = "FLUCHT MIT LIANE UND STIL!", stall = "Nur kurz die Taschen geleert!",
      wall = "Hm. Hier war doch eine Geheimtuer?", puddle = "Alles Tarnung!",
      graeteHit = "Autsch! Die Falle war gut!", graeteOk = "Falle erkannt, Falle gebannt!", wolleHit = "Mist! Eine Wollfalle!", wolleOk = "Den Trick kenne ich!",
      pfeilHit = "Die Platte! Ich haette es wissen muessen!",
      win = "Der Schatz? Welcher Schatz?", lose = "Meine Taschen waren zu schwer.",
    },
    duck = {
      start = "Quak! Warum ist das keine Ente?!", pass = { "Quak! Ruderclub Dschungel!", "Quak, aus dem Sumpf!", "Ente im Busch! Quak!" },
      boost = "QUAK! WILDWASSER-ENTE!", jump = "QUAK! ICH KANN DOCH FLIEGEN!", stall = "Quak... Seerose im Auspuff!",
      wall = "Quak! Steinzeit!", puddle = "Quak! Endlich Badespass!",
      graeteHit = "Quak! Ich esse nur Brot!", graeteOk = "Quak! Drunter durchgetaucht!", wolleHit = "Quak! Jetzt bin ich ein Pullover!", wolleOk = "Quak! Federn statt Wolle!",
      pfeilHit = "Quak! Wer piekst da?!",
      win = "Quak! Baut die Statue um!", lose = "Quak... das Hochwasser war so schoen.",
    },
    orange = {
      start = "WARUM IST DIE STATUE NICHT ORANGE?!", pass = { "ICH BIN HIER DER TIGER!", "MRAAOW! Koenig des Dschungels!", "Weg da, Beute!" },
      boost = "TIGER-MODUS!!", jump = "AAAH-IAAAH-MIAUUU!", stall = "WER HAT DIE LIANE FESTGEMACHT?!",
      wall = "HEY! DUMMER TEMPEL!", puddle = "WASSER! MEIN ERZFEIND!",
      graeteHit = "FISCH SCHLAEGT ZURUECK!", graeteOk = "Ha! Zu langsam, Graete!", wolleHit = "LASS! MICH! LOS!", wolleOk = "Heute nicht, Knaeuel!",
      pfeilHit = "MRAAOW! MEIN HINTERTEIL!",
      win = "DAS GOLD GEHOERT JETZT MIR!", lose = "Gehirnzelle... im Dschungel verlaufen...",
    },
    baby = {
      start = "Goldi! Grosse Miez!", pass = { "Hihi! Aeffchen!", "Brumm brumm, Urwald!", "Winke winke, Papagei!" },
      boost = "SCHNULLER-SAFARI!", jump = "SCHAUKEL! NOCHMAL!", stall = "Banane im Rad!",
      wall = "Bumm! Baustein gross!", puddle = "Platsch! Nochmal!",
      graeteHit = "Iiih! Fischi!", graeteOk = "Hihi, Fischi weg!", wolleHit = "Kuschelball!", wolleOk = "Ball rollt!",
      pfeilHit = "Pieks! Aua!",
      win = "Baby hat Goldi!", lose = "Baby hat Aeffchen gewinkt.",
    },
    dobby = {
      start = "Dobby sucht die goldene Socke!", pass = { "Dobby bittet um Verzeihung!", "Dobby kennt den Weg, Sir!", "Dobby muss weiter!" },
      boost = "DOBBY IST EIN FREIER AFFE!", jump = "DOBBY SCHWINGT OHNE MEISTER!", stall = "Dobby hat sich verheddert, Sir!",
      wall = "Dobby hat den Tempel nicht kaputt gemacht!", puddle = "Dobbys Socke ist nass!",
      graeteHit = "Boeser Fisch! Boeser Fisch!", graeteOk = "Dobby ist duenn genug!", wolleHit = "Daraus strickt Dobby Socken!", wolleOk = "Dobby nimmt sie spaeter mit!",
      pfeilHit = "Au! Dobby ist auf die Platte getreten!",
      win = "Dobby bekommt eine Statue? Dobby weint!", lose = "Dobby hat allen Affen Socken geschenkt.",
    },
    peng_m = {
      start = "35 Grad im Schatten. Noot.", pass = { "Noot noot, Tropenfrack!", "Kniestoss durchs Dickicht!", "Zu heiss zum Bremsen!" },
      boost = "NOOT! DSCHUNGELKICK!", jump = "PINGUIN AN DER LIANE! NOOT!", stall = "Kurz am Wasserfall abgekuehlt.",
      wall = "Der Tempel hat gute Deckung!", puddle = "Aaah. Endlich kuehl!",
      graeteHit = "Mein Mittagessen schlaegt zu!", graeteOk = "Schade um den Fisch!", wolleHit = "Wolle? Bei der Hitze?!", wolleOk = "Ausgependelt! Noot!",
      pfeilHit = "Noot! Tiefschlag!",
      win = "Noot! Tempelchampion!", lose = "Ich war schwimmen. Es war wunderbar.",
    },
    peng_f = {
      start = "Handtasche zu, Dschungel auf!", pass = { "Schatz, hier geht es lang!", "Ellenbogen raus, Damenwahl!", "Ich frag nicht nach dem Weg!" },
      boost = "NOOT! TROPENSTURM IM FRACK!", jump = "SCHWING, SCHATZ, SCHWING!", stall = "Ein Kolibri sitzt auf dem Lenker!",
      wall = "Wer stellt denn hier einen Tempel hin?", puddle = "Besser als jede Klimaanlage!",
      graeteHit = "Und wer raeumt das weg?!", graeteOk = "Schoen abtropfen lassen!", wolleHit = "Zwei links, zwei rechts... Hilfe!", wolleOk = "Stricken tu ich zuhause!",
      pfeilHit = "Na warte, du Statue!",
      win = "Noot! Das Gold passt zu mir!", lose = "Ich hab den Affen Manieren beigebracht.",
    },
    girl = {
      start = "Auf ins Abenteuer!", pass = { "Dschungel-Kick, vorbei!", "Mir nach, Expedition!", "Schneller als jeder Affe!" },
      boost = "KRANICH IM STURZFLUG!", jump = "HAIII-JA! LIANE!", stall = "Einmal durchatmen, weiter!",
      wall = "Der Stein war staerker. Noch!", puddle = "Huepfen haette ich sollen!",
      graeteHit = "Der Fisch kann Kung-Fu!", graeteOk = "Ausgewichen wie ein Meister!", wolleHit = "Gefesselt! Guter Zug, Statue!", wolleOk = "Zu langsam, Wollknaeuel!",
      pfeilHit = "Aua! Den fang ich naechstes Mal!",
      win = "Der Tempel hat eine neue Meisterin!", lose = "Ich hab ein Faultier gestreichelt. Das war es wert.",
    },
    boy = {
      start = "Tempel-Level geladen!", pass = { "Speedrun durch den Dschungel!", "Skippe die Zwischensequenz!", "GG, Expedition!" },
      boost = "SCHATZ-COMBO x10!", jump = "SCHWUNG-TASTE GEDRUECKT!", stall = "Lag im Lianen-Level!",
      wall = "Unsichtbare Wand? Nein, sichtbar!", puddle = "Wasserlevel. Immer Wasserlevel!",
      graeteHit = "Fischboss, Phase eins!", graeteOk = "Perfektes Timing!", wolleHit = "Statuseffekt: Eingewickelt!", wolleOk = "Hitbox gelesen!",
      pfeilHit = "Druckplatte uebersehen. Anfaengerfehler!",
      win = "Hundert Prozent! Alle Schaetze!", lose = "Ich hab das Geheimlevel gesucht.",
    },
    owl = {
      start = "Tempelkatze, spaete Schnurrzeit!", pass = { "Kartiert, vermessen, ueberholt!", "Eure Route ist geologisch falsch!", "Botanisch gesehen: hinter mir!" },
      boost = "DSCHUNGEL-METAL! WUMMS!", jump = "PENDELGLEICHUNG STIMMT!", stall = "Stalaktit oder Stalagmit? Moment!",
      wall = "Kalkstein! Haerte drei. Aua!", puddle = "Niederschlag: vier Liter pro Kauz!",
      graeteHit = "Fossil! Lebendiges Fossil!", graeteOk = "Schwingungsdauer exakt berechnet!", wolleHit = "Reibungswert von Wolle: hoch!", wolleOk = "Flugbahn wie erwartet!",
      pfeilHit = "Mechanik aus der Schnurrzeit! Autsch!",
      win = "Das gibt einen Aufsatz mit Fussnoten!", lose = "Ich habe die Tropfsteine gezaehlt. Alle.",
    },
    unicorn = {
      start = "Es war einmal im tiefen Dschungel...", pass = { "Und das Einhorn eilte voraus!", "Glitzer schlaegt Gold!", "Kapitel zwei: Ich bin vorn!" },
      boost = "REGENBOGEN IM REGENWALD!", jump = "UND SIE FLOG DURCH DEN WASSERFALL!", stall = "Ein Kolibri nistet in meiner Maehne!",
      wall = "Oh! Eine Wand voller Geschichten!", puddle = "Moorbad! Gut fuer die Hufe!",
      graeteHit = "Das war einmal ein Zauberfisch!", graeteOk = "Kein Fisch in dieser Geschichte!", wolleHit = "Verwoben in ein Maerchen!", wolleOk = "Den roten Faden behalte ich!",
      pfeilHit = "Pieks! Wie bei Dornroeschen!",
      win = "Und alle Katzen schnurrten gluecklich!", lose = "Ich habe den Affen vorgelesen.",
    },
    ferret = {
      start = "Hoehlen! Tunnel! Mein Tag!", pass = { "Ich hab den kurzen Gang genommen!", "Komm mit, da vorn glitzert es!", "Entschuldige, Tunnelvorfahrt!" },
      boost = "FRETTCHEN-WASSERKRAFT!", jump = "WASSERFALL! TURBINENTRAUM!", stall = "Hier koennte ein Kraftwerk hin!",
      wall = "Ups! Dieser Tunnel ist wohl zu!", puddle = "Guter Pegelstand heute!",
      graeteHit = "Oh! Der Fisch wollte nur spielen!", graeteOk = "Schoener Rhythmus, Fisch!", wolleHit = "Gemuetlich hier drin!", wolleOk = "Tolles Knaeuel! Bis nachher!",
      pfeilHit = "Pieks! Schlaue Konstruktion!",
      win = "Gewonnen! Schatz wird geteilt!", lose = "Ich hab einen neuen Tunnel entdeckt!",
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
