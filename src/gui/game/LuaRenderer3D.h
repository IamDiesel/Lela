#pragma once

#include <stdint.h>
#include "GameMediaDecode.h"
#ifdef R3D_GPU
#include "LuaRenderer3DGpu.h"
#endif

// Schneller Dual-Core & SRAM-Band 3D-Software-Renderer
// mit 8x8 Spatial-Grid, Band-Binning, Block-Hi-Z, Deferred Sky, Paletten-LUT,
// Dual-Core Phase-1, Hybrid/CB-1280p und Fixed-Point Scanlines fuer Lela OS.
namespace LuaRenderer3D {

void clear();
void release();
void finalize();
void setFog(float startDist, float slope, int minMul);
void setDistScale(float mult); // 1.0 = normal, >1 = weiter, <=0 = unbegrenzt (kein maxDist-Culling)
void setSkyPanorama(const DecodedPng* png, uint16_t skyTopCol, uint16_t groundCol, float horizonBias = 0.0f);
void setResolutionMode(int mode); // 1=320..5=960, 6=1280p Hybrid, 7=1280p CB, 8=1280p Nativ, 9=1920x996

void genTex(int slot, const char* preset, uint16_t colA, uint16_t colB); // slot 1..16
bool setTexFromPng(int slot, const DecodedPng& png);
void setTexScroll(int slot, float duPerSec, float dvPerSec);

void addTri(const float x[3], const float y[3], const float z[3],
            uint16_t col, float maxDist = 0.0f, uint8_t flags = 1,
            uint8_t texId = 0, const float u[3] = nullptr, const float v[3] = nullptr);

void addQuad(const float x[4], const float y[4], const float z[4],
             uint16_t col, float maxDist = 0.0f, uint8_t flags = 1);

void addQuadTex(const float x[4], const float y[4], const float z[4],
                uint16_t col, float maxDist, uint8_t flags,
                uint8_t texId, float uScale, float vScale);

void addQuadSprite(const DecodedPng* png, const float x[4], const float y[4], const float z[4],
                   float maxDist = 0.0f, uint8_t flags = 2);

// Tauscht das Bild aller damit gebauten Wandbilder, ohne die Strecke neu aufzubauen (z. B. Tuer geht auf)
bool swapQuadSprite(const DecodedPng* from, const DecodedPng* to);

void addBox(float x0, float y0, float z0,
            float x1, float y1, float z1,
            uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
            float maxDist = 0.0f, uint8_t faceMask = 63, uint8_t flags = 0);

void addBoxTex(float x0, float y0, float z0,
               float x1, float y1, float z1,
               uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
               float maxDist, uint8_t faceMask, uint8_t flags,
               uint8_t texTop, uint8_t texSide, float uvScale);

//! Liefert die Nummer des Bildes (fuer setPropHidden) oder -1, wenn kein Platz ist.
int addProp(const DecodedPng* png, float wx, float wy, float wz,
             float worldH, float maxDist = 140.0f, bool flipX = false);
void setPropHidden(int index, bool hidden);

// ---- Sonne ----
// Richtungslicht fuer untexturierte Flaechen. Wird beim Aufbau der Strecke einmalig in die Flaechenfarbe
// eingerechnet und kostet deshalb beim Zeichnen nichts. strength 0 = aus (Farben wie angegeben).
void setSun(float dx, float dy, float dz, float strength);

// ---- Kleine bewegliche 3D-Objekte (Meshes) ----
// Ein Mesh wird einmal definiert und darf dann in jedem Bild beliebig oft gezeichnet werden. pushMesh gehoert
// VOR render(): Die Flaechen laufen durch dieselbe Projektion und denselben Z-Puffer wie die Strecke.
// verts: xyz je Punkt. faces: 4 Punkt-Indizes (0-basiert, 4. = 0xFFFF bei Dreiecken), Aussenseite = e1 x e2.
struct MeshFace {
    uint16_t v[4];
    uint16_t col;
};
// uv (nur Android/Linux): zwei Werte je Punkt, 0..1 im gemalten Bild von pushMesh(paint); u < 0 = Punkt ohne Bild
// kart: eigenes Fach der 3D-Karts (nicht auf dem Tab5), das clearMeshes(true) allein leert
int  defineMesh(const float* verts, int vertCnt, const MeshFace* faces, int faceCnt, const float* uv = nullptr, bool kart = false); // Mesh-Nr. ab 1, 0 = voll
void clearMeshes(bool onlyKarts = false);
bool pushMesh(int id, float wx, float wy, float wz, float yaw, float scale,
              float pitch = 0.0f, float roll = 0.0f, float shade = 0.0f, const DecodedPng* paint = nullptr);
#ifndef ESP_PLATFORM
// Alle Kart-Teile ab jetzt unter slot merken (slot < 0: aufhoeren). at = x, y, z, Gieren, Nicken, Rollen des Karts
constexpr int MAX_KEPT = 16;
void keepMeshes(int slot, const float at[6]);
bool againMeshes(int slot, const float at[6]);     // die gemerkten Teile mit dem Kart an dieser Lage noch einmal aufstellen
#endif
// Aufbau eines gemalten Bildes: oben die volle Fassung (zwei Drittel der Hoehe), darunter links die halbe, rechts daneben
// die viertel Fassung. Der Zeichner nimmt je Flaeche die passende, sonst flimmert die Zeichnung in der Ferne.
// Dasselbe Mesh fest in die Strecke einbauen (Baeume, Huetchen): vor finalize() aufrufen
bool addMesh(int id, float wx, float wy, float wz, float yaw, float scale, float maxDist = 0.0f);
//! Innenraeume (Hoehlen): Feste Flaechen, die zwischen (true) und (false) entstehen, gehoeren zum Innenraum.
void setBuildInterior(bool on);
//! Texturplatz fluessig machen. kind: 0 = aus, 1 = offenes Wasser, 2 = Lava, 3 = flaches Wasser mit Lichtnetz.
//! deep/light = Grund- und helle Farbe, tile = Weltgroesse des feinen Musters, speed = Tempo der Wellen.
void setTexLiquid(int slot, int kind, uint16_t deep, uint16_t light, float tile, float speed, float wave, float clear);
//! Belag eines Texturplatzes (nur Android/Linux, nach dem Laden der Textur): feine Fassung mit Koernung und Normal Map.
//! kind: asphalt, grass, sand, wood, tiles, stone, snow, fabric, plain, none. relief = Staerke der Normal Map (1 = normal),
//! gloss = Politur 0..31, wet = Anteil nasser Stellen 0..1
void setTexSurface(int slot, const char* kind, float relief, int gloss, float wet);
//! Effekte (nur Android/Linux), Summe aus 1 = Belaege, 2 = Umgebungsverdeckung, 4 = Spiegelungen, 8 = Klarlack
void setEffects(int mask);
#ifndef ESP_PLATFORM
// ---- Himmel, Licht und Wetter (LuaRenderer3DAtmo.h) ----
//! Was gerade fuer ein Licht herrscht. Rechnet das Spiel aus (render/atmosphere.lua) und schickt es ueber r3d.atmo.
struct AtmoParams {
    int   level = 2;                        // 1 = einfach, 2 = voll
    float zenith[3] = {}, horizon[3] = {}, glow[3] = {};     // Himmel oben, am Horizont, rund um die Sonne
    float light[3] = { 1, 1, 1 };           // Tageslicht auf der Strecke, 1 = Farben wie gemalt
    float land[3] = { 1, 1, 1 };            // dasselbe fuer die Landschaft im Panorama
    float haze[3] = {};                     // Dunst: Farbe, Beginn, Reichweite, hoechste Deckung 0..1
    float hazeStart = 30.0f, hazeLen = 200.0f, hazeMax = 0.0f;
    float cloud = 0.0f;                     // Anteil bedeckten Himmels 0..1
    float cloudLit[3] = { 1, 1, 1 }, cloudDark[3] = { 0.6f, 0.6f, 0.7f };
    float driftX = 0.0f, driftZ = 0.0f;     // Weg der Wolken, in Kacheln der Wolkenkarte
    float shadow = 0.0f;                    // Staerke der Wolkenschatten auf dem Boden 0..1
    float discAz = 0.0f, discEl = 0.5f, discSize = 0.05f, discCol[3] = { 1, 1, 1 };   // Sonne oder Mond
    float discHalo = 0.0f;                  // Lichthof
    float cover = 9.0f;                     // zweite Scheibe davor, Versatz in Halbmessern; ab 2 ist sie weg
    float corona = 0.0f;                    // Strahlenkranz der Finsternis 0..1; > 0: die zweite Scheibe ist dunkel
    float flare = 0.0f;                     // Blendenflecke beim Blick in die Sonne 0..1
    float stars = 0.0f, rainbow = 0.0f;
    float lamps = 0.0f;                     // wie stark Lampen wirken 0..1
    float windows = 0.0f;                   // wie hell die Fenster leuchten 0..1 (addPane)
    float wet = -1.0f;                      // Naesse des Bodens 0..1, unter 0 = wie von der Strecke vorgegeben
    float rain = 0.0f, snow = 0.0f;
};
void setAtmo(const AtmoParams& p);
void clearAtmo();
//! Gerechneter Himmel ueber der Landschaft des Panoramas, nach setSkyPanorama aufrufen
void setSkyDome(const DecodedPng* png, const char* skyline);
//! Lampe fuer das naechste render(). kind: 1 Scheinwerfer, 2 Ruecklicht, 3 Laterne, 4 Turbo, 5 bis 10 Hoehlenlicht (tuerkis, blau, violett, rosa, gruen, Feuer). spread 0 = leuchtet rundum
void pushLamp(int kind, float x, float y, float z, float dx, float dy, float dz, float range, float spread, float power);
//! Leuchtpunkt mit weichem Hof. late = erst nach den gemalten Bildern (Lampen am Kart)
void pushFlare(float x, float y, float z, float radius, uint16_t col, float power, bool late);
//! Leuchtendes Fenster an einer senkrechten Wand, bleibt bis clear() stehen. (nx, nz) = zeigt nach aussen, hw/hh = halbe Groesse.
//! look: 0 glatt, 1 mit Fensterkreuz, 2 mit Katze auf dem Fensterbrett, 3 Fernseher
void addPane(float x, float y, float z, float nx, float nz, float hw, float hh, uint16_t col, int look);
//! Nach allen gemalten Bildern: Lampen der Karts, Regen, Schnee
void atmoFront(uint16_t* fb, int w, int h);
#endif

//! Mesh aus dem Fach der 3D-Karts bekommt Klarlack
void setMeshCoat(int id, bool on);
#ifndef ESP_PLATFORM
//! Material je Flaeche eines Karts, Nummern siehe LuaRenderer3DGpuKartLook.h. Wirkt nur, wenn die Grafikeinheit zeichnet
void setMeshMaterials(int id, const uint8_t* mats, int n);
//! Aussehen des Karts, dessen Teile jetzt aufgestellt werden (slot 1..16, 0 = ohne Materialien):
//! Staub, Schlamm, Naesse, Bremslicht | Farbe des Staubs, Lampen an | Farbe des Schlamms, Versatz des Musters
void setKartLook(int slot, const float* v);
#endif
//! Edelstein: durchsichtig, solange der Effekt an ist (setEffects, Bit 16)
void setMeshGlass(int id, bool on);
//! true = fein (nur Android/Linux), false = einfaches Muster in der 32x32-Textur
void setLiquidFine(bool on);
//! Waagerechte Flaechen eines Meshes bekommen diese Textur (gedacht fuer Wasser und Lava)
void setMeshTex(int id, int slot);
//! Was render() zeichnet: 0 = nur draussen, 1 = beides (Vorgabe), 2 = nur Innenraum. Bewegliche Meshes immer.
void setViewGroup(int group);

// Tor zwischen Aussenwelt und Innenraum fuer das naechste Bild. p = 13 Werte (siehe r3d.portal), nullptr = keins
void setPortal(const float* p, int nearGroup, bool kartFar);

struct TrackSeg3D {
    float wx, wy, wz, rx, rz, tx, ty, tz, hw;
};
void setTrackSpline(const TrackSeg3D* segs, int count, float segLen);
void clearTrackSpline();
bool evalTrackSpline(float zPos, float laneX,
                     float& outX, float& outY, float& outZ,
                     float& outTx, float& outTy, float& outTz,
                     float& outRx, float& outRz, int& outSegIdx1);

void render(uint16_t* fb, int w, int h,
            float camX, float camY, float camZ,
            float yaw, float pitch, float fov, uint16_t bgCol);

#ifndef ESP_PLATFORM
//! Fuer das naechste render(): Diese Flaeche (Anteile 0..1) verdeckt gleich ein Fenster, dort wird nichts gezeichnet
void setCover(float x0, float y0, float x1, float y1);
//! Nur die gerade gestellten Meshes in ein eigenes Bild zeichnen, ohne Strecke, Himmel, Nebel und Bilder (Kart in der
//! Garage, Siegertreppe). Wo nichts steht, bleibt bgCol.
void renderMeshes(uint16_t* fb, int w, int h,
                  float camX, float camY, float camZ,
                  float yaw, float pitch, float fov, uint16_t bgCol);
#endif

bool project(float wx, float wy, float wz,
             float& outSx, float& outSy, float& outVz, float& outScale);

bool projectVisible(float wx, float wy, float wz,
                    float& outSx, float& outSy, float& outVz, float& outScale,
                    float zBias = 0.8f);

bool drawSpritePng(uint16_t* fb, int w, int h, const DecodedPng& png,
                   float wx, float wy, float wz, float worldH,
                   float shearPx, bool flipX,
                   float& outSx, float& outSy, float& outScale,
                   float rotDeg = 0.0f, float wide = 1.0f);

struct PerfBreakdown {
    uint32_t total3dUs;
    uint32_t phase1Us;
    uint32_t rasterUs;
    uint32_t fbCopyUs;
    uint32_t waitCore0Us;
    uint32_t spriteUs;
    uint32_t spriteCalls;
    uint32_t ovUs;
    int      resMode;
    int      sramOk;
    int      fbInternal;
    int      dmaOk;
};

// Unified SRAM-Band + Ping-Pong AXI-GDMA Pipeline (0 PSRAM-Zeichenkosten fuer Props/HUD)
bool beginUnifiedFrame(uint16_t* fb, int w, int h,
                       float camX, float camY, float camZ,
                       float yaw, float pitch, float fov, uint16_t bgCol);
//! Bild nur aus Overlay-Befehlen (Menues), ohne 3D-Szene. Danach wie bei beginUnifiedFrame: push* und
//! flushUnifiedFrame. Beide Kerne zeichnen dann streifenweise im SRAM statt direkt im langsamen PSRAM.
bool beginOverlayFrame(uint16_t* fb, int w, int h, uint16_t bgCol);
bool isUnifiedActive();
void cancelUnifiedFrame();
bool flushUnifiedFrame(bool& outAllDma);

// Pipelining (umschaltbar): Kern 0 rastert Bild N, waehrend Kern 1 Bild N+1 aufnimmt.
// Ablauf je Takt im Pipeline-Betrieb:
//   beginUnifiedFrame ... push*/queue* ...      (Aufnahme Bild N+1 in den freien Puffersatz)
//   finishPipeline(allDma)                      (Bild N fertigstellen, Kern 1 hilft mit)
//   <Anzeige von Bild N darf jetzt starten, Ziel-Framebuffer von N+1 muss frei sein>
//   kickUnifiedFrame()                          (Bild N+1 an Kern 0 uebergeben, kehrt sofort zurueck)
// setPipelineEnabled legt beim ersten Einschalten den zweiten Puffersatz (~1,2 MB PSRAM) an
// und liefert false, wenn dafuer kein Speicher frei ist.
bool setPipelineEnabled(bool on);
bool pipelineEnabled();
bool pipelineInFlight();
bool kickUnifiedFrame();
bool finishPipeline(bool& outAllDma);
// Wartet ein laufendes Pipeline-Bild ab (vor Freigabe von Bildern/Assets, Flash-Zugriffen usw.).
void waitIdle();

bool queueSpritePng(const DecodedPng& png,
                    float wx, float wy, float wz, float worldH,
                    float shearPx, bool flipX,
                    float& outSx, float& outSy, float& outScale,
                    float rotDeg = 0.0f, float wide = 1.0f);

void pushOverlayRect(int x, int y, int w, int h, uint16_t col);
void pushOverlayRectAlpha(int x, int y, int w, int h, uint16_t col, uint8_t alpha);
void pushOverlayMask(const uint8_t* a, int x, int y, int w, int h, uint16_t col, uint8_t alpha);
void pushOverlayCircle(int cx, int cy, int r, uint16_t col);
void pushOverlayLine(int x0, int y0, int x1, int y1, uint16_t col);
#ifndef ESP_PLATFORM
//! Weiche Zusaetze, nach render() ins fertige Bild gezeichnet, vom Z-Puffer verdeckt (LuaRenderer3DSoft.h).
//! Decal: Viereck in der Welt (xyz je Ecke, eben, rundherum). Spark: Strich von a (Kopf) nach b, hinten spitz.
//! Glow: runder Fleck, add = leuchtet, sonst Rauch.
void drawDecal(const float p[12], uint16_t col, uint8_t alpha);
void drawSpark(float ax, float ay, float az, float bx, float by, float bz, float width, uint16_t col, uint8_t alpha);
#ifdef R3D_GPU
void setMeshFur(int id, float length, bool face, const uint16_t* cols, int colCnt);
void setMeshSway(int id, float force);
void setTexGround(int slot, int code);
int  groundAt(float x, float y, float z, float& waterY);
void setSway(int level, float high);
void burstMotes(R3dGpu::Burst b);      // Partikel ausstossen, Farben bekommen das Licht der Stelle
#endif
void drawGlow(float x, float y, float z, float radius, uint16_t col, uint8_t alpha, bool add);
#endif
void pushOverlayText(int x, int y, const char* str, uint16_t col, int scale, bool micro);
void pushOverlaySpritePng(const DecodedPng* png, int x, int y, int sw, int sh,
                          int y0, int y1, int step, float shearPx, bool flipX, bool centered3d);
void pushOverlaySprite8(const uint8_t* pixels, const uint16_t* palette, int srcW, int srcH,
                        int x, int y, int sw, int sh, int y0, int y1, int step,
                        float shearPx, bool flipX, bool centered3d);
void pushOverlayRgb565A(const uint8_t* data, int srcW, int srcH,
                        int x, int y, int sw, int sh, int y0, int y1, int step,
                        float shearPx, bool flipX, bool centered3d);

#ifdef R3D_GPU
// ---- Grafikeinheit (LuaRenderer3DGpu.h) ----
//! true: Die Grafikeinheit fuellt das Bild, wo sie alles kann, was es zeigt. Vorgabe ist der Prozessor.
void setGpu(bool on);
bool gpuWanted();
//! Platz des naechsten Bildes: Groesse des Ganzen, Ecke und Nummer des Fensters darin
void gpuTarget(int w, int h, int x, int y, int cell);
void gpuKick(int passes);                     // siehe R3dGpu::kick
//! Wie renderMeshes, aber auf der Grafikeinheit und gleich an seinen Platz im Bild (x, y, dw, dh in Bildpunkten des Fensters).
//! false: geht hier nicht, die Meshes stehen dann noch fuer renderMeshes bereit
bool gpuMeshes(int w, int h, float camX, float camY, float camZ, float yaw, float pitch, float fov,
               float x, float y, float dw, float dh, bool smooth);
void setGpuTimes(const R3dGpu::Times& t);
//! Letztes Bild: leer = Grafikeinheit, sonst der Grund fuer den Prozessor
const char* gpuState();
//! Auftrag, Warten, Zurueckholen, reine Rechenzeit der Grafikeinheit in Mikrosekunden
void gpuTimes(uint32_t out[4]);
//! Nach jeder Aenderung am Inhalt eines Bildes und vor dem Freigeben rufen
void imageChanged(const DecodedPng* png);
#else
inline void imageChanged(const DecodedPng*) {}
#endif

void getStats(int& outQuads, int& outDrawnTris);
uint32_t getLastRenderUs();
void getPerfBreakdown(PerfBreakdown& out);

} // namespace LuaRenderer3D
