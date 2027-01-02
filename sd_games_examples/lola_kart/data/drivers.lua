return function(G)
  -- Fahrer inkl. individueller KI-Persoenlichkeit (ehrliches Fahren ohne Rubberbanding!)
  -- skins: Kostueme in der Reihenfolge der Auswahl (Bilder drv_<id>_skin, drv_<id>_skin2, drv_<id>_skin3, siehe G.skinSuffix)
  -- stage: Kostueme, die auch auf dem Podium und in der Katzbalgerei eigene Bilder haben (siehe G.stageId)
  G.DRIVERS = {
    { id = "lola",     name = "Lola",          skins = { "Astronaut", "Meisterdetektivin" },   drvFile = "sprites/drv_lola.png",     podiumFile = "sprites/podium_lola.png",     col = {236, 72, 153}, defKart = 2, defCol = 2, altKart = 2, altCol = 2,
      ai = { pace = 0.995, corner = 0.92, dodge = 0.90, boostHunt = 0.85, itemFreq = 0.80, jitter = 0.05, driftBias = 0.85 } },
    { id = "snuggles", name = "Mr. Snuggles",  skins = { "Gentleman", "Meisterdetektiv" },   drvFile = "sprites/drv_snuggles.png", podiumFile = "sprites/podium_snuggles.png", col = {59, 130, 246}, defKart = 1, defCol = 3, altKart = 1, altCol = 3,
      ai = { pace = 1.000, corner = 0.96, dodge = 0.88, boostHunt = 0.78, itemFreq = 0.75, jitter = 0.04, driftBias = 0.95 } },
    { id = "fox",      name = "Fuchs",         skins = { "Rennfahrer", "Falsches Kueken" },  drvFile = "sprites/drv_fox.png",      podiumFile = "sprites/podium_fox.png",      col = {22, 163, 74},  defKart = 4, defCol = 4, altKart = 4, altCol = 4,
      ai = { pace = 0.990, corner = 0.88, dodge = 0.85, boostHunt = 0.96, itemFreq = 0.92, jitter = 0.07, driftBias = 0.80 } },
    { id = "duck",     name = "Entenkueken",   skins = { "Kaiser-Ente", "Bademeister", "Falscher Fuchs" }, drvFile = "sprites/drv_duck.png",     podiumFile = "sprites/podium_duck.png",     col = {234, 179, 8},  defKart = 10, defCol = 1, altKart = 10, altCol = 1,
      ai = { pace = 0.960, corner = 0.78, dodge = 0.68, boostHunt = 0.82, itemFreq = 0.70, jitter = 0.11, driftBias = 0.45 } },
    { id = "orange",   name = "Oranger Kater", skins = { "Bandit", "Don Lachs" },      drvFile = "sprites/drv_orange.png",   podiumFile = "sprites/podium_orange.png",   col = {249, 115, 22}, defKart = 6, defCol = 1, altKart = 3, altCol = 1,
      ai = { pace = 0.985, corner = 0.74, dodge = 0.62, boostHunt = 0.90, itemFreq = 0.98, jitter = 0.14, driftBias = 0.70 } },
    { id = "baby",     name = "Baby",          skins = { "Super-Baby", "Dino-Baby" },  drvFile = "sprites/drv_baby.png",     podiumFile = "sprites/podium_baby.png",     col = {139, 92, 246}, defKart = 1, defCol = 7, altKart = 1, altCol = 7,
      ai = { pace = 0.945, corner = 0.70, dodge = 0.52, boostHunt = 0.48, itemFreq = 0.55, jitter = 0.18, driftBias = 0.25 } },
    { id = "dobby",    name = "Dobby",         skins = { "Gold-Socke", "Disco-Dobby" },  drvFile = "sprites/drv_dobby.png",    podiumFile = "sprites/podium_dobby.png",    col = {226, 232, 240},defKart = 7, defCol = 6, altKart = 2, altCol = 6,
      ai = { pace = 0.972, corner = 0.90, dodge = 0.92, boostHunt = 0.72, itemFreq = 0.60, jitter = 0.04, driftBias = 0.55 } },
    { id = "peng_m",   name = "Herr Pinguin",  skins = { "Muay Thai", "Hawaiiurlaub" },   drvFile = "sprites/drv_peng_m.png",   podiumFile = "sprites/podium_peng_m.png",   col = {14, 165, 233}, defKart = 8, defCol = 10, altKart = 4, altCol = 3,
      ai = { pace = 0.982, corner = 0.95, dodge = 0.84, boostHunt = 0.74, itemFreq = 0.70, jitter = 0.05, driftBias = 0.92 } },
    { id = "peng_f",   name = "Frau Pinguin",  skins = { "Muay Thai", "Rockstar" },   drvFile = "sprites/drv_peng_f.png",   podiumFile = "sprites/podium_peng_f.png",   col = {20, 184, 166}, defKart = 2, defCol = 8, altKart = 2, altCol = 8,
      ai = { pace = 0.978, corner = 0.93, dodge = 0.86, boostHunt = 0.80, itemFreq = 0.72, jitter = 0.06, driftBias = 0.88 } },
    { id = "girl",     name = "Girl",          skins = { "Kung-Fu", "Zauberschuelerin" },     drvFile = "sprites/drv_girl.png",     podiumFile = "sprites/podium_girl.png",     col = {168, 85, 247}, defKart = 9, defCol = 12, altKart = 1, altCol = 2,
      ai = { pace = 0.992, corner = 0.95, dodge = 0.91, boostHunt = 0.84, itemFreq = 0.82, jitter = 0.04, driftBias = 0.86 } },
    { id = "boy",      name = "Boy",           skins = { "Gamer", "Ritter Kochtopf" },       drvFile = "sprites/drv_boy.png",      podiumFile = "sprites/podium_boy.png",      col = {56, 189, 248}, defKart = 5, defCol = 11, altKart = 4, altCol = 6,
      ai = { pace = 0.986, corner = 0.87, dodge = 0.83, boostHunt = 0.93, itemFreq = 0.90, jitter = 0.08, driftBias = 0.82 } },
    { id = "owl",      name = "Krachkauz", skins = { "Nachtschicht" },   drvFile = "sprites/drv_owl.png",      podiumFile = "sprites/podium_owl.png",      col = {190, 40, 52},  defKart = 1, defCol = 1, altKart = 1, altCol = 1,
      ai = { pace = 0.988, corner = 0.97, dodge = 0.93, boostHunt = 0.76, itemFreq = 0.66, jitter = 0.03, driftBias = 0.78 } },
    { id = "unicorn",  name = "Frau Einhorn",  skins = { "Spielleiterin" },   drvFile = "sprites/drv_unicorn.png",  podiumFile = "sprites/podium_unicorn.png",  col = {196, 112, 222}, defKart = 8, defCol = 7, altKart = 4, altCol = 7,
      ai = { pace = 0.989, corner = 0.94, dodge = 0.94, boostHunt = 0.80, itemFreq = 0.86, jitter = 0.04, driftBias = 0.80 } },
    { id = "ferret",   name = "Frettchen",     skins = { "Formel 1" }, stage = { true }, drvFile = "sprites/drv_ferret.png",   podiumFile = "sprites/podium_ferret.png",   col = {20, 150, 142}, defKart = 1, defCol = 6, altKart = 1, altCol = 6,
      ai = { pace = 0.988, corner = 0.95, dodge = 0.92, boostHunt = 0.90, itemFreq = 0.74, jitter = 0.05, driftBias = 0.82 } },
  }

  local CHAR_QUIPS = {
    lola = {
      start  = "Auf die Pfoten, los!",
      pass   = { "Miau! Tschuess!", "Platz da, kurze Beine!", "Schnurr-Ueberholmanoever!", "Miaow-Power!" },
      boost  = "KATZEN-TURBO!", star = "FLAUSCH-SCHILD AN! (6s)",
      jump   = "HOPS! KURZE BEINE FLIEGEN!", puddle = "Iih! Nasses Pfotenbad!",
      stall  = "Miau! Stehen geblieben!", vacHit = "Aaaah! Der Saugroboter!",
      vacOk  = "Knapp am Robo-Feger vorbei!", wall = "Miau! Kurve verpasst!",
      win    = "Ab auf die Katzenmatte!", lose = "Noch ne Runde Milch!",
      podium = "Miau! Kurze Beine, grosser Pokal!",
    },
    snuggles = {
      start  = "Snuggles startet! Lange Beine voraus!",
      pass   = { "Mit meinen langen Beinen locker vorbei!", "Kater-Tempo! Tschuess!", "Schnurr-Ueberholmanoever!", "Elegante Kater-Pfoten!" },
      boost  = "KATER-TURBO MIT EXTRA-SCHRITT!", star = "KATER-SCHILD AN! UNANTASTBAR!",
      jump   = "ELEGANTER KATER-SATZ! LANGE BEINE!", puddle = "Bah! Meine schoenen langen Pfoten nass!",
      stall  = "Kurz die Schnurrhaare sortieren!", vacHit = "Fauch! Weg mit dem Saug-Dings!",
      vacOk  = "Drueberweg stolziert! Lange Beine!", wall = "Uff! Meine langen Beine gestossen!",
      win    = "Als Kater direkt aufs Kissen!", lose = "Mehr Thunfisch, weniger Kurven!",
      podium = "Mit langen Beinen ganz nach oben!",
    },
    fox = {
      start  = "Schlauer Fuchs waehlt die Ideallinie!",
      pass   = { "Ausgetrickst und vorbei!", "Der Fuchs riecht den Sieg!", "Schlau abgekuerzt!", "Buschiger Schweif im Wind!" },
      boost  = "FUCHS-SPRINT DURCHS UNTERHOLZ!", star = "WALD-MAGIE! VOLLER SCHUTZ!",
      jump   = "FUCHS-SPRUNG UEBER DEN ZAUN!", puddle = "Brrr! Nasses Fuchsfell!",
      stall  = "Mist, kurz die Faehrte verloren!", vacHit = "Das Ding jagt mir den Schweif ein!",
      vacOk  = "Flink um den Saug-Blechhaufen!", wall = "Autsch, an die Bande gedoetzt!",
      win    = "Herrchen grinst! Bau-Meister!", lose = "Im naechsten Bau wird's besser!",
      podium = "Schlau gefahren, golden abgesahnt!",
    },
    duck = {
      start  = "Quak-Krone sitzt! Vollgas!",
      pass   = { "Quak! Watschel-Ueberholmanoever!", "Platz fuer Ihre Enten-Hoheit!", "Schnabel nach vorn, quak!", "Goldene Krone voraus!" },
      boost  = "TURBO-WATSCHELN! QUAK!", star = "KOENIGLICHER ENTENSCHUTZ! (6s)",
      jump   = "FLUEGEL-FLUG! QUAK-HOCH!", puddle = "Planschen! Eigentlich voll mein Ding!",
      stall  = "Kurz im Watschelgang stecken geblieben!", vacHit = "QUAK! Der frisst meine Federn!",
      vacOk  = "Hoheitsvoll vorbeigewatschelt!", wall = "Quak! Meine Krone wackelt!",
      win    = "Majestaetisch ins Ziel gewatschelt!", lose = "Quak... meine Krone verrutscht!",
      podium = "Quak! Die Kroenchen-Siegerin!",
    },
    orange = {
      start  = "Kein Napf sicher! Vollgas!",
      pass   = { "Platz da, ich bin der Boss!", "Ein Oranger bremst fuer nix!", "Eine Gehirnzelle, volles Gas!", "Ruppig vorbei! Mraaow!" },
      boost  = "ORANGE-CHAOS-TURBO!!", star = "ICH BIN UNZERSTOERBAR! MRAAOW!",
      jump   = "WILDER KATER-KATAPULT!", puddle = "PFUI! WASSER! ICH HASSE WASSER!",
      stall  = "Wer hat die Mauer hier hingebaut?!", vacHit = "KAMPF DEM BLECHMONSTER!!",
      vacOk  = "Ha! Dem Ding hab ich's gezeigt!", wall = "HEY! DIE WAND WAR VORHIN NICHT DA!",
      win    = "Alle Leckerlis gehoeren jetzt mir!", lose = "Gehirnzelle war kurz abgemeldet...",
      podium = "Der wilde Kater holt sich alles!",
    },
    baby = {
      start  = "Brumm brumm! Gaga-Vollgas!",
      pass   = { "Hihi! Alle ueberholt! Dada!", "Schnuller fest im Mund, brumm!", "Windel-Turbo vorbei!", "Gugu! Tschuess ihr Lahmen!" },
      boost  = "BREI-RAKETEN-BOOST!", star = "KUSCHELDECKE AN! NIX PASSIERT!",
      jump   = "HUIII! FLIEGE-WAGEN!", puddle = "Plitsch platsch! Lustiges Wasser!",
      stall  = "Ups, Schnuller runtergefallen!", vacHit = "Uaaah! Boeses Brumm-Monster!",
      vacOk  = "Hihi, Brummi-Roboter ausgetrickst!", wall = "Bumm! Wackelt lustig!",
      win    = "Gugu! Goldene Rassel verdient!", lose = "Muede... brauche Mittagsschlaf...",
      podium = "Dada! Kleinster Fahrer, groesster Pokal!",
    },
    dobby = {
      start  = "Dobby hat eine Socke und 100% Akku!",
      pass   = { "Platz da! Dobby saugt vorbei!", "Dobby ist ein freies Renn-Kart!", "Glubschaugen auf die Ideallinie!", "Buersten auf Turbo, Meister!" },
      boost  = "SAUGKRAFT STUFE MAX! WRUUUM!", star = "SOCKE DER UNVERWUNDBARKEIT!",
      jump   = "FLIEGENDER STAUBSAUGER! HUI!", puddle = "BZZZT! WASSER IM STAUBBEHAELTER!",
      stall  = "Fehler 404: Stuhlbein im Weg!", vacHit = "Huch! Ein Verwandter im Weg?!",
      vacOk  = "Kollegen freundlich umfahren!", wall = "BUMP! Hindernissensor kalibriert!",
      win    = "Meister! Dobby hat gewonnen!", lose = "Dobby muss erst zur Ladestation...",
      podium = "Dobby ist ein freier Champion!",
    },
    peng_m = {
      start  = "Herr Pinguin rueckt die Fliege zurecht!",
      pass   = { "Gestatten, Ueberholmanoever!", "Auf dem Bauch flutscht es besser!", "Eisige Praezision, Tschuess!", "Hervorragende Linienwahl!" },
      boost  = "ANTARKTIS-EXPRESS! VOLLDAMPF!", star = "EISPANZER AKTIVIERT! KALTBLUTIG!",
      jump   = "ELEGANTER FRACK-SPRUNG!", puddle = "Endlich angenehme Eis-Temperatur!",
      stall  = "Halt! Kurz die Fliege gerichtet!", vacHit = "Unerhoert! Mein schoener Frack!",
      vacOk  = "Mit Contenance vorbeigeglitten!", wall = "Verzeihung! Leichte Kollision!",
      win    = "Ein Triumph der Gentleman-Kunst!", lose = "Ein wahrer Herr gratuliert hoeflich!",
      podium = "Meine Verehrung! Gold im Frack!",
    },
    peng_f = {
      start  = "Schleife sitzt, Piste frei!",
      pass   = { "Mit Charme und Tempo vorbei!", "Schick gewatschelt, Tschuess!", "Frau Pinguin zieht davon!", "Eleganz schlaegt Kurven!" },
      boost  = "GLITZER-EIS-TURBO!", star = "WINTER-ZAUBER-SCHILD! (6s)",
      jump   = "PIROUETTE DURCH DIE LUFT!", puddle = "Herrlich erfrischendes Kuehlbad!",
      stall  = "Kurz die rosa Schleife geprueft!", vacHit = "Oh je, das zerzaust meine Schleife!",
      vacOk  = "Ganz grazioes vorbei getanzt!", wall = "Huch, die Kurve kam ploetzlich!",
      win    = "Schleife, Eleganz und Sieg!", lose = "Beim naechsten Rennen glaenze ich!",
      podium = "Koenigin auf Eis und Asphalt!",
    },
    girl = {
      start  = "Brille sitzt, Buch zu, Vollgas!",
      pass   = { "Hiia! Locker vorbei!", "Die Kurve stand im Buch!", "Kung-Fu-Linie, tschuess!", "Schlau & blitzschnell!" },
      boost  = "ZAUBERBUCH-TURBO! KAPITEL VOLLGAS!", star = "GOLDENES CHI-SCHILD!",
      jump   = "FLIEGENDER WIRBELKICK!", puddle = "Huch! Meine Brille wird nass!",
      stall  = "Kurz die Brille zurechtgerueckt!", vacHit = "Hey! Nicht mein Buch aufsaugen!",
      vacOk  = "Eleganter Ausfallschritt!", wall = "Autsch! Das stand nicht im Kapitel!",
      win    = "Erst siegen, dann schmoekern!", lose = "Ich les noch die Ideallinie nach!",
      podium = "Meisterin im Lesen und Racen!",
    },
    boy = {
      start  = "Anstoss! Bambini-Vollgas!",
      pass   = { "TOOOOR! Vorbei gedribbelt!", "Level up! Tschuess!", "Steilpass auf die Spitze!", "Highscore-Tempo!" },
      boost  = "PIXEL-TURBO! COMBO x10!", star = "GAMER-MODUS: UNBESIEGBAR!",
      jump   = "FALLRUECKZIEHER IN DER LUFT!", puddle = "Platsch! Graetsche im Regen!",
      stall  = "Oops! Baustein verloren!", vacHit = "Aah! Der frisst meine Bausteine!",
      vacOk  = "Sauber ausgespielt!", wall = "Pfosten! Knapp daneben!",
      win    = "TOOOOR! Champ auf Platz 1!", lose = "Nochmal! Neues Match!",
      podium = "Pokal, Pizza & Highscore!",
    },
    owl = {
      start  = "Statistisch gesehen gewinne ich!",
      pass   = { "Genau genommen war das meine Spur!", "Links ueberholt! Steht im Handbuch!", "Lauter! Schneller! Schlauer!", "Algorithmus Ueberholen: fertig!" },
      boost  = "DOPPELBASS-TURBO! WUMMS!", star = "FIREWALL AKTIV! KEIN DURCHKOMMEN!",
      jump   = "WURFPARABEL! WIE BERECHNET!", puddle = "Wasser und Elektronik? Dilettanten!",
      stall  = "Neustart... bitte warten!", vacHit = "Dieser Roboter hat einen Bug!",
      vacOk  = "Seine Route war trivial!", wall = "Die Wand steht da falsch!",
      win    = "Was zu beweisen war!", lose = "Messfehler! Eindeutig ein Messfehler!",
      podium = "Zugabe! Ich hab's ja gleich gesagt!",
    },
    unicorn = {
      start  = "Alle angeschnallt? Dann los!",
      pass   = { "Ich zaehle bis drei, dann ueberhole ich!", "Links blinken, rechts staunen!", "Ihr macht das ganz toll! Tschuess!", "Den Spielzug kenn ich auswendig!" },
      boost  = "HORN VORAUS! REGENBOGEN-TURBO!", star = "STILLE-TREPPE-SCHILD! KEINER RAN!",
      jump   = "HOPPE, HOPPE, REITER!", puddle = "Pfuetzen sind paedagogisch wertvoll!",
      stall  = "Durchatmen. Bis fuenf zaehlen.", vacHit = "Aufraeumen ist erst um sechs!",
      vacOk  = "Wenigstens einer, der saugt!", wall = "Wir fassen die Bande nicht an!",
      win    = "Und jetzt klatschen wir alle!", lose = "Dabei sein zaehlt. Revanche zaehlt mehr!",
      podium = "Sieg nach Spielregeln, mein Schatz!",
    },
    ferret = {
      start  = "Rueckenwind fuer alle!",
      pass   = { "Bleib ruhig in meinem Windschatten!", "Darf ich? Danke, sehr lieb!", "Laut Simulation passe ich hier durch!", "Du faehrst toll! Bis gleich!" },
      boost  = "VOLLE STROEMUNG! WUSCH!", star = "GRENZSCHICHT LIEGT AN!",
      jump   = "AUFTRIEB! ICH HAB AUFTRIEB!", puddle = "Wasser! Mein Fachgebiet!",
      stall  = "Stroemungsabriss! Moment...", vacHit = "Saugrohr! Falsche Richtung!",
      vacOk  = "Sauber umstroemt!", wall = "Ups! Staupunkt gefunden!",
      win    = "Die Simulation hatte recht!", lose = "Ich mittle uns: alle Erster!",
      podium = "Gemittelt seid ihr alle gleich lieb!",
    },
  }

  --- Strecken-Hook fuer Sprueche. Standard: `fallback` bzw. allgemeiner Fahrer-Spruch.
  -- Strecken (z. B. Strecke 8) ueberschreiben dies verkettet in ihrem Daten-Modul.
  function G.trackQuip(drvIdx, key, fallback)
    if fallback ~= nil then return fallback end
    return G.getQuip(drvIdx, key)
  end

  function G.getQuip(drvIdx, key)
    local d = G.DRIVERS[drvIdx]
    local cq = d and CHAR_QUIPS[d.id] or CHAR_QUIPS.lola
    local v = cq[key]
    if type(v) == "table" then
      local t = (G.raceTime or 0) + game.time()
      return v[(math.floor(t * 10 + drvIdx * 3) % #v) + 1]
    end
    return v or ""
  end
end
