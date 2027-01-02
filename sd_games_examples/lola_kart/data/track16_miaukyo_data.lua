-- Lola-Kart 3D · Strecke 16 "Miaukyo": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS samt Hooks (Bau, Laufzeit, Zeichnen); der Code dazu steht in
-- tracks/track16_miaukyo.lua (Namensraum G.S16).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function S() return G.S16 or {} end
  --- Wie beim Tempel: Der Code wird erst geladen, wenn die Strecke gefahren wird, und danach wieder vergessen (Speicher auf dem Tab5).
  local function load()
    if not G.S16 then game.load_module("tracks/track16_miaukyo.lua", true)(G) end
    return G.S16
  end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 16, name = "Miaukyo", short = "Miaukyo", gantry = "MIAUKYO",
    laps = { 2, 3, 3 },   -- Catzilla schaut zu, Catzilla schubst, Catzilla schlaeft; bei 2 Runden schubst er schon in der ersten
    sun = { 0.50, 0.74, -0.45, 0.34 },
    boostTxt = "NEON-TURBO!!", startTxt = "Die Katzenampel ist gruen!",
    stallTxt = "Reiskorn im Getriebe!", puddleTxt = "PLATSCH! NEON IM FELL!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "ABFLUG UEBER DEN SCHWANZ!",
    camLim = { xMax = 700.0, zMax = 590.0, yMin = 0.4, yMax = 160.0 },
    previewCam = { cx = 300, cy = 46, cz = 86, lx = 398, ly = 22, lz = 330, fov = 262 },
    skyClear = { 74, 70, 132 },
    hudCol = { 255, 110, 190 },
    padCol = { 80, 230, 255 },
    zoneNames = { "GROSSE KREUZUNG", "NEONGASSE", "PARK & KRATZ", "STADTAUTOBAHN", "TUNNEL", "KATZENTOR-ALLEE", "TEEHAUS AM PASS", "HAARNADELN", "KIRSCHBLUETENWALD", "UNTER DER AUTOBAHN", "FLUSSBRUECKE", "MIAU MART", "REGENRINNE", "UEBER DEN DAECHERN", "UNTERE ETAGE" },
    zoneCallouts = {
      [2] = "NEONGASSE! ES RIECHT NACH LACHS!",
      [3] = "PARK & KRATZ! RUNDHERUM NACH OBEN!",
      [4] = "STADTAUTOBAHN! KRALLEN AUFS GAS!",
      [5] = "TUNNEL! BITTE EINMAL LAUT MIAUEN!",
      [6] = "TAUSEND KATZENTORE! NA GUT, EIN PAAR!",
      [7] = "TEEHAUS AM PASS! WAS FUER EIN BLICK!",
      [8] = "HAARNADELN! HIER WURDE DAS DRIFTEN ERFUNDEN!",
      [9] = "KIRSCHBLUETEN! NICHT NIESEN!",
      [10] = "GROSSE PFOTEN! NICHT HOCHSCHAUEN!",
      [11] = "FLUSSBRUECKE! DER SCHNURRKANSEN FAEHRT MIT!",
      [15] = "UNTERE ETAGE! OBEN FEHLT EIN STUECK!",
    },
    build = function() load() G.buildMiaukyo3D() end,
    loadAssets = function() load().loadAssets() end,
    unloadAssets = function() if G.S16 then G.S16.unloadAssets() G.S16, G.buildMiaukyo3D = nil, nil end end,
    update = function(dt, now, pl) if S().update then S().update(dt, now, pl) end end,
    pushMeshes = function(now, near, cx, cy, cz) S().pushMeshes(now, near, cx, cy, cz) end,
    drawMinimapDecor = function() if S().drawMinimapDecor then S().drawMinimapDecor() end end,
    aiLane = function(r, i) if S().leben and S().leben.aiLane then return S().leben.aiLane(r, i) end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel: start, pass{}, boost, jump (Sprung ueber den Schwanz), stall, wall, puddle, schirm (Schirmkatze),
  --   wasabi (Sushi-Band), van (Lieferwagen), haar (Haarball), zilla (Catzilla taucht auf), win, lose
  local QUIPS = {
    lola = {
      start = "Miaukyo, dein Star ist da!", pass = { "Blitzlicht bitte von links!", "Platz da, das ist mein Laufsteg!", "Neon steht mir ausgezeichnet!" },
      boost = "LOLA LEUCHTET HELLER!", jump = "UEBER DEN SCHWANZ! MIT HALTUNG!", stall = "Kroenchen haengt am Lachs-Schild...", wall = "Aua! Wer parkt hier eine Wand?", puddle = "Mein Fell! Im Neonlicht!",
      schirmHit = "Der Schirm passte nicht zum Kleid!", schirmOk = "Nach mir, ihr Lieben!", wasabiHit = "SCHARF! Aber ich bin schaerfer!", vanHit = "Lieferung fuer Lola? Aua!", haarHit = "Igitt! Fremde Haare!",
      zilla = "Groesser als ich? Unverschaemt!", win = "Ganz Miaukyo leuchtet fuer mich!", lose = "Ich gab noch Autogramme auf der Kreuzung.",
    },
    snuggles = {
      start = "Zylinder, Schirm und gute Manieren!", pass = { "Eine Verbeugung im Vorbeifahren!", "Gestatten, Linksverkehr!", "Nach Ihnen! Nun ja, nach mir." },
      boost = "GENTLEMAN AUF DER UEBERHOLSPUR!", jump = "VERZEIHUNG, WERTER SCHWANZ!", stall = "Die Teezeremonie dauerte etwas!", wall = "Pardon, verehrte Leitplanke!", puddle = "Meine Gamaschen!",
      schirmHit = "Mein Herr, Ihr Schirm!", schirmOk = "Ich luepfe den Hut!", wasabiHit = "Ein Hauch zu kraeftig!", vanHit = "Man blinkt, bevor man rammt!", haarHit = "Das war aber nicht aus meinem Zylinder!",
      zilla = "Welch stattlicher Herr!", win = "Ein Triumph von Weltstadtformat!", lose = "Ich habe noch eine Haiku-Zeile gesucht.",
    },
    fox = {
      start = "Stadtplan? Ich nehm die Daecher!", pass = { "Psst, Hinterausgang!", "War das dein Fahrschein?", "Im Neonlicht sieht mich keiner!" },
      boost = "FUCHS AUF DER FLUCHT!", jump = "DRUEBER UND WEG!", stall = "Musste kurz am Automaten ruetteln!", wall = "Die Wand war gestern noch links!", puddle = "Spiegelbild: gutaussehend!",
      schirmHit = "Getarnt als Regenschirm!", schirmOk = "Durch die Luecke, klassisch!", wasabiHit = "Das war kein Erbsenpueree!", vanHit = "Die Ladung wollte ich doch erst spaeter!", haarHit = "Beweismittel im Fell!",
      zilla = "Den Tresor traegt ER raus!", win = "Der Pokal passt in den Reiskocher!", lose = "Ich hab alle Hintertueren geprueft.",
    },
    duck = {
      start = "Quak! Wo geht es zum Teich?", pass = { "Quak! Ente hat gruen!", "Quak! Sushi? Ich bin Freundin!", "Quak, Expresslinie!" },
      boost = "QUAK! SCHNURRKANSEN-TEMPO!", jump = "QUAK! DA LIEGT EIN SCHWANZ!", stall = "Quak... Nudel im Schnabel!", wall = "Quak! Hochhaus im Weg!", puddle = "Quak! Endlich ein Teich!",
      schirmHit = "Quak! Ich brauche keinen Schirm!", schirmOk = "Quak! Watschel durch!", wasabiHit = "QUAAAK! FEUER IM SCHNABEL!", vanHit = "Quak! Keine Ente bestellt!", haarHit = "Quak! Das ist kein Nest!",
      zilla = "Quak! Die Katze ist zu gross!", win = "Quak! Kaiserin von Miaukyo!", lose = "Quak... die Karpfen wollten plaudern.",
    },
    orange = {
      start = "MIAUKYO! MEINE STADT! FRUEHER MAL!", pass = { "WEG DA, KLEINTIERE!", "MRAAOW! Ich stampfe hier!", "Platz fuer den Echten!" },
      boost = "CATZILLA-TURBO! ALLE RENNEN!", jump = "MEIN SCHWANZ IST SCHOENER!", stall = "HABE NUR KURZ EIN SCHILD BEDROHT!", wall = "HEY! DIESE WAND KIPP ICH NOCH!", puddle = "NASS! IM HELDENFILM!",
      schirmHit = "WER STELLT HIER SCHIRME HIN?!", schirmOk = "Ha! Sie zittern vor mir!", wasabiHit = "ICH SPEI FEUER! WIRKLICH!", vanHit = "ICH WOLLTE DEN GERADE WERFEN!", haarHit = "MEIN EIGENER HAARBALL?!",
      zilla = "DAS IST NUR MEIN STUNTDOUBLE!", win = "ICH MACHE MEINE STUNTS SELBST!", lose = "Regie! Nochmal! Ich war nicht bereit!",
    },
    baby = {
      start = "Bunt! Alles bunt!", pass = { "Hihi! Lichter!", "Brumm brumm, Tut-Tut!", "Winke, Roboter!" },
      boost = "SCHNULLER-EXPRESS!", jump = "HOPP! MIEZE!", stall = "Windel auch bunt!", wall = "Bumm! Haus!", puddle = "Platsch! Bunt!",
      schirmHit = "Schirm! Aua!", schirmOk = "Hihi, Miezen!", wasabiHit = "Gruen macht Aua!", vanHit = "Auto macht Bumm!", haarHit = "Wuschel!",
      zilla = "GROOOSSE Mieze!", win = "Baby ist Chef von Stadt!", lose = "Baby hat Lichter gezaehlt. Drei!",
    },
    dobby = {
      start = "Dobby war noch nie in einer so grossen Stadt!", pass = { "Dobby muss hier leider vorbei!", "Dobby hat einen Fahrschein, Sir!", "Dobby verbeugt sich beim Ueberholen!" },
      boost = "DOBBY FLIEGT WIE EIN SCHNELLZUG!", jump = "DOBBY SPRINGT GANZ LEISE, SIR!", stall = "Dobby hat Socken im Automaten gefunden!", wall = "Boeser Dobby! Gute Wand!", puddle = "Dobbys Socke leuchtet rosa!",
      schirmHit = "Dobby haelt den Schirm gern!", schirmOk = "Dobby wartet, Dobby faehrt!", wasabiHit = "Dobbys Ohren qualmen!", vanHit = "Dobby ist kein Paket, Sir!", haarHit = "Eine Socke aus Haaren?",
      zilla = "So grosse Socken hat Dobby nicht!", win = "Dobby bekommt eine Neonsocke!", lose = "Dobby hat dem Parkwaechter geholfen.",
    },
    peng_m = {
      start = "Fisch auf dem Fliessband? Noot!", pass = { "Noot noot, Express!", "Nur Stehplaetze hinter mir!", "Ueberholspur, Kollege!" },
      boost = "NOOT! FLUTLICHT AN!", jump = "ABSPRUNG! NOOT!", stall = "Ich stand noch am Sushi-Band.", wall = "Foulspiel vom Hochhaus!", puddle = "Endlich was Kaltes!",
      schirmHit = "Schirm im Gesicht! Gelb!", schirmOk = "Ausgedribbelt!", wasabiHit = "NOOT! WO IST DAS EIS?!", vanHit = "Lieferwagen im Abseits!", haarHit = "Der Ball war haarig!",
      zilla = "Der spielt sicher im Tor!", win = "Noot! Auswaertssieg!", lose = "Ich hatte noch Lachs. Viel Lachs.",
    },
    peng_f = {
      start = "Handtasche zu, Blick nach vorn!", pass = { "Schatz, nicht ins Neon gucken!", "Ellenbogen raus, Stosszeit!", "Die Dame hat Vorfahrt!" },
      boost = "NOOT! EILZUG IM FRACK!", jump = "HEBEN SIE DEN SCHWANZ, JUNGER MANN!", stall = "Das Parkticket war ungueltig!", wall = "Wer hat denn HIER gebaut?", puddle = "Frack und Pfuetze, na danke!",
      schirmHit = "Schirm runter in der Menge!", schirmOk = "Geordnet gehen, sehr brav!", wasabiHit = "Wer hat den gewuerzt?!", vanHit = "Ich rufe Ihren Chef an!", haarHit = "Buersten, junger Mann! Taeglich!",
      zilla = "Der braucht dringend Erziehung!", win = "Noot! Und puenktlich wie die Bahn!", lose = "Ich musste Catzilla die Krallen erklaeren.",
    },
    girl = {
      start = "Neonlicht an, Fokus an!", pass = { "Aussen herum, wie gelernt!", "Mir nach, Nachtschicht!", "Karatekick, vorbei!" },
      boost = "DRACHENTURBO! HAIII-JA!", jump = "HAIII-JA! UEBER DEN SCHWANZ!", stall = "Kurz verbeugt, weiter geht es!", wall = "Die Wand hatte den schwarzen Gurt!", puddle = "Training bei jedem Wetter!",
      schirmHit = "Gut geblockt mit dem Schirm!", schirmOk = "Achtsam durch die Menge!", wasabiHit = "Schaerfe ist Kopfsache! Aua!", vanHit = "Der hat nicht mal gegruesst!", haarHit = "Weicher Gegner!",
      zilla = "Der ist nur gross, nicht boese!", win = "Passkoenigin von Miaukyo!", lose = "Ich hab einer Schirmkatze ueber die Strasse geholfen.",
    },
    boy = {
      start = "Neue Karte geladen! Stadtlevel!", pass = { "Driftpunkte: eintausend!", "Skippe den Dialog!", "GG, Stadtverkehr!" },
      boost = "NACHTFAHRT-MODUS!", jump = "ENDBOSS-SCHWANZ UEBERSPRUNGEN!", stall = "Spielhalle entdeckt... bin gleich da!", wall = "Unsichtbare Wand! Nein, sichtbare.", puddle = "Raytracing-Pfuetze!",
      schirmHit = "Fussgaenger haben Kollision!", schirmOk = "Frogger-Meister!", wasabiHit = "Brennschaden! Minus zehn!", vanHit = "Der Van spawnt genau hier!", haarHit = "Flaechenangriff!",
      zilla = "ENDBOSS! Und er ist flauschig!", win = "Highscore in der ganzen Stadt!", lose = "Ich musste noch die Spielhalle auf hundert Prozent bringen.",
    },
    owl = {
      start = "Bevoelkerungsdichte: sehr flauschig!", pass = { "Kurvenradius berechnet!", "Fliehkraft ist mein Freund!", "Ueberholt mit 1,4 g!" },
      boost = "EUROBEAT! WUMMS!", jump = "SCHWANZDURCHMESSER: ZWEI KOMMA VIER METER!", stall = "Brille voller Neon! Moment!", wall = "Stahlbeton! Haerte sieben. Autsch!", puddle = "Aquaplaning! Faszinierend!",
      schirmHit = "Schirmdichte unterschaetzt!", schirmOk = "Ampelphase exakt vorhergesagt!", wasabiHit = "Senfoel! Sehr! Viel! Senfoel!", vanHit = "Toter Winkel, empirisch bestaetigt!", haarHit = "Keratin! Zwei Tonnen!",
      zilla = "Felis catus giganteus! Ein Fund!", win = "Ideallinie: auf den Zentimeter!", lose = "Ich habe die Fenster gezaehlt. 4812.",
    },
    unicorn = {
      start = "Es war einmal eine Stadt aus Licht...", pass = { "Und das Einhorn bog links ab!", "Glitzer trifft Neon!", "Kapitel vier: Die Ueberholspur!" },
      boost = "REGENBOGEN BEI NACHT!", jump = "UND SIE SPRANG UEBER DEN DRACHEN!", stall = "Kirschblueten im Zauberbuch!", wall = "Oh! Diese Seite klemmt!", puddle = "Ein Spiegel voller Sterne!",
      schirmHit = "Ein Schirm am Horn!", schirmOk = "Die Kaetzchen winkten ihr nach!", wasabiHit = "Ein gruener Zaubertrank! Uff!", vanHit = "Dieser Wagen war verwunschen!", haarHit = "Ein Wollknaeuel vom Riesen!",
      zilla = "Der Riese war nur sehr muede...", win = "Und alle Lichter gingen an!", lose = "Ich habe dem Riesen vorgelesen.",
    },
    ferret = {
      start = "Wo ist der U-Bahn-Schacht?", pass = { "Ich kenn da einen Luftschacht!", "Spart Strom, faehrt schneller!", "Tunnelvorfahrt!" },
      boost = "FRETTCHEN UNTER STROM!", jump = "HOCHSPRUNG UEBER DIE OBERLEITUNG!", stall = "Nur kurz die Neonroehren gezaehlt!", wall = "Ups! Kein Lueftungsschacht!", puddle = "Regenwassernutzung! Vorbildlich!",
      schirmHit = "Kein Solarschirm? Schade!", schirmOk = "Ich bin duenn, ich pass durch!", wasabiHit = "Erneuerbare Waerme!", vanHit = "Elektrisch waere der leiser!", haarHit = "Daemmstoff! Aua!",
      zilla = "Was der an Strom fressen muss!", win = "Gewonnen! Und alles LED!", lose = "Ich hab das Parkhaus von unten angeguckt.",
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
