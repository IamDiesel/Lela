// Host-Test: Pipelining-Pfad der LuaRenderer3D-Engine gegen den synchronen Pfad.
//
// Bauen und starten (Linux/WSL, aus dem Repo-Wurzelverzeichnis):
//   g++ -O2 -std=c++17 -DR3D_P1_MIN_PARALLEL_QUADS=1000000 \
//       -Isrc/gui/game -ILelaKartHost/third_party \
//       tools/tests/r3d_pipeline_test.cpp src/gui/game/LuaRenderer3D.cpp -lpthread -o /tmp/r3d_pipeline_test
//   /tmp/r3d_pipeline_test        -> "ERGEBNIS: alle Bilder identisch", Rueckgabewert 0
// R3D_P1_MIN_PARALLEL_QUADS hoch: Phase 1 projiziert dann auf einem Kern, sonst haengt die
// Dreiecksreihenfolge (und damit einzelne Pixel bei gleicher Tiefe) vom Wettlauf der Kerne ab.
// Rendert dieselbe Bildfolge (Szene, Himmel, Props, 3D-Sprites, HUD-Overlays) einmal
// synchron (begin -> flush) und einmal im Pipeline-Takt (begin -> finish(N-1) -> kick(N))
// und vergleicht die Framebuffer bitgenau. Zusaetzlich wird jede Bildfolge mit einem
// mittendrin abgeschalteten/zugeschalteten Pipelining und einem Aufloesungswechsel gefahren.
#include "LuaRenderer3D.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

using namespace LuaRenderer3D;

static DecodedPng makePng(int w, int h, uint32_t seed, bool withAlpha) {
    DecodedPng p;
    p.w = (uint16_t)w; p.h = (uint16_t)h;
    p.rgb = (uint16_t*)malloc((size_t)w * h * 2);
    p.alpha = withAlpha ? (uint8_t*)malloc((size_t)w * h) : nullptr;
    p.rowX0 = (uint16_t*)malloc((size_t)h * 4);
    p.rowX1 = p.rowX0 + h;
    p.cropY0 = 0; p.cropY1 = (uint16_t)h;
    for (int y = 0; y < h; y++) {
        int x0 = w, x1 = 0;
        for (int x = 0; x < w; x++) {
            uint32_t v = (uint32_t)(x * 2654435761u) ^ (uint32_t)(y * 40503u) ^ seed;
            p.rgb[y * w + x] = (uint16_t)(v ^ (v >> 13));
            if (withAlpha) {
                const int dx = x - w / 2, dy = y - h / 2;
                const uint8_t a = (dx * dx + dy * dy < (w * w) / 5) ? 255 : ((x + y) % 7 == 0 ? 120 : 0);
                p.alpha[y * w + x] = a;
                if (a > 16) { if (x < x0) x0 = x; x1 = x + 1; }
            }
        }
        p.rowX0[y] = (uint16_t)(withAlpha ? x0 : 0);
        p.rowX1[y] = (uint16_t)(withAlpha ? x1 : w);
    }
    return p;
}

static DecodedPng g_pano, g_prop, g_spr, g_hud;

static void buildScene() {
    clear();
    genTex(1, "asphalt", 0x4208, 0x6B4D);
    genTex(2, "lawn", 0x2C45, 0x3D07);
    genTex(3, "wood", 0x9A66, 0x7144);
    genTex(4, "sand", 0xD5B0, 0xB48C);
    // Boden aus Kacheln
    for (int gz = -10; gz < 30; gz++) {
        for (int gx = -8; gx < 8; gx++) {
            const float x0 = gx * 4.0f, z0 = gz * 4.0f;
            const float x[4] = { x0, x0 + 4, x0 + 4, x0 };
            const float y[4] = { 0, 0, 0, 0 };
            const float z[4] = { z0, z0, z0 + 4, z0 + 4 };
            addQuadTex(x, y, z, 0xFFFF, 0, 0, (uint8_t)(((gx + gz) & 1) ? 1 : 2), 1.0f, 1.0f);
        }
    }
    // Kisten und Waende
    for (int i = 0; i < 70; i++) {
        const float bx = (float)((i * 37) % 56 - 28);
        const float bz = (float)((i * 53) % 110 - 20);
        const float h  = 1.0f + (float)(i % 5);
        addBoxTex(bx, 0, bz, bx + 2.0f, h, bz + 2.5f, 0xF800, 0x07E0, 0x001F, 0x8410, 0, 0x3F, 0,
                  (uint8_t)(i % 3 ? 3 : 0), (uint8_t)(i % 2 ? 4 : 0), 1.0f);
    }
    for (int i = 0; i < 40; i++) {
        addProp(&g_prop, (float)((i * 29) % 50 - 25), 0.0f, (float)((i * 17) % 100), 3.0f, 0.0f, (i & 1) != 0);
    }
    finalize();
    setSkyPanorama(&g_pano, 0x5D1F, 0x2945, 0.05f);
}

static void camFor(int k, float& cx, float& cy, float& cz, float& yaw, float& pitch) {
    cx = sinf(k * 0.07f) * 6.0f;
    cy = 2.2f + 0.4f * sinf(k * 0.11f);
    cz = -5.0f + k * 0.9f;
    yaw = 0.25f * sinf(k * 0.05f);
    pitch = -0.12f + 0.05f * cosf(k * 0.09f);
}

// Nimmt Bild k auf (3D + Sprites + HUD). Liefert false, wenn begin scheiterte.
static bool recordFrame(int k, uint16_t* fb, int w, int h) {
    float cx, cy, cz, yaw, pitch;
    camFor(k, cx, cy, cz, yaw, pitch);
    const float fov = 280.0f * ((float)w / 640.0f);
    if (!beginUnifiedFrame(fb, w, h, cx, cy, cz, yaw, pitch, fov, 0x1082)) return false;
    float sx, sy, sc;
    for (int i = 0; i < 8; i++) {
        queueSpritePng(g_spr, cx + (i - 4) * 1.5f, 0.0f, cz + 6.0f + i * 3.0f, 1.2f, (i - 4) * 2.0f, (i & 1) != 0, sx, sy, sc);
    }
    pushOverlayRect(10, 10, 200, 24, 0x0000);
    pushOverlayRectAlpha(20 + k % 40, 40, 180, 60, 0xFFE0, 120);
    pushOverlayCircle(w - 60, 60, 30 + k % 5, 0xF81F);
    pushOverlayLine(0, h - 1, w - 1, k % h, 0x07FF);
    char txt[64];
    snprintf(txt, sizeof txt, "FRAME %d LAP 1/3", k);
    pushOverlayText(14, 14, txt, 0xFFFF, 2, false);
    pushOverlayText(14, h - 20, "MICRO TEXT", 0xFFFF, 1, true);
    pushOverlaySpritePng(&g_hud, w - 140, h - 140, 128, 128, 0, 128, 1, 0.0f, false, false);
    return true;
}

struct Res { int mode, w, h; };

static int runSequence(const Res* seq, int frames, bool pipe, std::vector<std::vector<uint16_t>>& out,
                       int pipeOffAt, int pipeOnAt) {
    const size_t maxPix = 1280 * 664;
    std::vector<uint16_t> fb[2] = { std::vector<uint16_t>(maxPix + 64), std::vector<uint16_t>(maxPix + 64) };
    out.assign(frames, std::vector<uint16_t>());
    buildScene();
    setPipelineEnabled(pipe);
    int pendIdx = -1, pendW = 0, pendH = 0;   // Bild in Arbeit (Pipeline)
    int drawn = 0;
    for (int k = 0; k < frames; k++) {
        if (k == pipeOffAt) setPipelineEnabled(false);
        if (k == pipeOnAt)  setPipelineEnabled(true);
        const Res& r = seq[k];
        setResolutionMode(r.mode);
        uint16_t* cur = fb[k & 1].data();
        if (!recordFrame(k, cur, r.w, r.h)) { printf("begin fehlgeschlagen k=%d\n", k); return -1; }
        bool allDma = false;
        if (pipelineEnabled()) {
            if (finishPipeline(allDma) && pendIdx >= 0) {
                out[pendIdx].assign(fb[pendIdx & 1].data(), fb[pendIdx & 1].data() + (size_t)pendW * pendH);
                drawn++;
            }
            pendIdx = -1;
            if (kickUnifiedFrame()) { pendIdx = k; pendW = r.w; pendH = r.h; }
            else { printf("kick fehlgeschlagen k=%d\n", k); return -1; }
        } else {
            bool prevDma = false;
            if (finishPipeline(prevDma) && pendIdx >= 0) { // Pipelining abgeschaltet: Restbild abholen
                out[pendIdx].assign(fb[pendIdx & 1].data(), fb[pendIdx & 1].data() + (size_t)pendW * pendH);
                drawn++; pendIdx = -1;
            }
            flushUnifiedFrame(allDma);
            out[k].assign(cur, cur + (size_t)r.w * r.h);
            drawn++;
        }
    }
    bool allDma = false;
    if (finishPipeline(allDma) && pendIdx >= 0) {
        out[pendIdx].assign(fb[pendIdx & 1].data(), fb[pendIdx & 1].data() + (size_t)pendW * pendH);
        drawn++;
    }
    return drawn;
}

int main() {
    g_pano = makePng(256, 64, 0x1234, false);
    g_prop = makePng(32, 48, 0x55aa, true);
    g_spr  = makePng(24, 24, 0x9999, true);
    g_hud  = makePng(128, 128, 0x7777, true);

    const int N = 90;
    std::vector<Res> seq(N);
    for (int k = 0; k < N; k++) {
        if (k < 30)      seq[k] = { 5, 960, 496 };
        else if (k < 50) seq[k] = { 6, 1280, 664 };
        else if (k < 70) seq[k] = { 7, 1280, 664 };
        else             seq[k] = { 3, 640, 332 };
    }
    std::vector<std::vector<uint16_t>> ref, pip, mix;
    const int nRef = runSequence(seq.data(), N, false, ref, -1, -1);
    const int nPip = runSequence(seq.data(), N, true, pip, -1, -1);
    const int nMix = runSequence(seq.data(), N, true, mix, 40, 55);
    std::vector<std::vector<uint16_t>> ref2;
    runSequence(seq.data(), N, false, ref2, -1, -1);
    int selfDiff = 0;
    for (int k = 0; k < N; k++) selfDiff += (ref2[k] != ref[k]);
    printf("sync gegen sync (Determinismus): %d Bilder abweichend\n", selfDiff);
    printf("Bilder: sync=%d pipe=%d mix=%d\n", nRef, nPip, nMix);
    int bad = 0;
    for (int k = 0; k < N; k++) {
        const bool okP = (pip[k] == ref[k]);
        const bool okM = (mix[k] == ref[k]);
        if (!okP || !okM || ref[k].empty()) {
            size_t diffP = 0;
            for (size_t i = 0; i < ref[k].size() && i < pip[k].size(); i++) diffP += (ref[k][i] != pip[k][i]);
            printf("k=%d abweichend: pipe=%s (%zu px) mix=%s size=%zu/%zu\n", k, okP ? "ok" : "FEHLER", diffP,
                   okM ? "ok" : "FEHLER", ref[k].size(), pip[k].size());
            bad++;
        }
    }
    // Plausibilitaet: Bilder enthalten wirklich Inhalt und unterscheiden sich
    size_t distinct = 0;
    for (int k = 1; k < N; k++) distinct += (ref[k] != ref[k - 1]);
    printf("verschiedene Folgebilder: %zu/%d\n", distinct, N - 1);
    release();
    printf(bad == 0 ? "ERGEBNIS: alle Bilder identisch\n" : "ERGEBNIS: %d Bilder abweichend\n", bad);
    return bad == 0 ? 0 : 1;
}
