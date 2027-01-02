-- Lola-Kart 3D · Strecke 13 "Burg Schnurrstein": Registrierung, Zonen & Sprueche
--
-- Registriert die Strecke in G.TRACKS samt Hooks (Bau, Laufzeit, Zeichnen); der Code dazu steht in
-- tracks/track13_burg.lua (Namensraum G.S13).
-- Fahrer-Sprueche fuer diese Strecke liefert G.trackQuip(drvIdx, key, fallback).
-- Hinweis: Im Spiel werden Umlaute ausgeschrieben (Pixel-Font ohne ae/oe/ue-Glyphen).
return function(G)
  local function S() return G.S13 or {} end

  G.TRACKS[#G.TRACKS + 1] = {
    id = 13, name = "Burg Schnurrstein", short = "Burg", gantry = "BURG SCHNURRSTEIN",
    laps = { 2, 3, 3 },   -- Ruine, fertige Burg, Belagerung; bei 2 Runden kommen Burg und Belagerung zusammen
    sun = { 0.50, 0.74, -0.45, 0.30 },   -- Richtung zum Licht x, y, z und Staerke
    boostTxt = "MIT WEHENDER FAHNE!!", startTxt = "Visier runter und los!",
    stallTxt = "Die Ruestung klemmt!", puddleTxt = "MATSCH! RITTER IN NOT!",
    bgFile = "sprites/bg_track5.png",
    is3d = true,
    launchTxt = "VOM WEHRGANG AUF DEN TRAIL!",
    camLim = { xMax = 560.0, zMax = 640.0, yMin = -1100.0, yMax = 160.0 },
    -- Kamera fuer das Menue-Vorschaubild (core/dev_shot.lua): Burg mit Burgweg und Tor
    previewCam = { cx = 386, cy = 42, cz = 344, lx = 260, ly = 23, lz = 319, fov = 300 },
    skyClear = { 120, 190, 240 },
    hudCol = { 250, 200, 62 },
    padCol = { 226, 62, 58 },
    zoneNames = { "TURNIERWIESE", "GRABENBRUECKE", "BURGHOF", "RITTERSAAL", "BURGKUECHE", "SCHATZTURM", "WEHRGANG", "LINDENTAL", "WEINBERG", "RUINE", "BIKETRAIL", "HASENBRUENNELE" },
    zoneCallouts = {
      [2] = "UEBER DEN GRABEN! NICHT NACH UNTEN GUCKEN!",
      [4] = "RITTERSAAL! EINMAL UEBER DIE TAFEL!",
      [5] = "BURGKUECHE! ES GIBT FISCH!",
      [6] = "SCHATZTURM! NUR GUCKEN, NICHT ANFASSEN!",
      [7] = "WEHRGANG! GLEICH GEHT ES ABWAERTS!",
      [9] = "WEINBERG! HOCH ZUR TURNIERWIESE!",
      [10] = "DIE RUINE! PASS AUF DIE STUFEN AUF!",
      [11] = "BIKETRAIL! IMMER AM HANG ENTLANG!",
      [12] = "HASENBRUENNELE! KURZ TRINKEN, DANN HOCH!",
    },
    build = function() G.buildCastle3D() end,
    loadAssets = function() if G.S13 then G.S13.loadAssets() end end,
    unloadAssets = function() if G.S13 then G.S13.unloadAssets() end end,
    update = function(dt, now, pl) if S().update then S().update(dt, now, pl) end end,
    viewDoor = function(pl) return S().viewDoor and S().viewDoor(pl) end,
    drawDecorWorld = function(now) if S().drawDecorWorld then S().drawDecorWorld(now) end end,
    pushMeshes = function(now, near, cx, cy, cz) S().pushMeshes(now, near, cx, cy, cz) end,
    drawDecorScreen = function(now) if S().drawDecorScreen then S().drawDecorScreen(now) end end,
    drawMinimapDecor = function() if S().drawMinimapDecor then S().drawMinimapDecor() end end,
  }
  local TRACK_IDX = #G.TRACKS

  -- Sprueche je Fahrer. Schluessel: start, pass{}, boost, jump (Schanzen, Sprung vom Wehrgang), stall, wall, puddle,
  --   huhn (Hit/Ok), kraut (Kohlkopf aus dem Katapult, Hit/Ok),
  --   treff (Katapult mit der Schleuder getroffen), win, lose
  local QUIPS = {
    lola = {
      start = "Prinzessin Lola reitet aus!", pass = { "Platz da, hier kommt der Adel!", "Ich nehm schon mal den Thron!", "Tschuess, Knappe!" },
      boost = "LOLA LOEWENHERZ!", jump = "OHNE NETZ, MIT KROENCHEN!", stall = "Mein Umhang haengt fest...",
      wall = "Aua! Steinalt und steinhart!", puddle = "Matsch im Burggraben. Typisch!",
      huhnHit = "Gack! Entschuldigung!", huhnOk = "Huhn mit Helm. Vorbildlich!", krautHit = "Bonk! Ich mag kein Kraut!", krautOk = "Daneben! Kraut und Rueben!",
      treff = "Mit Liebe eingewickelt!",
      win = "Ab heute heisst sie Burg Lola!", lose = "Ich hab im Schatz ein Nickerchen gemacht.",
    },
    snuggles = {
      start = "Ritter Langbein, bereit!", pass = { "Mit Siebenmeilenpfoten vorbei!", "Minnesang spaeter, erst fahren!", "Galant ueberholt!" },
      boost = "LANGBEIN IM GALOPP!", jump = "SPAGAT UEBER DEM BURGGRABEN!", stall = "Die Beine passen nicht in die Ruestung!",
      wall = "Autsch, mein Beinschutz!", puddle = "Vier matschige Stiefel!",
      huhnHit = "Verzeihung, gnaedige Henne!", huhnOk = "Drueber gestiegen!", krautHit = "Kohl in der Frisur!", krautOk = "Elegant weggeduckt!",
      treff = "Eingewickelt! Mit Schleifchen!",
      win = "Zum Ritter geschlagen!", lose = "Die Treppen, all die Treppen...",
    },
    fox = {
      start = "Ein Fuchs kennt jeden Geheimgang!", pass = { "Schlauer als die Burgwache!", "Ich hab den Schluessel!", "Reineke laesst gruessen!" },
      boost = "FUCHS IM FLUCHTTUNNEL!", jump = "FLUCHT UEBER DIE MAUER!", stall = "Kurz den Schatz gezaehlt!",
      wall = "Die Mauer war gestern noch nicht da!", puddle = "Matsch, gute Tarnung!",
      huhnHit = "Ich schwoere, ich wollte bloss vorbei!", huhnOk = "Hallo Huhn. Nur gucken!", krautHit = "Kohl? Ich hatte Huhn bestellt!", krautOk = "Knapp daneben, Katapult!",
      treff = "Schlau gezielt ist halb gewonnen!",
      win = "Der Schatz ist... in Sicherheit!", lose = "Ich war im Huehnerhof aufgehalten.",
    },
    duck = {
      start = "Quak! Endlich standesgemaess!", pass = { "Quak! Kniet nieder!", "Die Hoheit hat Vorfahrt!", "Quak, Fussvolk!" },
      boost = "QUAK! KOENIGLICHER EILBOTE!", jump = "QUAK! DIE KRONE FLIEGT MIT!", stall = "Quak... wo ist mein Hofstaat?",
      wall = "Quak! Wer hat hier gebaut?!", puddle = "Quak! Ein Burggraben nach Mass!",
      huhnHit = "Quak! Cousine, bitte!", huhnOk = "Quak! Schicker Helm, Cousine!", krautHit = "Quak! Majestaetsbeleidigung mit Kohl!", krautOk = "Quak! Schlecht gezielt!",
      treff = "Quak! Die Artillerie der Krone!",
      win = "Quak! Die Burg ist jetzt Entenschloss!", lose = "Quak... ich habe Hof gehalten.",
    },
    orange = {
      start = "DAS IST MEINE BURG! ALLES MEINS!", pass = { "WEGEZOLL! SOFORT!", "MRAAOW! Raubritter im Anmarsch!", "Zugbruecke hoch, ihr Luschen!" },
      boost = "ORANGE KAVALLERIE!!", jump = "ICH BIN DIE KANONENKUGEL!", stall = "WER HAT DAS TOR ZUGEMACHT?!",
      wall = "HEY! MEINE EIGENE MAUER!", puddle = "MATSCH! WACHEN!!",
      huhnHit = "FEDERN! UEBERALL FEDERN!", huhnOk = "Lauf, Suppenhuhn!", krautHit = "WER WIRFT DA MIT GEMUESE?!", krautOk = "Daneben! Fahrt zum Kuckuck!",
      treff = "HA! JETZT WIRD ZURUECKGEKRATZT!",
      win = "ICH BIN DER KOENIG! KNIET!", lose = "Gehirnzelle... im Verlies vergessen...",
    },
    baby = {
      start = "Burgi! Grosse Burgi!", pass = { "Hihi! Hoppe hoppe Reiter!", "Brumm, Ritter Baby!", "Tschuess Miezi!" },
      boost = "SCHNULLER-LANZE!", jump = "HUIII! TIEF RUNTER!", stall = "Topf auf dem Kopf!",
      wall = "Bumm! Bauklotz!", puddle = "Matschi! Nochmal!",
      huhnHit = "Gack-Gack! Lieb haben!", huhnOk = "Winke, Gack-Gack!", krautHit = "Baeh! Gemuese!", krautOk = "Hihi! Ball!",
      treff = "Balla! Bumm! Nochmal!",
      win = "Gugu! Goldene Krone!", lose = "Muede... Ritter heia...",
    },
    dobby = {
      start = "700 Jahre Staub, Meister! Dobby freut sich!", pass = { "Dobby entstaubt die Burg!", "Staubalarm im Rittersaal!", "Dobby ueberholt, Meister!" },
      boost = "SAUGKRAFT DER KREUZRITTER!", jump = "KEINE TREPPE GEFUNDEN! HILFE!", stall = "Filter voll mit Mittelalter!",
      wall = "BUMP! Mauer nicht im Plan!", puddle = "Warnung: Schlamm in der Buerste!",
      huhnHit = "Federn eingesaugt! Verzeihung!", huhnOk = "Huhn erkannt und umfahren.", krautHit = "Biomuell von oben!", krautOk = "Flugbahn berechnet, Meister!",
      treff = "Wolle ausgeliefert, Meister!",
      win = "Die Burg glaenzt! Dobby ist frei!", lose = "Dobby musste noch den Schatz polieren.",
    },
    peng_m = {
      start = "Ritterturnier? Ich trage bereits Frack.", pass = { "Gestatten, Graf Pinguin!", "Mit Verlaub, vorbei!", "Man sieht sich beim Bankett!" },
      boost = "DER GRAF HAT ES EILIG!", jump = "HALTUNG BEWAHREN! AUCH IM FLUG!", stall = "Einen Moment, die Etikette!",
      wall = "Pardon, ehrwuerdiges Gemaeuer!", puddle = "Moorpackung, wie aufmerksam!",
      huhnHit = "Verzeihung, Verehrteste!", huhnOk = "Habe die Ehre, Frau Huhn!", krautHit = "Der Salat kam unaufgefordert!", krautOk = "Nein danke, ich bin satt!",
      treff = "Mit Verlaub: Treffer!",
      win = "Von nun an: Burggraf!", lose = "Das Bankett ging leider vor.",
    },
    peng_f = {
      start = "Burgfraeulein? Turnierheldin!", pass = { "Ein Taschentuch zum Abschied!", "Huebsch hinterherfahren!", "Rapunzel war gestern!" },
      boost = "SCHLEIFE IM WIND!", jump = "EIN SPRUNG WIE IM MAERCHEN!", stall = "Der Spiegel im Saal war schuld!",
      wall = "Huch, so viel Mauer!", puddle = "Meine guten Schuhe!",
      huhnHit = "Oh je, dein Helm sitzt schief!", huhnOk = "Was fuer ein schicker Helm!", krautHit = "Ein Straeusschen haette gereicht!", krautOk = "Daneben, mein Herr!",
      treff = "Den Schal hab ich selbst gestrickt!",
      win = "Krone passt perfekt zur Schleife!", lose = "Ich habe noch mit dem Koenig getanzt.",
    },
    girl = {
      start = "Kapitel eins: Die Burg!", pass = { "Hiia! Ritterschlag mit links!", "Umgeblaettert und vorbei!", "Ich weiss schon, wie es ausgeht!" },
      boost = "SCHNELLER ALS JEDES BURGFRAEULEIN!", jump = "FLIEGENDER RITTER-KICK!", stall = "Moment, spannende Stelle!",
      wall = "Au! Die Mauer hat Schwarzgurt!", puddle = "Matsch auf Seite zwoelf!",
      huhnHit = "Entschuldige, Meister Huhn!", huhnOk = "Kranich-Technik! Oder Huhn?", krautHit = "Kohl stand nicht im Buch!", krautOk = "Hiia! Ausgewichen!",
      treff = "Konzentration. Atmen. Treffer!",
      win = "Ende gut, Burg gut!", lose = "Die Burgbibliothek war schuld!",
    },
    boy = {
      start = "Anpfiff im Burghof!", pass = { "Ritter ausgedribbelt!", "Burg-Level geschafft!", "Tunnel! Durch die Zugbruecke!" },
      boost = "RITTER-RUSH! COMBO!", jump = "KOPFBALL UEBER DEN BURGGRABEN!", stall = "Die Ruestung laedt noch!",
      wall = "Abgeprallt! Die Mauer steht gut!", puddle = "Rasen unbespielbar!",
      huhnHit = "Foul! Gelbe Karte fuer mich!", huhnOk = "Huhn umspielt!", krautHit = "Kopfball! War aber Kohl!", krautOk = "Latte! Kein Tor fuer euch!",
      treff = "TOOOR! Genau in den Winkel!",
      win = "BURGMEISTER DER HERZEN!", lose = "Endgegner war ein Huhn. Revanche!",
    },
    owl = {
      start = "Erbaut um 1290. Fragt ruhig!", pass = { "Geschichte wiederholt sich: Ich gewinne!", "Statisch bedenklich, eure Fahrweise!", "Im Burgturm hab ich Hausrecht!" },
      boost = "MITTELALTER-METAL! WUMMS!", jump = "WURFPARABEL! EXAKT BERECHNET!", stall = "Verliesmodus. Bitte neu starten!",
      wall = "Drei Meter Schildmauer. Gemessen!", puddle = "Lehm. Bodenklasse vier!",
      huhnHit = "Kollegin! Vorsicht im Luftraum!", huhnOk = "Laufvogel korrekt umfahren!", krautHit = "Kohl war im Mittelalter korrekt!", krautOk = "Windabdrift vergessen, Leute!",
      treff = "45 Grad! Immer 45 Grad!",
      win = "Das kommt in die Chronik!", lose = "Ich habe noch die Infotafel gelesen.",
    },
    unicorn = {
      start = "Wappentier faehrt voran!", pass = { "Platz da, ich steh auf dem Wappen!", "Ritter schlaegt Bauer, ich schlag Ritter!", "Heute regiert die Koenigin!" },
      boost = "RITTERSCHLAG-TURBO!", jump = "UEBER DEN BURGGRABEN! HUI!", stall = "Bin ueber einen Drachen gestolpert!",
      wall = "Klopf, klopf! Jemand zu Hause?", puddle = "Matsch! Die Wechselhose liegt zu Hause!",
      huhnHit = "Zurueck ins Nest, Schaetzchen!", huhnOk = "Huehner haben Vorfahrt!", krautHit = "Gemuese wird gegessen, nicht geworfen!", krautOk = "Daneben! Gibt trotzdem Krautsuppe!",
      treff = "Handarbeit, mein Spezialgebiet!",
      win = "Es war einmal ein Einhorn, das gewann!", lose = "Und wenn sie nicht gestorben sind...",
    },
    ferret = {
      start = "Eine Burg! Hat die ein Wasserrad?", pass = { "Mit Verlaub, werter Freund!", "Ich halt dir einen Platz an der Tafel frei!", "Folge mir, im Windschatten!" },
      boost = "RUECKENWIND, EDLE RITTER!", jump = "DAS KATAPULT WAR GUT BERECHNET!", stall = "Muehlrad klemmt! Moment!",
      wall = "Ups! Entschuldige, Burg!", puddle = "Matsch! Sehr zaehe Stroemung!",
      huhnHit = "Oh nein, alles gut bei dir?", huhnOk = "Huhu, Huhn! Toller Helm!", krautHit = "Treffer! Schoene Flugbahn!", krautOk = "Fast! Etwas weniger Gegenwind!",
      treff = "Oh! Das tut mir fast leid!",
      win = "Sieg! Kuchen fuer alle Ritter!", lose = "Dafuer hab ich den Koenig kennengelernt!",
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
