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
// Noch nicht hier: Wasser und Lava, Belaege, Schatten, Spiegelungen, Klarlack, Edelsteine, Wetter. Braucht ein Bild etwas davon,
// zeichnet es der Prozessor (gpuReason in LuaRenderer3D.cpp).
#pragma once
#ifdef R3D_GPU
#include <stdint.h>
#include "GameMediaDecode.h"

namespace R3dGpu {

//! Ecke einer Flaeche: Ort im Bild in Bildpunkten, iz = Kehrwert der Tiefe wie im Tiefenpuffer
struct Vert {
    float    x, y, iz, u, v;
    uint16_t col;            // einfarbige Flaechen: Farbe samt Nebel
    uint8_t  tex;            // 0 = einfarbig, 1..16 = Texturplatz, 255 = eigenes Bild (Prim::image)
    uint8_t  light;          // Helligkeit, 255 = unveraendert; bei CLEAR die Deckkraft
};
//! Prim::image fuer einfarbige, durchsichtige Flaechen: kommen nach allem anderen
static constexpr uint8_t CLEAR = 255;
//! Ebenes Vieleck mit n Ecken ab first
struct Prim {
    uint32_t first;
    uint8_t  n;
    uint8_t  image;          // 0 = Farbe oder Texturplatz, sonst 1 + Nummer in Frame::images
};

struct Frame {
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
int  canvasW();
int  canvasH();
void endCell();                               // Fenster fertig
void whole();                                 // ab jetzt ueber alle Fenster zeichnen
void abandon();                               // Bild verwerfen, der Prozessor malt es neu
bool finish(uint16_t* fb, Times& t);          // Bild fertig; fb != nullptr: auch dorthin kopieren (dann wird gewartet)

void rect(float x, float y, float w, float h, uint16_t col, uint8_t alpha);
void gradient(float y0, float y1, const uint8_t top[3], const uint8_t bottom[3]);
void circle(float cx, float cy, float r, uint16_t col);
void line(int x0, int y0, int x1, int y1, uint16_t col);
//! Vieleck in der Welt, Tiefe = z0 + gx * x + gy * y
void poly(const float* x, const float* y, int n, float z0, float gx, float gy, uint16_t col, uint8_t alpha);
void glow(float cx, float cy, float r, float iz, float soft, uint16_t col, uint8_t alpha, bool add);
//! Schriftzeichen oder runde Ecke; a muss bis masksCleared() stehen bleiben
void mask(const uint8_t* a, int w, int h, float x, float y, uint16_t col, uint8_t alpha);
void masksCleared();
//! Ecken: oben links, oben rechts, unten rechts, unten links. cutout: nur ganz deckend oder gar nicht
void image(const DecodedPng& p, const float x[4], const float y[4], float iz, bool flip, bool cutout);
void clippedImage(const DecodedPng& p, float x, float y, float w, float h, float yEnd, float shear, bool flip);
//! Fertig skaliertes Bild unter einer festen Nummer
void bitmap(uint32_t id, const uint16_t* rgb, const uint8_t* a, int w, int h, float x, float y);
//! Einmaliges Bild aus dem Speicher, empty = durchsichtige Farbe oder -1
void paste(const uint16_t* rgb, int stride, int w, int h, int empty, float x, float y, float dw, float dh, bool smooth);

//! Flaeche der App (ANativeWindow) uebernehmen, nullptr = abgeben. slot: 0 = Handy, 1 = Fernseher
bool setWindow(int slot, void* window);
//! Anzeigen: fb == nullptr nimmt das mit finish() beendete Bild. rect = links, oben, rechts, unten in Bildpunkten der Flaeche
bool show(int slot, const uint16_t* fb, int stride, int w, int h, const float rect[4], bool smooth);
bool broken();
int  triangles();
//! Der Inhalt dieses Bildes hat sich geaendert oder es wird freigegeben; nullptr = alle. Aus jedem Thread erlaubt.
void imageChanged(const DecodedPng* png);
//! Name der Grafikeinheit oder warum es keine gibt
const char* info();

} // namespace R3dGpu
#endif
