// Lola-Kart 3D · Grafikeinheit: Aufrufe fuer Partikel, bewegtes Gras und Fell (eingebunden von LuaRenderer3DGpu.h)
#pragma once

struct View {
    float cam[3], right[3], up[3], fwd[3];
    float fov;                                // Brennweite in Bildpunkten
};
enum MoteKind { MOTE_CONFETTI, MOTE_FEATHER, MOTE_FUR, MOTE_LEAF, MOTE_SNOW, MOTE_SAND, MOTE_DUST, MOTE_DROP, MOTE_BLADE, MOTE_KINDS };
struct Burst {
    int      kind, count;
    float    pos[3], box[3];                  // Mitte und halbe Groesse der Stelle, an der sie entstehen
    float    vel[3], spread;                  // gemeinsame Geschwindigkeit und Streuung in m/s
    float    floorY, size, life;              // Boden, halbe Groesse in Metern, Sekunden
    uint16_t col[4];
    int      cols;
    uint8_t  alpha;
};
void motesReset(int cap);                     // alles weg, Platz fuer so viele
void motesStep(float dt, const float wind[3]);
void motesBurst(const Burst& b);
void motesDraw(float nearest, float farthest);
int  motesAlive();

// Fell und Gras schreiben in die Szene auch das zweite Bildziel (Material: glatt, geneigt, Platz), falls es eines gibt.
#define LIFE_MAT "#define LIFE_MAT vec4(0.0, 0.5, 0.5, 0.0)\n"

// ----- Fell auf den Teilen der 3D-Figuren -----

struct FurVert { float x, y, z, u, v; int8_t n[4]; uint8_t col[4]; };      // u < 0 = einfarbig; n[3] = Laenge, 127 = voll
struct FurInst {
    int   id;
    float m[9], at[3];                        // Lage samt Groesse
    float shade;                              // Kraft der Schatten wie bei den Flaechen darunter
    bool  paintShade;                         // gilt auch fuer gemalte Flaechen
    const DecodedPng* paint;
};
void furSet(bool on);
bool furOn();
void furDefine(int id, std::vector<FurVert>&& tris, float length);      // je drei Ecken ein Dreieck
void furClear();
bool furHas(int id);
void furPush(const FurInst& i);
void furLight(const float sun[3]);

// ----- Gras -----

static constexpr float GRASS_CELL = 8.0f;
struct GrassTuft { float at[3]; uint8_t rnd[4], col[4]; };
void grassSet(bool on, float high, float farDist);
bool grassOn();
void grassBrush(const float at[3], float force);      // drueckt das Gras beiseite; nullptr = alle weg
void grassClear();
bool grassWanted(int& cx, int& cz);
void grassPut(int cx, int cz, const GrassTuft* t, int n);
float lifeClock();                                    // Uhr der Partikel, steht in der Pause still
