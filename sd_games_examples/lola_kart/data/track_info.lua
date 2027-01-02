-- Lola-Kart 3D · Inhalt der Streckentafel vor dem Rennen (core/track_info.lua, render/track_info.lua)
--
-- Hier steht alles, was sich an Zeichen und Texten aendern laesst:
--   SIGNS   Zeichen je Art: Bild unter sprites/info/ und das Wort dazu
--   TRACKS  je Strecke zwei bis vier Karten { Art, Bild, Name, Text, Kurztext fuer die Pfotenparty },
--           mid = ab der Mitte, last = letzte Runde, beide { Bild, Text }
-- Bilder: sprites/info/<Bild>.png (288 x 150) und klein fuers Tab5 unter sprites/info/klein/ (200 x 104).
-- Abkuerzungen fehlen absichtlich: Die erklaeren die Schilder waehrend der Fahrt.
local I = {}

I.SIGNS = {
  good = { "zeichen_gut", "Hol's dir" },
  bad  = { "zeichen_schlecht", "Ausweichen" },
  both = { "zeichen_beides", "Hat einen Haken" },
  new  = { "zeichen_neutral", "Ändert sich" },
}

local function lane(t) return { "good", t .. "_gasse", "Turbo-Gasse", "Ganz eng innen durch die Kurve: Turbo!", "ganz innen: Turbo" } end
local function gate(t) return { "both", t .. "_tor", "Drift-Tor", "Geht nur auf, wenn dein Drift funkelt. Sonst bremst es.", "nur mit Drift-Funken" } end

I.TRACKS = {
  { lane("t01"), gate("t01"), mid = { "t01_mid", "Nasse Kurve: Drift lädt schneller." }, last = { "t01_last", "Maulwurfshügel: hüpf drüber!" } },
  { lane("t02"), gate("t02"), mid = { "t02_mid", "Gartenschlauch! Vorbei oder hüpfen." }, last = { "t02_last", "Bienen innen. Außen ist frei." } },
  { lane("t03"), gate("t03"), mid = { "t03_mid", "Das Licht geht aus." }, last = { "t03_last", "Teppich weg: innen ist es kürzer." } },
  { lane("t04"), gate("t04"), mid = { "t04_mid", "Die Schornsteine qualmen." }, last = { "t04_last", "Windböen: lenk dagegen." } },
  { { "good", "t05_ringe", "Ballons im Flug", "Flieg durch die Ballons: Turbo oder Item.", "Turbo oder Item" },
    { "bad", "t05_sauger", "Saugroboter", "Er fährt hin und her. Weich aus.", "ausweichen" },
    mid = { "t05_mid", "Kissen fallen: Achte auf Schatten." }, last = { "t05_last", "Pantoffeln! Weich aus." } },
  { { "bad", "t06_maeher", "Mähroboter", "Er mäht quer über die Bahn. Weich aus.", "ausweichen" },
    { "bad", "t06_enten", "Entenfamilie", "Sie watschelt über die Straße. Weich aus.", "ausweichen" },
    { "bad", "t06_auto", "Ausparker", "Ein Auto fährt rückwärts heraus. Abstand!", "Abstand halten" },
    mid = { "t06_mid", "Hochwasser! Brücke: rechts halten." }, last = { "t06_last", "Das Garagentor geht auf und zu." } },
  { { "bad", "t07_wagen", "Einkaufswagen", "Sie rollen durch die Gänge. Weich aus.", "ausweichen" },
    { "bad", "t07_putz", "Putzroboter", "Er putzt quer durch den Laden. Weich aus.", "ausweichen" },
    mid = { "t07_mid", "Kasse 3 öffnet!" }, last = { "t07_last", "Ladenschluss: Licht aus, Wagen los!" } },
  { { "bad", "t08_rentier", "Rentier", "Es trabt über die Bahn. Weich aus.", "ausweichen" },
    { "bad", "t08_ball", "Schneeball, Rodler", "Sie kommen von der Seite. Hüpf drüber!", "drüberhüpfen" },
    mid = { "t08_mid", "Glatte Bahn und Schneemänner." }, last = { "t08_last", "Der Schlitten wirft Items ab!" } },
  { { "good", "t09_laser", "Laserpunkt", "Fang ihn: langer Turbo! Einmal je Runde.", "fangen: Turbo" },
    { "both", "t09_minze", "Katzenminze", "Erst Turbo, danach wird es rutschig.", "Turbo, dann rutschig" },
    { "bad", "t09_sauger", "Saugroboter", "Er fährt hin und her. Weich aus.", "ausweichen" },
    mid = { "t09_mid", "Ein Wollknäuel rollt. Hüpfen!" }, last = { "t09_last", "Regenwürmer fangen: Turbo." } },
  { { "bad", "t10_schaf", "Schäfchen", "Sie hüpfen über die Bahn. Hüpf auch!", "drüberhüpfen" },
    { "good", "t10_traum", "Fischregen", "Manchmal regnet es Fische. Fang sie: Turbo!", "fangen: Turbo" },
    mid = { "t10_mid", "Sternschnuppen: Item oder Turbo." }, last = { "t10_last", "Der Mond saugt: lenk dagegen." } },
  { { "good", "t11_glas", "Leckerli-Glas", "Fahr dicht am Tresen vorbei: Turbo für alle!", "Turbo für alle" },
    { "both", "t11_band", "Laufband", "Eine Spur ist schnell, die andere bremst.", "eine Spur bremst" },
    { "bad", "t11_bello", "Bello", "WUFF! Er bellt dich zur Seite.", "bellt dich weg" },
    mid = { "t11_mid", "Nasser Flur, Laufband andersrum." }, last = { "t11_last", "Dr. Pfote kommt mit dem Kescher!" } },
  { { "bad", "t12_krabbe", "Krabbe", "Sie kneift! Hüpf drüber.", "drüberhüpfen" },
    { "bad", "t12_moewe", "Möwe", "Sie fliegt tief über die Bahn. Weich aus.", "ausweichen" },
    mid = { "t12_mid", "Ebbe: Sandbank frei! Kokosnüsse!" }, last = { "t12_last", "Durch den Vulkan! Eis = Item." } },
  { { "bad", "t13_huhn", "Hühner", "Sie gackern über den Weg. Hüpf drüber!", "drüberhüpfen" },
    { "bad", "t13_wolle", "Wollknäuel", "Es rollt dir entgegen. Hüpf drüber!", "drüberhüpfen" },
    mid = { "t13_mid", "Nach Runde 1 steht die Burg." }, last = { "t13_last", "Belagerung: Schieß über die Platten!" } },
  { { "bad", "t14_platte", "Pfotenplatten", "Klick! Dann fliegen Pfeile. Fahr vorbei oder hüpf.", "lösen Pfeile aus" },
    { "bad", "t14_graete", "Fischgräten", "Sie pendeln hin und her. Hüpfen hilft nicht.", "pendeln quer" },
    mid = { "t14_mid", "Ein Baum fällt: neue Brücke." }, last = { "t14_last", "Hochwasser! Oben durch." } },
  { { "both", "t15_pommes", "Pommes und Eis", "Kurzer Turbo! Aber dann kommen die Wespen.", "Turbo, dann Wespen" },
    { "good", "t15_dusche", "Rasensprenger", "Links oder in der Mitte durch: Wespen weg!", "vertreibt Wespen" },
    { "bad", "t15_kralle", "Kralles Pfiff", "Er wirft einen Rettungsring. Weich aus oder hüpf.", "wirft Rettungsringe" },
    { "good", "t15_ring", "Der Zehner", "Triff den gelben Ring: Turbo! Daneben bremst.", "Ring treffen: Turbo" },
    mid = { "t15_mid", "Wellen! Hüpf drüber: Turbo." }, last = { "t15_last", "Badeschluss, Wellenbad leer!" } },
  -- 16 Miaukyo
  { { "both", "t16_sushi", "Sushi-Band", "Lachs gibt Turbo, Wasabi bremst.", "Lachs: Turbo, Wasabi: nein" },
    { "bad", "t16_schirm", "Schirmkatzen", "Sie gehen bei Grün. Fahr durch die Lücke.", "gehen bei Grün" },
    { "bad", "t16_van", "Lieferwagen", "Blinkt vor dem Spurwechsel. Dahinter: Windschatten!", "blinkt, dann wechselt er" },
    { "good", "t16_oma", "Oma Drift", "Bleib am Pass hinter ihr: Windschatten!", "gibt Windschatten" },
    mid = { "t16_mid", "Catzilla schubst! Unten weiter." }, last = { "t16_last", "Sein Schwanz ist die Schanze!" } },
}

return I
