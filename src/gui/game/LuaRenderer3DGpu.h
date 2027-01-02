// Lola-Kart 3D · Zeichnen mit der Grafikeinheit (nur Android und Linux, nur mit R3D_GPU)
//
// Der Zeichner in LuaRenderer3D.cpp hat zwei Haelften: Erst rechnet er aus, welche Flaechen zu sehen sind und wo ihre Ecken im
// Bild liegen. Dann fuellt er sie Bildpunkt fuer Bildpunkt. Diese zweite Haelfte kann statt des Prozessors auch die
// Grafikeinheit uebernehmen. Strecken, Spielregeln und Lua merken davon nichts (Schalter: r3d.gpu).
//
// Ablauf je Bild: Die Helfer legen Ecken und Flaechen in reserve() ab, scene() gibt sie in Auftrag. Alles, was danach ins Bild
// kommt (Figuren, Rauch, Schrift, Anzeigen), sammelt LuaRenderer3DGpuCanvas.h. show() bringt das fertige Bild auf die Flaeche der
// App. Niemand wartet dabei auf die Grafikeinheit und nichts kommt zurueck, ausser auf Verlangen (finish mit Ziel).
//
// Wasser, Belaege, Spiegelungen, Himmel und Wetter: LuaRenderer3DGpuLook.h. Licht und Schatten: LuaRenderer3DGpuLight.h,
// Partikel und Fell: LuaRenderer3DGpuParticles.h. Was hier nicht geht, zeichnet der Prozessor (gpuReason in LuaRenderer3D.cpp).
#pragma once
#ifdef R3D_GPU
#include <vector>
#include <stdint.h>
#include "GameMediaDecode.h"

#if __has_include("LuaRenderer3DLight.h")
#include "LuaRenderer3DLight.h"
#else
namespace R3dGpu { struct WorldGeo { const float* xyz; int verts; uint32_t rev; const float* dyn; int dynVerts; }; }
#endif

namespace R3dGpu {

//! Ecke einer Flaeche: Ort im Bild in Bildpunkten, iz = Kehrwert der Tiefe wie im Tiefenpuffer
struct Vert {
    float    x, y, iz, u, v;
    uint16_t col;            // einfarbige Flaechen: Farbe samt Nebel
    uint8_t  tex;            // 0 = einfarbig, 1..16 = Texturplatz, 255 = eigenes Bild (Prim::image)
    uint8_t  light;          // Helligkeit, 255 = unveraendert
    int8_t   lu, lv;         // Belag: Sonne laengs der Texturachsen; Edelstein: lu = Versatz des Hintergrunds
    uint8_t  flags, pad;     // VF_...
    uint16_t cu, cv;         // Klarlack: Platz im Spiegelbild (65535 = Rand); Edelstein: cu = Zugabe (565), col = Faktor
};
enum : uint8_t { VF_FLOOR = 1, VF_COAT = 2, VF_FLAT = 4, VF_BACK = 8 };
//! Prim::image: 0 = Farbe oder Texturplatz, 1 + Nummer in Frame::images, dazu diese Sonderfaelle in der Reihenfolge des Zeichnens
enum : uint8_t { P_SURFACE = 200, P_LAVA = 201, P_WATER = 202, P_GLASS = 203 };
//! Ebenes Vieleck mit n Ecken ab first
struct Prim {
    uint32_t first;
    uint8_t  n;
    uint8_t  image;          // siehe oben
};

static constexpr int SLOTS = 16, LAMPS = 48;

//! Kamera eines Fensters. Ein Bildpunkt (x, y) in Sichttiefe z liegt bei pos + z * (fwd + (x - halfW) / fov * right + (halfH - y) / fov * up)
struct Camera { float pos[3], right[3], up[3], fwd[3], halfW, halfH, fov, yaw, pitch, time; };

//! Fuer eigene Durchgaenge (LuaRenderer3DGpuParticles.h): Bildziel, Texturen, Platz des Fensters
struct SceneView { unsigned fbo, color, depth; int tw, th, x, y, w, h, cell; Camera cam; };

struct LampIn { float p[3], range, d[3], spread, col[3], tail; int x0, x1, y0, y1; };

//! Himmelskuppel: drei Bilder, eins davon im Bau (siehe Dome in LuaRenderer3DAtmo.h)
struct DomeIn {
    const uint32_t* px[3]; uint32_t gen[3]; int rows[3];     // gen: neuer Inhalt, rows: so viele Zeilen stehen schon
    int   w, h, front, last;
    float mixNew;
    bool  disc; float dx, dy, dr, halo, haloPower, discCol[3], cover, corona;
};

//! Alles, was ueber gemalte Flaechen hinausgeht. fx = Bits aus LuaRenderer3DFx.h
struct Look {
    int   fx = 0;
    bool  atmo = false;
    // Belaege: je Platz 256 x 256 Texel mit Fernstufen (Farbe 565, Neigung), dazu Politur, Anteil nasser Stellen, Grundnaesse
    const uint32_t* surf[SLOTS] = {}; uint32_t surfRev[SLOTS] = {}; float surfP[SLOTS][4] = {};
    const uint8_t* macro = nullptr; const uint8_t* pool = nullptr;      // 128 x 128
    const int8_t* ripple = nullptr;                                     // 64 x 64 x 2 oder nullptr
    const uint8_t* cloud = nullptr; float cloudP[4] = {};               // 128 x 128; Staerke, Anteil, Versatz
    const uint32_t* coat = nullptr;                                     // 64 x 64, Farbe 565 | Deckkraft (0..32) << 16
    // Fluessigkeiten
    bool  liquids = false;
    const int8_t* slopeX = nullptr; const int8_t* slopeZ = nullptr; const uint8_t* web = nullptr;     // 256 x 256
    float liqOff[SLOTS][4] = {}, liqDeep[SLOTS][4] = {}, liqLight[SLOTS][4] = {}, liqPar[SLOTS][4] = {}, swellPh[SLOTS][4] = {}, swellG[SLOTS][4] = {};
    float sky[16][4] = {}, sunWater[2] = {};
    // Spiegelung
    float wetMin = 0.12f, sun[4] = {}, sunCol[3] = {};                  // sun: Ort im Bild, Staerke
    // Tageslicht
    float light[3] = { 1, 1, 1 }, haze[3] = {}, glow[3] = {}, hazeP[3] = {}, discAz = 0.0f;
    LampIn lamps[LAMPS]; int lampCnt = 0;
    const DomeIn* dome = nullptr;
};

//! Ecke einer festen Flaeche in der Welt, siehe LuaRenderer3DStatic.h und LuaRenderer3DGpuStatic.h
struct StaticVert {
    float    x, y, z, u, v;
    uint16_t mid[4];         // Mitte der Flaeche im Kasten der Strecke, Sichtweite in 1/16
    int16_t  n[4];           // Richtung, Nummer des Baums + 1
    int8_t   t[4], b[4];     // Achsen der Textur
    uint16_t col;
    uint8_t  tex, flags;     // flags: 1 Boden, 2 zweiseitig, 4 ohne Nebel, 8 Aufkleber, 16 gemalt, 32 krumm
    uint8_t  lum, rad, pad[2];
};
struct StaticRun { uint32_t first, count; uint8_t image; bool both; };      // Teil von StaticGeo::index, nach image geordnet, darin zweiseitige und krumme (both) hinten
struct StaticGeo {
    const StaticVert* verts = nullptr; size_t vertCount = 0; uint32_t rev = 0;
    const uint32_t* index = nullptr; const StaticRun* runs = nullptr; int runCount = 0;
    const float* trees = nullptr; int treeCount = 0;             // je Baum: Ort, Hoehe, Takt, Biegsamkeit, 0, 0
    float org[3], step[3], fog[4], sun[3], day[3], wind = 0, fovY = 1, texFar = 0, tex[16][4], shift[16][4];
};
//! Ecke eines Kart-Teils im eigenen Mass: Ort, Platz im Bild, Flaeche, Rundung, Farbe, Mitte der Flaeche
//! mat = Material der Flaeche, siehe KM_... in LuaRenderer3DGpuKartLook.h
struct KartVert { float x, y, z, u, v; int16_t n[4]; int8_t r[4]; uint16_t col, mat; float mid[3]; };
static constexpr int KART_PARTS = 120;
static constexpr int KART_LOOKS = 17;            // Platz 0 = ohne Materialien
//! Aufgestelltes Teil: m = drei Zeilen Lage (mit Groesse), dann Schattenstaerke, Klarlack + 2 * Platz in looks, Licht auf dem Bild, Groesse.
//! Ecken: erst flat einfarbige, dann painted gemalte (mit image = Nummer in Frame::images + 1)
struct KartPart { float m[16]; uint32_t first, flat, painted; float rad; int image; bool seen; };
struct KartGeo {
    const KartVert* verts = nullptr; const uint32_t* index = nullptr; size_t vertCount = 0, indexCount = 0;
    uint32_t epoch = 0;                                          // zaehlt, wenn alles neu ist; sonst kommt nur hinten etwas dazu
    const KartPart* parts = nullptr; int partCount = 0;
    const float* looks = nullptr;                                // KART_LOOKS mal 12 Werte, siehe setKartLook
};
//! Gehen die festen Flaechen den kurzen Weg? Richtet ihn beim ersten Aufruf ein.
bool staticReady();

struct Frame {
    Camera    cam = {};
    const Look* look = nullptr;
    const WorldGeo* world = nullptr;   // nur gefuellt, wenn lightOn()
    const KartGeo* karts = nullptr;    // Karts und Fahrer, nur zusammen mit fixed
    const StaticGeo* fixed = nullptr;  // feste Flaechen der Strecke, nullptr = stecken schon in reserve()
    int       w = 0, h = 0;
    int       zw = 0, zh = 0, zStepX = 1, zStepY = 1;      // kleiner Tiefenpuffer: jeder zStep-te Bildpunkt
    // Texturplaetze: Palettenbilder aller Stufen, siehe buildPalettedTex
    const uint8_t*  texIdx = nullptr;
    const uint16_t* texPal = nullptr;
    int       texCount = 0, texMips = 0, texShades = 0, palColors = 0;
    uint32_t  texRev = 0;                     // aendert sich mit jeder neu gebauten Textur
    const DecodedPng* const* images = nullptr;
    int       imageCount = 0;
    // Himmel: pano == nullptr heisst ueberall bgCol
    const DecodedPng* pano = nullptr;
    uint16_t  bgCol = 0, skyTopCol = 0, skyGroundCol = 0;
    int       panoTopY = 0, panoBotY = 0, panoH = 1;
    int32_t   uStart16 = 0, uDu16 = 0;
};

static constexpr int   MAX_CELLS = 9;           // Fenster im geteilten Bild
static constexpr float NEAR = 65535.0f;         // Tiefe der Anzeigen: vor allem

//! Zeiten des letzten Bildes in Mikrosekunden. gpu = reine Rechenzeit der Grafikeinheit, 0 = misst das Geraet nicht
struct Times { uint32_t submit, wait, copy, gpu; };

//! Gibt es hier eine brauchbare Grafikeinheit? Richtet sie beim ersten Aufruf ein.
bool ready();
//! Vor dem Rechnen der Flaechen; danach duerfen alle Helfer gleichzeitig reserve() rufen.
void begin();
//! Platz fuer eine Flaeche mit n Ecken, nullptr = voll
Vert* reserve(int n, uint8_t image);
//! Wohin die naechste Szene kommt: Groesse des ganzen Bildes, Ecke und Nummer des Fensters darin
void target(int w, int h, int x, int y, int cell);
//! Szene in Auftrag geben; danach gilt canvas(). false: ging schief, ready() liefert ab jetzt false
bool scene(const Frame& f);
//! Kleiner Tiefenpuffer eines frueheren Bildes, false = noch keiner da
bool depth(int cell, int zw, int zh, uint16_t* out);

//! Gehoert, was jetzt gezeichnet wird, auf die Grafikeinheit? Dann die Funktionen unten statt des Bildpuffers nehmen.
bool canvas();
//! In diesem Bild ist schon ein anderes Fenster gezeichnet
bool opened();
int  canvasW();
int  canvasH();
void endCell();                               // Fenster fertig
void whole();                                 // ab jetzt ueber alle Fenster zeichnen
void abandon();                               // Bild verwerfen, der Prozessor malt es neu
bool finish(uint16_t* fb, Times& t);          // Bild fertig; fb != nullptr: auch dorthin kopieren (dann wird gewartet)

void rect(float x, float y, float w, float h, uint16_t col, uint8_t alpha, float iz = NEAR);
void gradient(float y0, float y1, const uint8_t top[3], const uint8_t bottom[3]);
void circle(float cx, float cy, float r, uint16_t col);
void line(int x0, int y0, int x1, int y1, uint16_t col);
//! Vieleck in der Welt, Tiefe = z0 + gx * x + gy * y
void poly(const float* x, const float* y, int n, float z0, float gx, float gy, uint16_t col, uint8_t alpha);
void glow(float cx, float cy, float r, float iz, float soft, uint16_t col, uint8_t alpha, bool add);
//! Schriftzeichen oder runde Ecke; a muss bis masksCleared() stehen bleiben
//! zoom != 1: stufenlos skaliert, fuer Schrift, die staendig waechst (sonst braucht jede Groesse eine eigene Maske)
void mask(const uint8_t* a, int w, int h, float x, float y, uint16_t col, uint8_t alpha, float zoom = 1.0f);
void masksCleared();
//! Ecken: oben links, oben rechts, unten rechts, unten links. cutout: nur ganz deckend oder gar nicht
//! tint: Farbe * tint[0..2] + tint[3..5], nullptr = wie gemalt
void image(const DecodedPng& p, const float x[4], const float y[4], float iz, bool flip, bool cutout, const float* tint = nullptr);
//! Leuchtpunkt mit weichem Hof, Ring oder Schein (shape 0 Lampe, 1 Schein, 2 Ring); add = dazuzaehlen
void halo(float cx, float cy, float r, uint16_t col, float power, int shape, bool add);
//! Viereck mit Verlauf: Deckkraft je Ecke. look: 0 glatt, 1 Fensterkreuz, 2 Katze im Fenster
void shaded(const float x[4], const float y[4], const float iz[4], uint16_t col, const uint8_t alpha[4], int look, bool pane);
//! Alles bisher Gesammelte gehoert noch zur Welt: zeichnen, dann Spiegelungen im nassen Boden und Partikel
void worldLit();
void clippedImage(const DecodedPng& p, float x, float y, float w, float h, float yEnd, float shear, bool flip);
//! Fertig skaliertes Bild unter einer festen Nummer
void bitmap(uint32_t id, const uint16_t* rgb, const uint8_t* a, int w, int h, float x, float y);
//! Einmaliges Bild aus dem Speicher, empty = durchsichtige Farbe oder -1
void paste(const uint16_t* rgb, int stride, int w, int h, int empty, float x, float y, float dw, float dh, bool smooth);

//! Freigestellte Modelle (f.karts, f.fixed; beliebig viele Teile) in der Groesse f.w x f.h zeichnen und an diese Stelle der
//! Anzeigen setzen. false: geht hier nicht, dann rechnet der Prozessor und nimmt paste()
bool meshes(const Frame& f, float x, float y, float dw, float dh, bool smooth);

//! Zusatzarbeit ohne sichtbares Ergebnis im naechsten Bild, damit das Handy den Takt der Grafikeinheit anhebt (0..64)
void kick(int passes);

//! Flaeche der App (ANativeWindow) uebernehmen, nullptr = abgeben. slot: 0 = Handy, 1 = Fernseher
bool setWindow(int slot, void* window);
//! Anzeigen: fb == nullptr nimmt das mit finish() beendete Bild. rect = links, oben, rechts, unten in Bildpunkten der Flaeche
bool show(int slot, const uint16_t* fb, int stride, int w, int h, const float rect[4], bool smooth);
bool broken();
int  triangles();
//! Der Inhalt dieses Bildes hat sich geaendert oder es wird freigegeben; nullptr = alle. Aus jedem Thread erlaubt.
void imageChanged(const DecodedPng* png);
void worldEnd();                              // Welt fertig, es folgen die Anzeigen (kommt sonst von selbst mit der ersten Anzeige)
bool lightOn();                               // braucht das Licht die Dreiecke der Welt (Frame::world)?
#include "LuaRenderer3DGpuParticlesApi.h"
void worldView(const View& v);                // Kamera des Fensters, vor scene()

//! Name der Grafikeinheit oder warum es keine gibt
const char* info();

} // namespace R3dGpu
#endif
