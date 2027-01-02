#pragma once
// Himmel, Licht und Wetter des 3D-Renderers fuer Android und Linux. Auf dem Tab5 ist nichts davon enthalten.
//
// Nur von LuaRenderer3D.cpp einzubinden, nach LuaRenderer3DFx.h: nutzt dessen Rauschen, Bildpuffer und Arbeitsverteilung.
// Was gerade fuer ein Licht herrscht, rechnet das Spiel aus (core/weather.lua, render/atmosphere.lua); hier wird nur gemalt.
//
//   Himmelskuppel  Verlauf, Wolken und Regenbogen werden zeilenweise nebenher in ein Bild gerechnet, je Bild nur ein paar
//                  Zeilen. Die Landschaft am Horizont kommt aus dem Panorama der Strecke. Sonne, Mond und Sterne malt der
//                  Himmelsdurchgang dazu, dadurch bleiben sie scharf.
//   Tageslicht     Je Bildpunkt drei Griffe in kleine Tabellen (Rot, Gruen, Blau) statt einer Rechnung, dazu Dunst nach
//                  Tiefe. Vier Rundungen im Muster 2 x 2 verhindern Stufen in dunklen Farben.
//   Lampen         Lichtkegel in halber Aufloesung und nur in dem Rechteck, das eine Lampe ueberhaupt erreicht.
//   Niederschlag   Einige hundert Tropfen in einem Kasten, der mit der Kamera wandert.

// ===== Zustand =====

// Alle Werte: AtmoParams in LuaRenderer3D.h
struct Atmo : AtmoParams { bool on = false; };
static Atmo s_atmo;

static inline bool atmoOn() { return s_atmo.on && !s_onlyMeshes; }
static inline uint32_t rgba8(float r, float g, float b, float a) {
    const auto q = [](float v) { return (uint32_t)(clampRangeF(v, 0.0f, 1.0f) * 255.0f + 0.5f); };
    return q(r) | (q(g) << 8) | (q(b) << 16) | (q(a) << 24);
}
// Mischung zweier Farben mit je 8 Bit, f = 0..256
static inline uint32_t mix8888(uint32_t a, uint32_t b, uint32_t f) {
    const uint32_t lo = (((a & 0xFF00FFu) * (256u - f) + (b & 0xFF00FFu) * f) >> 8) & 0xFF00FFu;
    const uint32_t hi = (((a >> 8) & 0xFF00FFu) * (256u - f) + ((b >> 8) & 0xFF00FFu) * f) & 0xFF00FF00u;
    return lo | hi;
}

// ===== Wolkenkarte =====
// Kachelbares Rauschen, gleichmaessig verteilt: Liegt die Schwelle bei 0,7, sind 30 % der Karte Wolke.

static constexpr int CMAP = 256, CMAP_MIPS = 4;
static uint8_t* s_cloudMap[CMAP_MIPS] = {};

static void cloudMapEnsure() {
    if (s_cloudMap[0]) return;
    std::vector<float> v((size_t)CMAP * CMAP);
    for (int y = 0; y < CMAP; y++)
        for (int x = 0; x < CMAP; x++) v[y * CMAP + x] = tileFbm((float)x / CMAP, (float)y / CMAP, 4, 5, 501u);
    std::vector<int> hist(4096, 0);
    for (float f : v) hist[(int)clampRangeF(f * 4095.0f, 0.0f, 4095.0f)]++;
    for (int i = 1; i < 4096; i++) hist[i] += hist[i - 1];
    for (int m = 0; m < CMAP_MIPS; m++) {
        const int n = CMAP >> m;
        s_cloudMap[m] = (uint8_t*)malloc((size_t)n * n);
        if (!s_cloudMap[m]) return;
        for (int i = 0; i < n * n; i++) {
            if (m == 0) { s_cloudMap[0][i] = (uint8_t)((int64_t)hist[(int)clampRangeF(v[i] * 4095.0f, 0.0f, 4095.0f)] * 255 / (CMAP * CMAP)); continue; }
            const uint8_t* s = s_cloudMap[m - 1] + (i / n) * 2 * (n * 2) + (i % n) * 2;
            s_cloudMap[m][i] = (uint8_t)((s[0] + s[1] + s[n * 2] + s[n * 2 + 1] + 2) >> 2);
        }
    }
}

// u, v in Kacheln (nicht unter -64), Rueckgabe 0..1
static inline float cloudAt(float u, float v, int mip) {
    const int n = CMAP >> mip;
    const float x = (u + 64.0f) * (float)n, y = (v + 64.0f) * (float)n;
    const int xi = (int)x, yi = (int)y, m = n - 1;
    const float fx = x - (float)xi, fy = y - (float)yi;
    const uint8_t* a = s_cloudMap[mip] + (yi & m) * n;
    const uint8_t* b = s_cloudMap[mip] + ((yi + 1) & m) * n;
    const float p = (float)a[xi & m] + (float)(a[(xi + 1) & m] - a[xi & m]) * fx, q = (float)b[xi & m] + (float)(b[(xi + 1) & m] - b[xi & m]) * fx;
    return (p + (q - p) * fy) * (1.0f / 255.0f);
}

static constexpr float CLOUD_SHADOW_TILE = 520.0f;    // Weltgroesse der Wolkenkarte am Boden

// Wolkenschatten an einer Weltposition, 0..1. Billig genug fuer jedes Zeilenstueck eines Belags.
static inline float cloudShadowAt(float wx, float wz) {
    const float n = cloudAt(wx * (1.0f / CLOUD_SHADOW_TILE) + s_atmo.driftX * 1.5f, wz * (1.0f / CLOUD_SHADOW_TILE) + s_atmo.driftZ * 1.5f, 1);
    return clampRangeF((n - (1.0f - s_atmo.cloud)) * 5.0f, 0.0f, 1.0f) * s_atmo.shadow;
}

// ===== Himmelskuppel =====

static constexpr int   DOME_W = 2048, DOME_H = 384, LAND_H = 192;       // untere Haelfte: Bereich des gemalten Panoramas
static constexpr int   DOME_HORIZON = DOME_H - LAND_H / 6;
static constexpr float DOME_ROW_TAN = 1.0f / 390.0f;                    // Tangens der Hoehe je Zeile, etwa
struct Dome {
    bool on = false, ready = false;
    std::vector<uint32_t> land;             // Landschaft, Deckkraft im obersten Byte
    // Drei Bilder: das vorige, das neueste und das im Bau. Zwischen den ersten beiden wird weich uebergeblendet,
    // so ziehen die Wolken stetig, obwohl ein neues Bild nur etwa jede Sekunde fertig wird.
    std::vector<uint32_t> px[3];            // Farbe und Wolkendichte (oberstes Byte)
    std::vector<uint16_t> px565[3];         // dasselbe fuer Spiegelungen, Lack und Wasser
    DecodedPng png[3];
    int  front = 0, last = 0, row = 0;
    uint32_t gen[3] = {};                   // zaehlt, wie oft ein Bild neu begonnen wurde, und seine fertigen Zeilen
    int  rows[3] = {};
    inline int build() const { return front == last ? (front + 1) % 3 : 3 - front - last; }
    inline uint32_t blend() const { return front == last ? 256u : (uint32_t)(row * 256 / DOME_H); }     // Anteil des neuesten Bildes
    Atmo p;                                 // Zustand, mit dem der laufende Umbau begonnen hat
    float sinA[DOME_W], cosA[DOME_W], near[DOME_W], bow[DOME_W];
};
static Dome s_dome;

static void domeBuildRow(int y) {
    const Atmo& A = s_dome.p;
    uint32_t* out = s_dome.px[s_dome.build()].data() + (size_t)y * DOME_W;
    uint16_t* o16 = s_dome.px565[s_dome.build()].data() + (size_t)y * DOME_W;
    const uint32_t* land = y >= DOME_H - LAND_H ? s_dome.land.data() + (size_t)(y - (DOME_H - LAND_H)) * DOME_W : nullptr;
    const float te = fmaxf((float)(DOME_HORIZON - y) * DOME_ROW_TAN, 0.0f);          // Tangens der Hoehe
    const float g = 1.0f - expf(-te * 3.6f), dist = 1.0f / (te + 0.11f), scale = dist * 0.19f;
    float base[3];
    for (int k = 0; k < 3; k++) base[k] = A.horizon[k] + (A.zenith[k] - A.horizon[k]) * g;
    const float dEl = te - tanf(clampRangeF(A.discEl, -0.3f, 1.2f)), sunny = 0.22f + 0.78f * A.discHalo * A.discHalo,      // mittags bleibt der Himmel auch neben der Sonne blau
                rowGlow = (expf(-dEl * dEl * 9.0f) * 0.55f + expf(-te * 9.0f) * 0.45f) * fminf(sunny, 1.0f);
    const float th = 1.0f - A.cloud, fade = smooth01(0.01f, 0.14f, te);
    const int   mip = scale > 0.75f ? 3 : (scale > 0.42f ? 2 : (scale > 0.2f ? 1 : 0));
    const float lx = sinf(A.discAz) * 0.030f, lz = cosf(A.discAz) * 0.030f;
    const bool  fine = A.level >= 2;
    const float puff = 0.10f + 0.07f * smooth01(0.6f, 0.95f, A.cloud);   // Quellwolken haben klare Raender, eine Regendecke nicht
    const float veilFade = smooth01(0.10f, 0.45f, te) * 0.42f * (1.0f - smooth01(0.6f, 0.9f, A.cloud));
    const float mist = 0.10f + 0.42f * A.hazeMax;                        // Landschaft verschwimmt zum Horizont
    static const uint8_t BAYER[4][4] = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } };
    for (int x = 0; x < DOME_W; x++) {
        const uint32_t l = land ? land[x] : 0;
        const float la = (float)(l >> 24) * (1.0f / 255.0f);
        float c[3], dens = 0.0f;
        const float gl = s_dome.near[x] * rowGlow;
        for (int k = 0; k < 3; k++) c[k] = base[k] + (A.glow[k] - base[k]) * clampRangeF(gl, 0.0f, 1.0f);
        if (la < 0.99f) {
            if (A.rainbow > 0.0f && s_dome.bow[x] < 0.75f) {             // Bogen gegenueber der Sonne
                const float r = sqrtf(s_dome.bow[x] * s_dome.bow[x] + (te + 0.12f) * (te + 0.12f)), q = (r - 0.50f) * (1.0f / 0.085f);
                if (q > 0.0f && q < 1.0f) {
                    const float s = sinf(q * 3.14159265f) * A.rainbow * 0.55f;
                    c[0] += s * smooth01(0.45f, 0.9f, q); c[1] += s * (1.0f - fabsf(q - 0.5f) * 2.4f); c[2] += s * smooth01(0.55f, 0.1f, q);
                }
            }
            if (fine && veilFade > 0.01f) {                              // hohe Schleierwolken, vom Wind lang gezogen
                const float u = s_dome.sinA[x] * dist * 0.10f, v = s_dome.cosA[x] * dist * 0.10f;
                const float q = cloudAt(u * 0.8f + v * 0.5f + A.driftX * 0.3f, (v - u * 0.6f) * 5.0f, 1) * 0.6f + cloudAt(u * 2.4f + v * 1.5f, (v - u * 0.6f) * 13.0f, 1) * 0.4f;
                const float w = smooth01(0.46f, 0.92f, q) * veilFade;
                for (int k = 0; k < 3; k++) c[k] += (A.cloudLit[k] + (A.glow[k] - A.cloudLit[k]) * gl * 0.5f - c[k]) * w;
                dens = w * 0.35f;
            }
            if (A.cloud > 0.01f && fade > 0.0f) {
                const float u = s_dome.sinA[x] * scale + A.driftX, v = s_dome.cosA[x] * scale + A.driftZ;
                const float n0 = cloudAt(u, v, mip), n1 = n0 * 0.74f + cloudAt(u * 3.0f, v * 3.0f, mip < 3 ? mip + 1 : 3) * 0.26f;
                const float n = fine && n1 > th - 0.06f ? n1 + (cloudAt(u * 9.0f, v * 9.0f, mip < 2 ? mip + 1 : 3) - 0.5f) * 0.10f : n1;
                const float d = smooth01(th, th + puff, n);
                if (d > 0.0f) {
                    const float lit = clampRangeF(0.80f + (n0 - cloudAt(u + lx, v + lz, mip)) * 4.5f - (n1 - th) * 1.05f, 0.0f, 1.0f);
                    const float rim = gl * (1.0f - d) * 1.1f;            // duenne Raender vor der Sonne leuchten
                    dens = fmaxf(dens, d * fade * 0.96f);
                    for (int k = 0; k < 3; k++) {
                        const float cc = A.cloudDark[k] + (A.cloudLit[k] - A.cloudDark[k]) * lit + (A.glow[k] - A.cloudDark[k]) * gl * 0.35f;
                        c[k] += (cc + (A.glow[k] * 1.08f - cc) * fminf(rim, 0.8f) - c[k]) * d * fade * 0.96f;
                    }
                }
            }
        }
        if (la > 0.0f) {
            const float m = mist * (1.0f - 0.7f * clampRangeF((float)(y - DOME_HORIZON) / (float)(DOME_H - DOME_HORIZON), 0.0f, 1.0f));
            for (int k = 0; k < 3; k++) {
                const float q = (float)((l >> (k * 8)) & 255) * (1.0f / 255.0f) * A.land[k];
                c[k] += (q + (A.haze[k] - q) * m - c[k]) * la;
            }
            dens = fmaxf(dens, la);                                      // verdeckt Sonne und Sterne
        }
        out[x] = rgba8(c[0], c[1], c[2], dens);
        o16[x] = join565(c, 1.0f, ((float)BAYER[y & 3][x & 3] + 0.5f) / 16.0f);
    }
}

static uint32_t s_domeCount = 0;

static void domeStart() {                                                // neuer Umbau mit dem heutigen Zustand
    Dome& D = s_dome;
    D.p = s_atmo; D.row = 0;
    D.gen[D.build()] = ++s_domeCount; D.rows[D.build()] = 0;
    for (int x = 0; x < DOME_W; x++) {
        const float a = ((float)x + 0.5f) * (6.2831853f / DOME_W);
        float d = a - D.p.discAz; d = atan2f(sinf(d), cosf(d));
        D.sinA[x] = sinf(a); D.cosA[x] = cosf(a);
        D.near[x] = expf(-d * d * 0.9f);
        D.bow[x] = 3.14159265f - fabsf(d);
    }
}

static void domeRowsDone(int rows) {
    Dome& D = s_dome;
    D.row += rows;
    D.rows[D.build()] = D.row;
    if (D.row < DOME_H) return;
    const int done = D.build();
    D.last = D.ready ? D.front : done;                                   // der erste Himmel steht sofort
    D.row = 0; D.front = done; D.ready = true;
    s_skyPano = &D.png[D.front];
}

// Die naechsten Zeilen rechnet ein eigener Faden, waehrend das Bild gemalt wird. Sichtbar werden sie erst im naechsten
// Schritt, so aendert sich waehrend eines Bildes nichts. Wer s_dome sonst anfasst, ruft vorher domeWait().
struct DomeHelper {
    std::mutex m;
    std::condition_variable go, idle;
    int  from = 0, rows = 0;                                             // Auftrag, rows > 0: wird gerade gerechnet
    int  ready = 0;                                                      // fertig, aber noch nicht uebernommen
    bool up = false;
};
static DomeHelper& domeHelper() { static DomeHelper* h = new DomeHelper; return *h; }    // lebt laenger als der Faden

static void domeLoop() {
    DomeHelper& H = domeHelper();
    std::unique_lock<std::mutex> lk(H.m);
    while (true) {
        H.go.wait(lk, [&]() { return H.rows > 0; });
        const int from = H.from, n = H.rows;
        lk.unlock();
        for (int i = 0; i < n; i++) domeBuildRow(from + i);
        lk.lock();
        H.rows = 0; H.ready = n;
        H.idle.notify_one();
    }
}

// Wartet auf den Faden. Rueckgabe: so viele Zeilen sind dazugekommen (und werden verworfen, wenn sie keiner nimmt)
static int domeWait() {
    DomeHelper& H = domeHelper();
    std::unique_lock<std::mutex> lk(H.m);
    H.idle.wait(lk, [&]() { return H.rows == 0; });
    const int n = H.ready;
    H.ready = 0;
    return n;
}

// Je gezeichnetem Bild ein Stueck weiterbauen, fertige Kuppel nach vorn holen
static void domeStep(int rows) {
    Dome& D = s_dome;
    const int came = domeWait();
    if (!D.on) return;
    if (!D.ready) {                                                      // Rennstart: sofort ganz
        D.row = 0;
        domeStart();
        for (int y = 0; y < DOME_H; y++) domeBuildRow(y);
        domeRowsDone(DOME_H);
        return;
    }
    if (came > 0) domeRowsDone(came);
    if (D.row == 0) domeStart();
    DomeHelper& H = domeHelper();
    std::lock_guard<std::mutex> lk(H.m);
    if (!H.up) { H.up = true; std::thread(domeLoop).detach(); }
    H.from = D.row; H.rows = std::min(rows, DOME_H - D.row);
    H.go.notify_one();
}

// Sterne: feste Plaetze am Himmel. Unten liegen mehr, weil man dort hinsieht.
struct Star { float az, te; uint8_t mag, phase; };
static std::vector<Star> s_stars;
static void starsEnsure() {
    if (!s_stars.empty()) return;
    for (int i = 0; i < 620; i++)
        s_stars.push_back({ hash01(i, 1, 77u) * 6.2831853f, 0.03f + 0.95f * powf(hash01(i, 2, 77u), 1.4f), (uint8_t)(70.0f + 185.0f * powf(hash01(i, 3, 77u), 3.0f)), (uint8_t)(hash01(i, 4, 77u) * 255.0f) });
}

// Wo Sonne oder Mond im Bild stehen. Gerechnet wie das Panorama: waagerecht zaehlt der Winkel, senkrecht der Tangens.
struct DiscView { bool on; float x, y, r, halo; uint8_t haloTab[257]; };
static DiscView s_disc;
static float s_domeYaw = 0.0f, s_domeAngPx = 1.0f;                       // linker Bildrand, Bildpunkte je Radiant
static inline float domeX(float az) {
    float d = az - s_domeYaw; d -= 6.2831853f * floorf(d * (1.0f / 6.2831853f));
    if (d > 5.0f) d -= 6.2831853f;
    return d * s_domeAngPx;
}
static inline float domeY(float te) { return (float)s_skyPanoTopY + ((float)DOME_HORIZON - te / DOME_ROW_TAN) * (float)s_skyPanoH / (float)DOME_H; }

static void domePrepareView(float yaw, float halfFovX, int rw) {
    s_domeYaw = yaw - halfFovX; s_domeAngPx = (float)rw / (2.0f * halfFovX);
    const Atmo& A = s_atmo;
    s_disc.r = A.discSize * s_domeAngPx;
    s_disc.x = domeX(A.discAz); s_disc.y = domeY(tanf(clampRangeF(A.discEl, -0.4f, 1.3f)));
    s_disc.halo = s_disc.r * 9.0f;
    s_disc.on = A.discEl > -0.12f && s_disc.x > -s_disc.halo && s_disc.x < (float)rw + s_disc.halo;
    if (s_disc.on)
        for (int i = 0; i <= 256; i++) {
            const float q = sqrtf((float)i / 256.0f), f = (1.0f - q) * (1.0f - q);
            s_disc.haloTab[i] = (uint8_t)(clampRangeF(A.discHalo * f * (0.20f + 0.80f * f * f), 0.0f, 1.0f) * 255.0f);
        }
}

// Sonne oder Mond ueber einer Himmelsfarbe: Lichthof, Scheibe, davor geschobene zweite Scheibe, Strahlenkranz
static inline uint32_t discPixel(uint32_t c, float dx, float dy) {
    const Atmo& A = s_atmo;
    const float d2 = dx * dx + dy * dy, h2 = s_disc.halo * s_disc.halo;
    if (d2 >= h2) return c;
    const float open = 1.0f - (float)(c >> 24) * (0.90f / 255.0f);       // Wolken davor
    float add = (float)s_disc.haloTab[(int)(d2 / h2 * 256.0f)] * (1.0f / 255.0f) * (0.30f + 0.70f * open), disc = 0.0f, dark = 0.0f;
    const float R = s_disc.r;
    if (d2 < R * R * 16.0f) {
        const float d = sqrtf(d2);
        disc = clampRangeF(R - d + 0.5f, 0.0f, 1.0f);
        if (A.cover < 2.0f) {
            const float ex = dx - A.cover * R, ey = dy + A.cover * R * 0.35f, e = clampRangeF(R * 1.015f - sqrtf(ex * ex + ey * ey) + 0.5f, 0.0f, 1.0f);
            disc *= 1.0f - e;
            if (A.corona > 0.0f) dark = e * fminf(A.corona * 2.5f, 1.0f);      // schwarz erst kurz vor der Mitte
        }
        if (A.corona > 0.0f && d > R * 0.9f) {
            const float q = (d / R - 1.0f) * (1.0f / 3.0f), ang = atan2f(dy, dx);
            const float ray = 0.70f + 0.18f * sinf(ang * 7.0f + 0.6f) + 0.12f * sinf(ang * 17.0f + 2.0f);
            if (q < 1.0f) add += A.corona * (1.0f - q) * (1.0f - q) * (1.0f - q) * ray * open;
        }
    }
    disc *= open; dark *= open;
    uint32_t o = c & 0xFF000000u;
    for (int k = 0; k < 3; k++) {
        float v = (float)((c >> (k * 8)) & 255) * (1.0f / 255.0f);
        const float col = A.corona > 0.05f ? A.discCol[k] + (1.0f - A.discCol[k]) * A.corona * 0.8f : A.discCol[k];
        v += (1.0f - v) * clampRangeF(add * col, 0.0f, 1.0f);
        v += (0.02f + 0.02f * (float)k - v) * dark;
        v += (fminf(col * 1.05f, 1.0f) - v) * disc;
        o |= (uint32_t)(clampRangeF(v, 0.0f, 1.0f) * 255.0f) << (k * 8);
    }
    return o;
}

// Himmel einer Bildzeile, nur wo noch keine Flaeche steht. Zwischen den Punkten der Kuppel wird gemittelt und
// beim Runden auf 16 Bit gerastert, sonst zeigt der Verlauf Streifen.
R3D_HOT static void domeSkyRow(int y, int rw, uint16_t* crow, const uint16_t* zrow, const uint16_t* hiMin, int nBlk) {
    // Ein Block kann auch von vielen kleinen Flaechen ganz bedeckt sein, das weiss hiMin nicht: dann selbst nachsehen
    const auto open = [&](int blk) {
        if (hiMin[blk] > 0) return false;
        const int x0 = blk << 5, x1 = (x0 + 32 < rw) ? x0 + 32 : rw;
        int zero = 0;
        for (int x = x0; x < x1; x++) zero |= (zrow[x] == 0);
        return zero != 0;
    };
    int b0 = 0;
    while (b0 < nBlk && !open(b0)) b0++;
    if (b0 == nBlk) return;
    int bEnd = nBlk;
    while (!open(bEnd - 1)) bEnd--;
    const Dome& D = s_dome;
    const float sy = clampRangeF(((float)(y - s_skyPanoTopY) + 0.5f) * (float)DOME_H / (float)s_skyPanoH - 0.5f, 0.0f, (float)DOME_H - 1.001f);
    const int r0 = (int)sy;
    const uint32_t fv = (uint32_t)((sy - (float)r0) * 256.0f);
    const uint32_t* a = D.px[D.front].data() + (size_t)r0 * DOME_W;
    const uint32_t* b = a + DOME_W;
    const uint32_t mixNew = D.blend();
    const uint32_t* pa = D.px[D.last].data() + (size_t)r0 * DOME_W;
    const uint32_t* pb = pa + DOME_W;
    static thread_local uint32_t tmp[DOME_W + 4];                        // senkrecht schon gemittelt, nur der sichtbare Ausschnitt
    const int32_t u0 = s_skyUStart16 - 32768, du = s_skyUDu16;
    const int first = u0 >> 16;
    const int i0 = std::max(0, (int)(((int64_t)u0 + (int64_t)du * (b0 << 5)) >> 16) - first);
    const int i1 = std::min(DOME_W + 4, (int)(((int64_t)du * std::min(bEnd << 5, rw)) >> 16) + 3);
    for (int i = i0; i < i1;) {                                          // stueckweise bis zur Naht, damit Vektorbefehle greifen
        const int k = (first + i) & (DOME_W - 1), run = std::min(i1 - i, DOME_W - k);
        uint32_t* t = tmp + i;
        for (int j = 0; j < run; j++) t[j] = mix8888(a[k + j], b[k + j], fv);
        if (mixNew < 256u) for (int j = 0; j < run; j++) t[j] = mix8888(mix8888(pa[k + j], pb[k + j], fv), t[j], mixNew);
        i += run;
    }
    static const uint8_t BAYER[4][4] = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } };
    static const uint32_t BAYER_ROW[4] = { 0x0A020800u, 0x060E040Cu, 0x09010B03u, 0x050D070Fu };      // dieselben Zahlen, x & 3 = Byte
    const uint8_t* by = BAYER[y & 3];
    const float dy = (float)y + 0.5f - s_disc.y;
    const bool discRow = s_disc.on && fabsf(dy) < s_disc.halo;
    for (int blk = b0; blk < bEnd; blk++) {
        if (!open(blk)) continue;
        const int x0 = blk << 5, x1 = (x0 + 32 < rw) ? x0 + 32 : rw;
        const bool disc = discRow && (float)x1 > s_disc.x - s_disc.halo && (float)x0 < s_disc.x + s_disc.halo;
        int32_t u = u0 + x0 * du - (first << 16);
        if (!disc && x1 - x0 == 32) {                                    // ohne Spruenge, sonst dieselbe Rechnung
            uint32_t ca[32], cb[32], f[32];
            for (int i = 0; i < 32; i++, u += du) { ca[i] = tmp[u >> 16]; cb[i] = tmp[(u >> 16) + 1]; f[i] = (uint32_t)(u >> 8) & 255u; }
            uint16_t* out = crow + x0;
            const uint16_t* z = zrow + x0;
#pragma GCC ivdep
            for (int i = 0; i < 32; i++) {
                const uint32_t c = mix8888(ca[i], cb[i], f[i]), q = (BAYER_ROW[y & 3] >> ((i & 3) * 8)) & 255u;
                uint32_t r = (c & 255u) + (q >> 1), g = ((c >> 8) & 255u) + (q >> 2), bl = ((c >> 16) & 255u) + (q >> 1);
                r = r > 255u ? 255u : r; g = g > 255u ? 255u : g; bl = bl > 255u ? 255u : bl;
                const uint16_t v = (uint16_t)(((r >> 3) << 11) | ((g >> 2) << 5) | (bl >> 3));
                out[i] = z[i] ? out[i] : v;
            }
            continue;
        }
        for (int x = x0; x < x1; x++, u += du) {
            if (zrow[x]) continue;
            uint32_t c = mix8888(tmp[u >> 16], tmp[(u >> 16) + 1], (uint32_t)(u >> 8) & 255u);
            if (disc) c = discPixel(c, (float)x + 0.5f - s_disc.x, dy);
            const uint32_t q = by[x & 3];
            uint32_t r = (c & 255u) + (q >> 1), g = ((c >> 8) & 255u) + (q >> 2), bl = ((c >> 16) & 255u) + (q >> 1);
            r = r > 255u ? 255u : r; g = g > 255u ? 255u : g; bl = bl > 255u ? 255u : bl;
            crow[x] = (uint16_t)(((r >> 3) << 11) | ((g >> 2) << 5) | (bl >> 3));
        }
    }
}

static void starsDraw(uint16_t* fb, int w, int h, float now) {
    if (s_atmo.stars <= 0.02f || !s_dome.on) return;
    starsEnsure();
    const uint32_t* dome = s_dome.px[s_dome.front].data();
    const int size = h >= 500 ? 2 : 1;
    for (const Star& s : s_stars) {
        const int x = (int)domeX(s.az), y = (int)domeY(s.te);
        if (x < 1 || y < 1 || x + size >= w || y + size >= h || (fb && s_fxZ[(size_t)y * w + x])) continue;
        const int dy = (int)(((float)(y - s_skyPanoTopY)) * DOME_H / (float)s_skyPanoH), dx = (int)(s.az * (DOME_W / 6.2831853f)) & (DOME_W - 1);
        const float open = 1.0f - (float)(dome[(size_t)(dy < 0 ? 0 : (dy >= DOME_H ? DOME_H - 1 : dy)) * DOME_W + dx] >> 24) * (1.0f / 255.0f);
        const float tw = 0.80f + 0.20f * sinf(now * (1.4f + (float)(s.phase & 7) * 0.4f) + (float)s.phase);
        const int a = (int)((float)s.mag * open * open * s_atmo.stars * tw * (32.0f / 255.0f));
        if (a <= 0) continue;
        const int n = s.mag > 150 ? size : 1;
#ifdef R3D_GPU
        if (!fb) { R3dGpu::rect((float)x, (float)y, (float)n, (float)n, 0xFFFE, (uint8_t)std::min(255, a * 8), 0.0f); continue; }      // Tiefe 0: nur vor dem Himmel
#endif
        for (int j = 0; j < n; j++) for (int i = 0; i < n; i++) if (!s_fxZ[(size_t)(y + j) * w + x + i]) { uint16_t& c = fb[(size_t)(y + j) * w + x + i]; c = blend565(c, 0xFFFE, (uint32_t)a); }
    }
}

// ===== Tageslicht =====

struct Grade {                               // je Farbkanal eine Tabelle, vier Rundungen
    uint16_t r[4][32], g[4][64], b[4][32];
    uint16_t mul[3];                         // dieselben Faktoren in 1/512, fuer mapRow
    void set(const float* m, float add) {
        for (int k = 0; k < 3; k++) mul[k] = (uint16_t)clampRangeF(m[k] * 512.0f + 0.5f, 0.0f, 1030.0f);
        static const float D[4] = { 0.125f, 0.625f, 0.875f, 0.375f };
        for (int d = 0; d < 4; d++) {
            for (int i = 0; i < 32; i++) {
                r[d][i] = (uint16_t)((int)clampRangeF((float)i * m[0] + add * 31.0f + D[d], 0.0f, 31.0f) << 11);
                b[d][i] = (uint16_t)(int)clampRangeF((float)i * m[2] + add * 31.0f + D[d], 0.0f, 31.0f);
            }
            for (int i = 0; i < 64; i++) g[d][i] = (uint16_t)((int)clampRangeF((float)i * m[1] + add * 63.0f + D[d], 0.0f, 63.0f) << 5);
        }
    }
    inline uint16_t map(uint16_t c, int d) const { return (uint16_t)(r[d][c >> 11] | g[d][(c >> 5) & 63] | b[d][c & 31]); }
};

enum : int { LAMP_HEAD = 1, LAMP_TAIL, LAMP_WARM, LAMP_TURBO, LAMP_TEAL, LAMP_BLUE, LAMP_VIOLET, LAMP_PINK, LAMP_GREEN, LAMP_FIRE, LAMP_KINDS };
static const float LAMP_COL[LAMP_KINDS][3] = { { 0, 0, 0 }, { 1.0f, 0.93f, 0.74f }, { 1.05f, 0.16f, 0.10f }, { 1.05f, 0.72f, 0.36f }, { 0.35f, 0.85f, 1.10f },
    { 0.16f, 1.05f, 0.92f }, { 0.24f, 0.50f, 1.25f }, { 0.78f, 0.30f, 1.25f }, { 1.20f, 0.34f, 0.80f }, { 0.52f, 1.10f, 0.32f }, { 1.25f, 0.60f, 0.20f } };  // Hoehlenlicht (Strecke 14)
static Grade    s_grade;
static uint8_t  s_litTab[3][32][32];         // Farbkanal, Lampenlicht, Farbe des Belags -> Helligkeit 0..247, auf 3 Bit genauer
static uint16_t s_litBase[3], s_litCap[3];   // dasselbe fuer die Rechnung in Bloecken: Tageslicht und Grenze * 256
static constexpr int HAZE_TAB = 1200;        // 1/z halbiert; naeher als etwa 23 Einheiten gibt es keinen Dunst
static uint8_t  s_hazeTab[HAZE_TAB];         // 0..124
static uint16_t s_hazeCol[96];               // je 32 Bildpunkte: zur Sonne hin leuchtet der Dunst

// ----- Lampen -----

struct Lamp { float p[3], d[3], range, spread, power; int kind; int x0, x1, y0, y1; };
struct GlowDot { float p[3], r, power; uint16_t col; bool late; };
static constexpr int MAX_LAMPS = 48, MAX_GLOWS = 160;
static Lamp    s_lamps[MAX_LAMPS];
static GlowDot s_glows[MAX_GLOWS];
static int     s_lampCnt = 0, s_glowCnt = 0;
static std::vector<uint16_t> s_lampBuf;      // halbe Aufloesung: Licht aller Lampen, je 5 Bit Rot, Gruen, Blau

static inline float lampAt(const Lamp& L, float x, float y, float z) {
    const float vx = x - L.p[0], vy = (y - L.p[1]) * (L.kind == LAMP_TAIL ? 2.4f : 1.0f), vz = z - L.p[2],     // Ruecklicht faerbt nur den Boden
                d2 = vx * vx + vy * vy + vz * vz;
    if (d2 >= L.range * L.range) return 0.0f;
    const float fall = 1.0f - d2 / (L.range * L.range);
    if (L.spread <= 0.0f) return fall * fall * L.power;                   // rundum
    const float along = vx * L.d[0] + vy * L.d[1] + vz * L.d[2];
    if (along <= 0.05f) return 0.0f;
    // Zwei Scheinwerfer nebeneinander: quer zur Fahrt um den halben Abstand versetzt
    const float side = fabsf(vx * L.d[2] - vz * L.d[0]) - 0.62f - along * 0.10f, up = vy - along * L.d[1];
    const float rad = 0.55f + along * L.spread, q = 1.0f - (side * side + up * up * 0.35f) / (rad * rad);
    if (q <= 0.0f) return 0.0f;
    return q * (2.0f - q) * fall * L.power * (along < 1.5f ? along * (1.0f / 1.5f) : 1.0f);
}

static void lampRects(int w, int h) {
    const FxJob& J = s_fxJob;
    int n = 0;
    for (int i = 0; i < s_lampCnt; i++) {
        Lamp L = s_lamps[i];
        const float R = L.spread > 0.0f ? L.range * 0.62f : L.range, k = L.spread > 0.0f ? L.range * 0.5f : 0.0f;
        const float dx = L.p[0] + L.d[0] * k - s_camX, dy = L.p[1] + L.d[1] * k - s_camY, dz = L.p[2] + L.d[2] * k - s_camZ;
        const float z = dx * s_fx + dy * s_fy + dz * s_fz, x = dx * s_rx + dy * s_ry + dz * s_rz, y = dx * s_ux + dy * s_uy + dz * s_uz;
        if (z + R < Z_NEAR) continue;
        L.x0 = 0; L.x1 = w; L.y0 = 0; L.y1 = h;
        if (z > R * 1.15f) {
            const float s = J.fov / sqrtf(z * z - R * R) * R * 1.12f, cx = J.halfW + J.fov * x / z, cy = J.halfH - J.fov * y / z;
            L.x0 = (int)clampRangeF(cx - s, 0.0f, (float)w); L.x1 = (int)clampRangeF(cx + s, 0.0f, (float)w);
            L.y0 = (int)clampRangeF(cy - s, 0.0f, (float)h); L.y1 = (int)clampRangeF(cy + s, 0.0f, (float)h);
        }
        if (L.x0 < L.x1 && L.y0 < L.y1) s_lamps[n++] = L;
    }
    s_lampCnt = n;
}

// Je Zeile erst die Weltpunkte, dann Lampe fuer Lampe: ohne Spruenge, der Compiler macht daraus Vektorbefehle.
static constexpr int LAMP_ROW = 1100;            // halbe Bildbreite
static void lampRows(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const int hw = J.w >> 1 < LAMP_ROW ? J.w >> 1 : LAMP_ROW;
    static thread_local float wx[LAMP_ROW], wy[LAMP_ROW], wz[LAMP_ROW], r[LAMP_ROW], g[LAMP_ROW], b[LAMP_ROW];
    for (int y = y0 & ~1; y < y1; y += 2) {
        uint16_t* out = s_lampBuf.data() + (size_t)(y >> 1) * (J.w >> 1);
        memset(out, 0, (size_t)(J.w >> 1) * 2);
        int a = hw, e = 0;
        for (int i = 0; i < s_lampCnt; i++) {
            const Lamp& L = s_lamps[i];
            if (y < L.y0 || y >= L.y1) continue;
            a = (L.x0 >> 1) < a ? (L.x0 >> 1) : a; e = (L.x1 >> 1) > e ? (L.x1 >> 1) : e;
        }
        e = e < hw ? e : hw;
        if (a >= e) continue;
        const uint16_t* Z = s_fxZ.data() + (size_t)y * J.w;
        const float Y = (J.halfH - ((float)y + 0.5f)) / J.fov, ix = 1.0f / J.fov, x0 = (0.5f - J.halfW) * ix;
        const float fx = s_fx + Y * s_ux, fy = s_fy + Y * s_uy, fz = s_fz + Y * s_uz, rx = s_rx, ry = s_ry, rz = s_rz, cx = s_camX, cy = s_camY, cz = s_camZ;
        for (int hx = a; hx < e; hx++) {
            const int iz = Z[hx * 2];
            const float d = iz ? Z_SCALE / (float)(iz ? iz : 1) : 1.0e6f, X = x0 + (float)(hx * 2) * ix;      // Himmel liegt ausser Reichweite
            wx[hx] = cx + d * (fx + X * rx); wy[hx] = cy + d * (fy + X * ry); wz[hx] = cz + d * (fz + X * rz);
        }
        for (int hx = a; hx < e; hx++) r[hx] = g[hx] = b[hx] = 0.5f;
        for (int i = 0; i < s_lampCnt; i++) {
            const Lamp& L = s_lamps[i];
            if (y < L.y0 || y >= L.y1) continue;
            const int h1 = (L.x1 >> 1) < e ? (L.x1 >> 1) : e;
            const float cr = LAMP_COL[L.kind][0] * 26.0f, cg = LAMP_COL[L.kind][1] * 26.0f, cb = LAMP_COL[L.kind][2] * 26.0f;
            if (L.spread <= 0.0f) {                                                       // rundum, wie in lampAt
                const float px = L.p[0], py = L.p[1], pz = L.p[2], ky = L.kind == LAMP_TAIL ? 2.4f : 1.0f, q = 1.0f / (L.range * L.range), pw = L.power;
                for (int hx = L.x0 >> 1; hx < h1; hx++) {
                    const float vx = wx[hx] - px, vy = (wy[hx] - py) * ky, vz = wz[hx] - pz;
                    float f = 1.0f - (vx * vx + vy * vy + vz * vz) * q;
                    f = f > 0.0f ? f : 0.0f;
                    float v = f * f * pw;
                    v = v > 0.02f ? v : 0.0f;
                    r[hx] += v * cr; g[hx] += v * cg; b[hx] += v * cb;
                }
            } else {
                for (int hx = L.x0 >> 1; hx < h1; hx++) {
                    const float v = lampAt(L, wx[hx], wy[hx], wz[hx]);
                    if (v > 0.02f) { r[hx] += v * cr; g[hx] += v * cg; b[hx] += v * cb; }
                }
            }
        }
        for (int hx = a; hx < e; hx++) {
            const float R = r[hx] < 31.0f ? r[hx] : 31.0f, G = g[hx] < 31.0f ? g[hx] : 31.0f, B = b[hx] < 31.0f ? b[hx] : 31.0f;
            out[hx] = (uint16_t)(((int)R << 10) | ((int)G << 5) | (int)B);
        }
    }
}

// ----- Je Bild -----

static void hazeColor(float glow, float* o) {
    for (int k = 0; k < 3; k++) o[k] = s_atmo.haze[k] + (s_atmo.glow[k] - s_atmo.haze[k]) * glow;
}
static inline float hazeAlpha(float dist) {
    return dist <= s_atmo.hazeStart ? 0.0f : s_atmo.hazeMax * (1.0f - expf(-(dist - s_atmo.hazeStart) / s_atmo.hazeLen));
}

static void atmoPrepare(int w, int h) {
    cloudMapEnsure();
    const Atmo& A = s_atmo;
    s_grade.set(A.light, 0.0f);
    if (A.lamps > 0.0f && s_lampCnt > 0) {
        for (int k = 0; k < 3; k++) {
            s_litBase[k] = (uint16_t)(clampRangeF(A.light[k], 0.0f, 3.9f) * 256.0f + 0.5f);
            s_litCap[k]  = (uint16_t)(clampRangeF(fmaxf(A.light[k], 1.25f), 0.0f, 3.9f) * 256.0f + 0.5f);
            for (int l = 0; l < 32; l++) {
                const float m = fmaxf(A.light[k], fminf(A.light[k] + (float)l * (1.0f / 26.0f), 1.25f));
                for (int c = 0; c < 32; c++) s_litTab[k][l][c] = (uint8_t)clampRangeF(((float)c * m + (float)l * 0.012f) * 8.0f, 0.0f, 247.0f);
            }
        }
        const size_t n = (size_t)(w >> 1) * ((h + 1) >> 1);
        if (s_lampBuf.size() < n) s_lampBuf.resize(n);
        lampRects(w, h);
    } else s_lampCnt = 0;
    for (int i = 0; i < HAZE_TAB; i++) s_hazeTab[i] = i ? (uint8_t)(hazeAlpha(Z_SCALE / ((float)i * 2.0f)) * 124.0f) : (uint8_t)(A.hazeMax * 124.0f);
    for (int b = 0; b * 32 < w && b < 96; b++) {
        const float ang = atanf(((float)(b * 32 + 16) - s_fxJob.halfW) / s_fxJob.fov) + atan2f(s_fx, s_fz) - A.discAz;
        float c[3];
        hazeColor(expf(-(1.0f - cosf(ang)) * 2.6f) * 0.8f, c);
        s_hazeCol[b] = join565(c, 1.0f, 0.5f);
    }
}

// 16 Bildpunkte ohne Lampe auf einmal: rechnet statt nachzuschlagen, der Compiler macht daraus Vektorbefehle.
// Weicht hoechstens um eine Farbstufe von Grade::map ab.
static constexpr int GRADE_LANES = 16;
// Mit lb (Lampenlicht, ein Wert je zwei Bildpunkte) wird wie in s_litTab aufgehellt.
static inline void gradeBlock(uint16_t* c, const uint16_t* Z, int dy, uint16_t hz, const uint16_t* lb = nullptr) {
    static const uint16_t ROUND[2][2] = { { 64, 320 }, { 448, 192 } };             // 1/8, 5/8, 7/8, 3/8 wie D in Grade::set
    const uint16_t d0 = ROUND[dy >> 1][0], d1 = ROUND[dy >> 1][1], mr = s_grade.mul[0], mg = s_grade.mul[1], mb = s_grade.mul[2];
    uint16_t o[GRADE_LANES];
    int farAway = 0;
    if (lb) {
        uint16_t lx[GRADE_LANES];
        for (int i = 0; i < GRADE_LANES / 2; i++) lx[2 * i] = lx[2 * i + 1] = lb[i];
        const uint16_t br = s_litBase[0], bg = s_litBase[1], bb = s_litBase[2], kr = s_litCap[0], kg = s_litCap[1], kb = s_litCap[2];
        const uint16_t e0 = d0 >> 1, e1 = d1 >> 1;
        for (int i = 0; i < GRADE_LANES; i++) {
            const uint16_t v = c[i], d = (i & 1) ? e1 : e0, l = lx[i];
            const uint16_t lr = l >> 10, lg = (l >> 5) & 31, lb5 = l & 31;
            uint16_t r = (uint16_t)(br + ((uint16_t)(lr * 315) >> 5)), g = (uint16_t)(bg + ((uint16_t)(lg * 315) >> 5)), b = (uint16_t)(bb + ((uint16_t)(lb5 * 315) >> 5));      // 256 / 26 je Stufe
            r = r < kr ? r : kr; g = g < kg ? g : kg; b = b < kb ? b : kb;
            r = (uint16_t)((uint16_t)((v >> 11) * r + lr * 3 + d) >> 8); g = (uint16_t)((uint16_t)(((v >> 5) & 63) * g + lg * 6 + d) >> 8); b = (uint16_t)((uint16_t)((v & 31) * b + lb5 * 3 + d) >> 8);
            r = r > 31 ? 31 : r; g = g > 63 ? 63 : g; b = b > 31 ? 31 : b;
            o[i] = (uint16_t)((r << 11) | (g << 5) | b);
            farAway |= Z[i] < HAZE_TAB * 2;
        }
    } else for (int i = 0; i < GRADE_LANES; i++) {
        const uint16_t v = c[i], d = (i & 1) ? d1 : d0;
        uint16_t r = (uint16_t)((uint16_t)((v >> 11) * mr + d) >> 9), g = (uint16_t)((uint16_t)(((v >> 5) & 63) * mg + d) >> 9), b = (uint16_t)((uint16_t)((v & 31) * mb + d) >> 9);
        r = r > 31 ? 31 : r; g = g > 63 ? 63 : g; b = b > 31 ? 31 : b;
        o[i] = (uint16_t)((r << 11) | (g << 5) | b);
        farAway |= Z[i] < HAZE_TAB * 2;
    }
    if (farAway) {
        static const uint8_t DH[4] = { 0, 2, 3, 1 };
        uint32_t a[GRADE_LANES], any = 0;
        for (int i = 0; i < GRADE_LANES; i++) {
            a[i] = Z[i] < HAZE_TAB * 2 ? (uint32_t)(s_hazeTab[Z[i] >> 1] + DH[dy | (i & 1)]) >> 2 : 0u;
            any |= a[i];
        }
        if (any)
            for (int i = 0; i < GRADE_LANES; i++) {
                const uint32_t b = ((uint32_t)o[i] | ((uint32_t)o[i] << 16)) & 0x07E0F81Fu, f = ((uint32_t)hz | ((uint32_t)hz << 16)) & 0x07E0F81Fu;
                const uint32_t r = (b + (((f - b) * a[i]) >> 5)) & 0x07E0F81Fu;      // wie blend565
                o[i] = (uint16_t)(r | (r >> 16));
            }
    }
    for (int i = 0; i < GRADE_LANES; i++) c[i] = Z[i] ? o[i] : c[i];                  // Himmel ist schon fertig
}

R3D_HOT static void atmoRows(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const bool lamps = s_lampCnt > 0;
    if (lamps) lampRows(y0, y1);
    for (int y = y0; y < y1; y++) {
        uint16_t* c = J.fb + (size_t)y * J.w;
        const uint16_t* Z = s_fxZ.data() + (size_t)y * J.w;
        const uint16_t* lb = lamps ? s_lampBuf.data() + (size_t)(y >> 1) * (J.w >> 1) : nullptr;
        const int dy = (y & 1) << 1;
        static const uint8_t DH[4] = { 0, 2, 3, 1 };
        for (int x0 = 0; x0 < J.w; x0 += 32) {
            const uint16_t hz = s_hazeCol[x0 >> 5];
            const int x1 = x0 + 32 < J.w ? x0 + 32 : J.w;
            int x = x0;
            for (; x + GRADE_LANES <= x1; x += GRADE_LANES) {
                uint32_t lit = 0, solid = 0;
                if (lb) for (int i = 0; i < GRADE_LANES / 2; i++) lit |= lb[(x >> 1) + i];
                for (int i = 0; i < GRADE_LANES; i++) solid |= Z[x + i];
                if (s_coverOn && Z[x] == 0xFFFF && Z[x + GRADE_LANES - 1] == 0xFFFF) continue;      // liegt hinter einem Fenster
                if (solid) gradeBlock(c + x, Z + x, dy, hz, lit ? lb + (x >> 1) : nullptr);
            }
            for (; x < x1; x++) {
                const int iz = Z[x];
                if (!iz) continue;                                        // Himmel ist schon fertig
                const int d = dy | (x & 1);
                uint16_t v = c[x];
                const int l = lb ? lb[x >> 1] : 0;
                if (l) {
                    static const uint8_t D8[4] = { 1, 5, 7, 3 };
                    const uint32_t R = s_litTab[0][l >> 10][v >> 11] + D8[d], G = s_litTab[1][(l >> 5) & 31][(v >> 6) & 31] + D8[d], B = s_litTab[2][l & 31][v & 31] + D8[d];
                    v = (uint16_t)(((R >> 3) << 11) | ((G >> 2) << 5) | (B >> 3));
                } else v = s_grade.map(v, d);
                if (iz < HAZE_TAB * 2) {
                    const uint32_t a = (uint32_t)(s_hazeTab[iz >> 1] + DH[d]) >> 2;
                    if (a) v = blend565(v, hz, a);
                }
                c[x] = v;
            }
        }
    }
}

// Gemalte Bilder kommen erst nach dem Tageslicht: eine kleine Farbtabelle je Bild
struct SpriteTint {
    uint16_t r[32], g[64], b[32];
    inline uint16_t map(uint16_t c) const { return (uint16_t)(r[c >> 11] | g[(c >> 5) & 63] | b[c & 31]); }
};
// Licht und Dunst an einer Stelle der Welt: Farbe * m + add
static void lightAt(float wx, float wy, float wz, float vz, float* m, float* add) {
    float hz[3];
    memcpy(m, s_atmo.light, sizeof(s_atmo.light));
    for (int i = 0; i < s_lampCnt; i++) {
        const float v = fminf(lampAt(s_lamps[i], wx, wy + 0.7f, wz), 1.0f);
        if (v > 0.0f) for (int k = 0; k < 3; k++) m[k] = fminf(m[k] + LAMP_COL[s_lamps[i].kind][k] * v * 0.9f, fmaxf(1.25f, s_atmo.light[k]));
    }
    const float a = hazeAlpha(vz), ang = atan2f(wx - s_camX, wz - s_camZ) - s_atmo.discAz;
    hazeColor(expf(-(1.0f - cosf(ang)) * 2.6f) * 0.8f, hz);
    for (int k = 0; k < 3; k++) { m[k] *= 1.0f - a; add[k] = hz[k] * a; }
}

// Einzelne Farbe fuer Rauch und Reifenspuren (LuaRenderer3DSoft.h)
static uint16_t litColor(uint16_t col, float wx, float wy, float wz) {
    if (!s_atmo.on) return col;
    float m[3], add[3], c[3];
    lightAt(wx, wy, wz, (wx - s_camX) * s_fx + (wy - s_camY) * s_fy + (wz - s_camZ) * s_fz, m, add);
    split565(col, c);
    for (int k = 0; k < 3; k++) c[k] = c[k] * m[k] + add[k];
    return join565(c, 1.0f, 0.5f);
}

static bool spriteTint(SpriteTint& T, float wx, float wy, float wz, float vz) {
    if (!s_atmo.on) return false;
    float m[3], add[3];
    lightAt(wx, wy, wz, vz, m, add);
    for (int i = 0; i < 32; i++) {
        T.r[i] = (uint16_t)((int)clampRangeF((float)i * m[0] + add[0] * 31.0f + 0.5f, 0.0f, 31.0f) << 11);
        T.b[i] = (uint16_t)(int)clampRangeF((float)i * m[2] + add[2] * 31.0f + 0.5f, 0.0f, 31.0f);
    }
    for (int i = 0; i < 64; i++) T.g[i] = (uint16_t)((int)clampRangeF((float)i * m[1] + add[1] * 63.0f + 0.5f, 0.0f, 63.0f) << 5);
    return true;
}

// ===== Leuchtpunkte und Niederschlag =====

static inline bool frontZ(int x, int y, int outW, float iz) {             // steht dort etwas davor?
    (void)outW;
    int zx = x >> s_outZShiftX, zy = y >> s_outZShiftY;
    zx = zx >= s_zw ? s_zw - 1 : zx; zy = zy >= s_zh ? s_zh - 1 : zy;
    return (float)s_zbufHalf[zy * s_zw + zx] > iz;
}

static void glowsDraw(uint16_t* fb, int w, int h, float fov, float halfW, float halfH, bool late) {
    for (int i = 0; i < s_glowCnt; i++) {
        const GlowDot& G = s_glows[i];
        if (G.late != late) continue;
        const float dx = G.p[0] - s_camX, dy = G.p[1] - s_camY, dz = G.p[2] - s_camZ, z = dx * s_fx + dy * s_fy + dz * s_fz;
        if (z < 1.5f || z > 320.0f) continue;
        const float px = halfW + fov * (dx * s_rx + dy * s_ry + dz * s_rz) / z, py = halfH - fov * (dx * s_ux + dy * s_uy + dz * s_uz) / z;
        const float r = clampRangeF(G.r * fov / z, 1.5f, (float)h * 0.22f);
        if (px < 0.0f || py < 0.0f || px >= (float)w || py >= (float)h) continue;
        if (frontZ((int)px, (int)py, w, Z_SCALE / fmaxf(z - 0.35f, 0.9f))) continue;
#ifdef R3D_GPU
        if (R3dGpu::canvas()) { R3dGpu::halo(px, py, r, G.col, G.power, 0, false); continue; }
#endif
        const float inv = 1.0f / (r * r);
        const uint16_t core = blend565(G.col, 0xFFFF, 12);
        const int x0 = (int)fmaxf(px - r, 0.0f), x1 = (int)fminf(px + r + 1.0f, (float)w), y0 = (int)fmaxf(py - r, 0.0f), y1 = (int)fminf(py + r + 1.0f, (float)h);
        for (int y = y0; y < y1; y++) {
            const float ey = (float)y + 0.5f - py, e2 = ey * ey;
            uint16_t* row = fb + (size_t)y * w;
            for (int x = x0; x < x1; x++) {
                const float ex = (float)x + 0.5f - px, q = 1.0f - (ex * ex + e2) * inv;
                if (q <= 0.0f) continue;
                const float q2 = q * q, v = (q2 * q2 * 0.85f + q2 * 0.22f) * G.power;
                const uint32_t a = (uint32_t)(clampRangeF(v, 0.0f, 1.0f) * 32.0f);
                if (a) row[x] = blend565(row[x], (q > 0.80f && G.power > 0.5f) ? core : G.col, a);
            }
        }
    }
}

// ----- Leuchtende Fenster -----

struct Pane { float p[3], nx, nz, hw, hh; uint16_t col; uint8_t look; };
static constexpr size_t MAX_PANES = 1024;
static std::vector<Pane> s_panes;            // stehen fest, clear() raeumt sie weg

// Umriss einer sitzenden Katze, u = -1..1 quer, v = -1 (Fensterbrett) .. 1
static inline bool catShape(float u, float v) {
    const float a = fabsf(u), body = v + 1.0f, head = v + 0.02f;
    if (u * u * 5.0f + body * body * 1.3f < 1.0f) return true;                          // Rumpf
    if (u * u * 9.0f + head * head * 11.0f < 1.0f) return true;                         // Kopf
    return v > 0.05f && v < 0.52f && fabsf(a - 0.21f) < (0.52f - v) * 0.30f;            // Ohren
}

// Je Bildpunkt wird der Sehstrahl mit der Wand geschnitten: So stimmen Perspektive und Tiefe, auch dicht davor
static void panesDraw(uint16_t* fb, int w, int h, float fov, float halfW, float halfH, uint32_t now) {
    if (s_atmo.windows <= 0.0f) return;
    const float reach = s_atmo.level >= 2 ? 260.0f : 150.0f;
    const int step = s_atmo.level >= 2 ? 1 : 2;                                          // "Einfach": nur jedes zweite Fenster
    for (size_t i = 0; i < s_panes.size(); i += step) {
        const Pane& P = s_panes[i];
        const float dx = P.p[0] - s_camX, dy = P.p[1] - s_camY, dz = P.p[2] - s_camZ;
        const float wall = dx * P.nx + dz * P.nz;                                        // Abstand zur Wand, negativ = wir stehen davor
        if (wall > -0.3f || dx * dx + dz * dz > reach * reach) continue;
        const float tx = -P.nz, tz = P.nx;
        float x0 = 1e9f, x1 = -1e9f, y0 = 1e9f, y1 = -1e9f;
        bool cut = false;
        float qx[4], qy[4], qz[4];
        for (int c = 0; c < 4; c++) {
            const float su = (c & 1) ? P.hw : -P.hw, ex = dx + tx * su, ey = dy + ((c & 2) ? P.hh : -P.hh), ez = dz + tz * su;
            const float vz = ex * s_fx + ey * s_fy + ez * s_fz;
            if (vz < 1.0f) { cut = true; break; }
            const float px = halfW + fov * (ex * s_rx + ey * s_ry + ez * s_rz) / vz, py = halfH - fov * (ex * s_ux + ey * s_uy + ez * s_uz) / vz;
            x0 = fminf(x0, px); x1 = fmaxf(x1, px); y0 = fminf(y0, py); y1 = fmaxf(y1, py);
            qx[c] = px; qy[c] = py; qz[c] = Z_SCALE / fmaxf(vz * 0.99f - 0.20f, 0.9f);
        }
        if (cut) continue;
        const int ix0 = (int)fmaxf(x0, 0.0f), ix1 = (int)fminf(x1 + 1.0f, (float)w), iy0 = (int)fmaxf(y0, 0.0f), iy1 = (int)fminf(y1 + 1.0f, (float)h);
        if (ix0 >= ix1 || iy0 >= iy1) continue;
        const float dist = sqrtf(dx * dx + dz * dz);
        // Nicht alle gehen im selben Augenblick an
        float power = clampRangeF(s_atmo.windows * 1.8f - (float)(i * 29 % 16) * 0.05f, 0.0f, 1.0f) * (1.0f - hazeAlpha(dist) * 0.7f)
                    * clampRangeF((reach - dist) * 0.05f, 0.0f, 1.0f);
        if (P.look == 3) power *= 0.62f + 0.22f * sinf((float)now * 0.0031f + (float)i) + 0.12f * sinf((float)now * 0.0117f);
        const bool detail = ix1 - ix0 >= 6;
#ifdef R3D_GPU
        if (!fb) {
            static const int AT[4] = { 2, 3, 1, 0 };             // oben links, oben rechts, unten rechts, unten links
            float x[4], y[4], iz[4];
            const uint8_t k = (uint8_t)(power * 255.0f), al[4] = { k, k, k, k };
            for (int c = 0; c < 4; c++) { x[c] = qx[AT[c]]; y[c] = qy[AT[c]]; iz[c] = qz[AT[c]]; }
            if (k) R3dGpu::shaded(x, y, iz, P.col, al, detail && (P.look == 1 || P.look == 2) ? P.look : 0, true);
            continue;
        }
#endif
        const float invF = 1.0f / fov;
        // Schraeg gesehen aendert sich die Tiefe je Bildpunkt stark, der Tiefenspeicher ist groeber als das Bild
        const float slope = 3.0f * invF * (fabsf(s_rx * P.nx + s_rz * P.nz) + fabsf(s_ux * P.nx + s_uz * P.nz));
        for (int y = iy0; y < iy1; y++) {
            const float Y = (halfH - ((float)y + 0.5f)) * invF;
            const float bx = s_fx + Y * s_ux, by = s_fy + Y * s_uy, bz = s_fz + Y * s_uz;
            uint16_t* row = fb + (size_t)y * w;
            for (int x = ix0; x < ix1; x++) {
                const float X = ((float)x + 0.5f - halfW) * invF, vx = bx + X * s_rx, vy = by + X * s_ry, vz = bz + X * s_rz;
                const float den = vx * P.nx + vz * P.nz;
                if (den > -1e-5f) continue;
                const float t = wall / den, u = ((t * vx - dx) * tx + (t * vz - dz) * tz) / P.hw, v = (t * vy - dy) / P.hh;
                if (u < -1.0f || u > 1.0f || v < -1.0f || v > 1.0f) continue;
                if (frontZ(x, y, w, Z_SCALE / fmaxf(t * (0.985f - fminf(slope / -den, 0.25f)) - 0.25f, 0.9f))) continue;
                if (detail && P.look == 1 && (fabsf(u) < 0.07f || fabsf(v) < 0.08f)) continue;
                if (detail && P.look == 2 && catShape(u, v)) continue;
                const uint32_t a = (uint32_t)(power * (26.0f - 6.0f * v * v - 5.0f * u * u) + 0.5f);
                if (a) row[x] = blend565(row[x], P.col, a);
            }
        }
    }
}

// ----- Blendenflecke: Die Kamera schaut in die Sonne -----

enum class Flare { Glow, Ghost };                // weicher Schein oder Scheibchen mit hellem Rand

// Runde Flecke, erst gesammelt und dann auf allen Kernen gemalt: Der Schleier der Sonne bedeckt fast das halbe Bild.
struct FlareSpot { float cx, cy, r; int tab[129][3]; };      // tab: Abstand im Quadrat -> Zuwachs je Farbe, 1/16 Farbstufe
static FlareSpot s_spot[9];
static int s_spotCnt = 0;
static uint16_t* s_spotFb = nullptr;
static int s_spotW = 0;
static void runRows(int h, void (*rows)(int y0, int y1));    // in LuaRenderer3D.cpp

static void flareSpot(float cx, float cy, float r, const float* col, float power, Flare shape) {
    if (power < 0.012f || r < 1.0f || s_spotCnt >= 9) return;
#ifdef R3D_GPU
    if (R3dGpu::canvas()) { R3dGpu::halo(cx, cy, r, join565(col, 1.0f, 0.5f), power, shape == Flare::Glow ? 1 : 2, true); return; }
#endif
    FlareSpot& F = s_spot[s_spotCnt++];
    F.cx = cx; F.cy = cy; F.r = r;
    auto& tab = F.tab;
    for (int i = 0; i <= 128; i++) {
        const float q = sqrtf((float)i / 128.0f);
        const float v = shape == Flare::Glow ? (1.0f - q) * (1.0f - q) : (0.45f + 0.55f * smooth01(0.55f, 0.93f, q)) * (1.0f - smooth01(0.93f, 1.0f, q));
        for (int k = 0; k < 3; k++) tab[i][k] = (int)(clampRangeF(v * power * col[k], 0.0f, 1.0f) * (k == 1 ? 63.0f : 31.0f) * 16.0f);
    }
}

// Hellt auf. Wird addiert und gerastert, deshalb ohne sichtbare Stufen.
static void flareSpotRows(const FlareSpot& F, int ya, int yb) {
    static const uint8_t BAYER[4][4] = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } };
    const float cx = F.cx, cy = F.cy, r = F.r, inv = 128.0f / (r * r);
    const int w = s_spotW, x0 = (int)fmaxf(cx - r, 0.0f), x1 = (int)fminf(cx + r + 1.0f, (float)w), y0 = (int)fmaxf(cy - r, (float)ya), y1 = (int)fminf(cy + r + 1.0f, (float)yb);
    for (int y = y0; y < y1; y++) {
        const float ey = (float)y + 0.5f - cy, e2 = r * r - ey * ey;
        if (e2 <= 0.0f) continue;
        const float half = sqrtf(e2);
        const int a = (int)fmaxf(cx - half, (float)x0), b = (int)fminf(cx + half, (float)x1);
        uint16_t* row = s_spotFb + (size_t)y * w;
        const uint8_t* by = BAYER[y & 3];
        for (int x = a; x < b; x++) {
            const float ex = (float)x + 0.5f - cx;
            const int* t = F.tab[(int)((ex * ex + ey * ey) * inv) & 127];
            const int d = by[x & 3], c = row[x];
            const int R = (c >> 11) + ((t[0] + d) >> 4), G = ((c >> 5) & 63) + ((t[1] + d) >> 4), B = (c & 31) + ((t[2] + d) >> 4);
            row[x] = (uint16_t)(((R > 31 ? 31 : R) << 11) | ((G > 63 ? 63 : G) << 5) | (B > 31 ? 31 : B));
        }
    }
}

static void flareSpotsDraw(uint16_t* fb, int w, int h) {
    s_spotFb = fb; s_spotW = w;
    if (s_spotCnt > 0) runRows(h, [](int y0, int y1) { for (int i = 0; i < s_spotCnt; i++) flareSpotRows(s_spot[i], y0, y1); });
    s_spotCnt = 0;
}

// Wie viel von der Sonne ist zu sehen, 0..1? Stichproben auf der Scheibe: Baum, Haus, Bildrand und Wolken nehmen Licht weg.
static float sunSeen(int w, int h, float cx, float cy, float r) {
    const Dome& D = s_dome;
    float sum = 0.0f;
    static constexpr int N = 5;
    for (int j = 0; j < N; j++)
        for (int i = 0; i < N; i++) {
            const int x = (int)(cx + ((float)i / (N - 1) * 2.0f - 1.0f) * r), y = (int)(cy + ((float)j / (N - 1) * 2.0f - 1.0f) * r);
            if (x < 0 || y < 0 || x >= w || y >= h || frontZ(x, y, w, 0.0f)) continue;
            const float az = s_domeYaw + (float)x / (float)w * 2.0f * s_jobHalfWR / s_domeAngPx;
            const int dx = (int)floorf(az * (DOME_W / 6.2831853f)) & (DOME_W - 1);
            const int dy = (int)clampRangeF(((float)y / (float)h * 2.0f * s_jobHalfHR - (float)s_skyPanoTopY) * (float)DOME_H / (float)s_skyPanoH, 0.0f, (float)DOME_H - 1.0f);
            sum += 1.0f - 0.92f * (float)(D.px[D.front][(size_t)dy * DOME_W + dx] >> 24) * (1.0f / 255.0f);
        }
    return sum / (float)(N * N);
}

static void sunFlare(uint16_t* fb, int w, int h) {
    const Atmo& A = s_atmo;
    if (A.flare <= 0.02f || !s_dome.on || !s_dome.ready || !s_disc.on) return;
    const float sx = (float)w / (2.0f * s_jobHalfWR), sy = (float)h / (2.0f * s_jobHalfHR);
    const float cx = s_disc.x * sx, cy = s_disc.y * sy, H = (float)h;
    if (cx < -s_disc.r || cy < -s_disc.r || cx > (float)w + s_disc.r || cy > H + s_disc.r) return;
    const float seen = sunSeen(w, h, cx, cy, s_disc.r * sy * 0.9f), power = A.flare * seen;
    if (power < 0.03f) return;
    const bool full = A.level >= 2;
    float warm[3];
    for (int k = 0; k < 3; k++) warm[k] = 0.35f * A.discCol[k] + 0.65f * A.glow[k];
    if (full) flareSpot(cx, cy, H * 0.55f, warm, 0.26f * power, Flare::Glow);       // Schleier ueber dem Bild
    flareSpot(cx, cy, H * 0.15f, A.discCol, 0.60f * power, Flare::Glow);
    flareSpotsDraw(fb, w, h);
    // Strahlen: feste Winkel, ein langer waagerecht
    static const float RAY[7][2] = { { 0.02f, 0.50f }, { 0.55f, 0.20f }, { 1.05f, 0.27f }, { 1.62f, 0.22f }, { 2.10f, 0.28f }, { 2.66f, 0.18f }, { 1.33f, 0.14f } };
    for (int i = 0; i < (full ? 7 : 3); i++) {
        const float len = RAY[i][1] * H * (0.45f + 0.55f * power), c = cosf(RAY[i][0]), s = sinf(RAY[i][0]);
        const bool flat = fabsf(c) > fabsf(s);
        const int n = (int)(len * (flat ? fabsf(c) : fabsf(s)));
#ifdef R3D_GPU
        if (R3dGpu::canvas()) {                                  // zwei spitze Dreiecke, in der Mitte am hellsten
            const float mid = (0.6f + H * 0.0032f) * 0.8f;
            for (int e = -1; e <= 1; e += 2) {
                const float ex = cx + (float)e * len * c, ey = cy + (float)e * len * s;
                const float x[4] = { cx - s * mid, ex, ex, cx + s * mid }, y[4] = { cy + c * mid, ey, ey, cy - c * mid }, iz[4] = { 65534.0f, 65534.0f, 65534.0f, 65534.0f };
                const uint8_t k = (uint8_t)(0.45f * power * 255.0f), al[4] = { k, 0, 0, k };
                R3dGpu::shaded(x, y, iz, s_sunGlintCol, al, 0, false);
            }
            continue;
        }
#endif
        for (int k = -n; k <= n; k++) {
            const float q = 1.0f - fabsf((float)k) / (float)(n + 1), a = q * q * 0.62f * power;
            const float fx = cx + (flat ? (float)k : (float)k * c / s), fy = cy + (flat ? (float)k * s / c : (float)k);
            const float wide = 0.6f + q * H * 0.0032f;
            for (int j = -(int)wide - 1; j <= (int)wide + 1; j++) {
                const float across = (flat ? floorf(fy) + 0.5f - fy : floorf(fx) + 0.5f - fx) + (float)j, v = a * (1.0f - fabsf(across) / (wide + 0.5f));
                if (v < 0.05f) continue;
                const int x = (int)floorf(fx) + (flat ? 0 : j), y = (int)floorf(fy) + (flat ? j : 0);
                if (x < 0 || y < 0 || x >= w || y >= h) continue;
                uint16_t& p = fb[(size_t)y * w + x];
                p = blend565(p, s_sunGlintCol, (uint32_t)(v * 31.0f + 0.5f));
            }
        }
    }
    // Spiegelungen in der Linse: auf der Geraden von der Sonne durch die Bildmitte, je weiter aussen die Sonne, desto laenger
    struct Spot { float at, r, power, col[3]; };
    static const Spot SPOT[] = {
        { 0.62f, 0.022f, 0.30f, { 1.00f, 0.80f, 0.45f } }, { 1.38f, 0.050f, 0.15f, { 0.45f, 0.95f, 0.70f } }, { 1.78f, 0.115f, 0.10f, { 0.95f, 0.60f, 0.35f } },
        { 0.40f, 0.045f, 0.13f, { 1.00f, 0.55f, 0.40f } }, { 1.16f, 0.016f, 0.30f, { 0.55f, 0.80f, 1.00f } }, { 1.58f, 0.030f, 0.19f, { 0.70f, 0.60f, 1.00f } },
        { 2.10f, 0.070f, 0.12f, { 0.45f, 0.70f, 1.00f } },
    };
    const float mx = (float)w * 0.5f, my = H * 0.42f;
    for (int i = 0; i < (full ? 7 : 3); i++) {
        const Spot& S = SPOT[i];
        flareSpot(cx + (mx - cx) * S.at, cy + (my - cy) * S.at, S.r * H, S.col, S.power * 1.5f * power, Flare::Ghost);
    }
    flareSpotsDraw(fb, w, h);
}

static float s_dropCam[3] = {}, s_dropVel[3] = {};
static uint32_t s_dropMs = 0;

// Tropfen und Flocken sitzen in einem Kasten um die Kamera. Wer hinten hinausfaellt, kommt vorn wieder herein.
static void precipDraw(uint16_t* fb, int w, int h, float fov, float halfW, float halfH, float now) {
    const Atmo& A = s_atmo;
    const bool snow = A.snow > A.rain;
    const float amount = snow ? A.snow : A.rain;
    if (amount <= 0.02f) return;
    static constexpr float BOX[3] = { 46.0f, 24.0f, 46.0f };
    const int cnt = (int)((A.level >= 2 ? (snow ? 1100.0f : 900.0f) : 380.0f) * amount);
    const float fall = snow ? 4.2f : 38.0f, wind = snow ? 1.6f : 5.0f;
    // Bei schneller Fahrt kommen die Tropfen von vorn: Strichlaenge aus der Bewegung gegenueber der Kamera
    const float rel[3] = { wind - s_dropVel[0], -fall - s_dropVel[1], wind * 0.4f - s_dropVel[2] };
    const float expo = snow ? 0.0f : 0.024f;
    const uint16_t col = snow ? 0xFFFF : 0xE77E;
    const float perPx = (float)h / 664.0f;                                 // Striche sollen auch in Full HD zu sehen sein
    for (int i = 0; i < cnt; i++) {
        float p[3], q[3];
        const float seed[3] = { hash01(i, 1, 31u), hash01(i, 2, 31u), hash01(i, 3, 31u) };
        const float move[3] = { wind * now, -fall * (0.85f + 0.3f * seed[0]) * now, wind * 0.4f * now };
        const float cam[3] = { s_camX, s_camY, s_camZ };
        for (int k = 0; k < 3; k++) {
            float f = seed[k] + (move[k] - cam[k]) / BOX[k];
            f -= floorf(f);
            p[k] = (f - 0.5f) * BOX[k];
        }
        for (int k = 0; k < 3; k++) p[k] += (k == 1 ? 2.0f : 0.0f) + (k == 0 ? s_fx : k == 2 ? s_fz : 0.0f) * 17.0f;       // Kasten vor die Kamera
        if (snow) { p[0] += sinf(now * 1.3f + seed[1] * 40.0f) * 0.7f; p[2] += cosf(now * 1.1f + seed[2] * 40.0f) * 0.7f; }
        for (int k = 0; k < 3; k++) q[k] = p[k] - rel[k] * expo;
        const auto view = [&](const float* v, float& sx, float& sy) {
            const float z = v[0] * s_fx + v[1] * s_fy + v[2] * s_fz;
            if (z < 1.6f) return 0.0f;
            sx = halfW + fov * (v[0] * s_rx + v[1] * s_ry + v[2] * s_rz) / z; sy = halfH - fov * (v[0] * s_ux + v[1] * s_uy + v[2] * s_uz) / z;
            return z;
        };
        float ax, ay, bx, by;
        const float z = view(p, ax, ay);
        if (z <= 0.0f || ax < 1.0f || ay < 1.0f || ax >= (float)w - 3.0f || ay >= (float)h - 3.0f) continue;
        if (frontZ((int)ax, (int)ay, w, Z_SCALE / z)) continue;
        if (snow) {
            const float r = clampRangeF(0.055f * fov / z, 0.8f, 5.0f);
            const uint32_t a = (uint32_t)clampRangeF(30.0f - z * 0.45f, 8.0f, 28.0f);
            const int n = (int)ceilf(r);
#ifdef R3D_GPU
            if (R3dGpu::canvas()) { R3dGpu::glow(ax, ay, r * 1.25f, Z_SCALE / z, 1.0f, col, (uint8_t)std::min(255u, a * 9u), false); continue; }
#endif
            for (int j = -n; j <= n; j++) for (int k = -n; k <= n; k++) {
                const int X = (int)ax + k, Y = (int)ay + j;
                const float e = 1.0f - (float)(j * j + k * k) / (r * r + 0.3f);
                if (e > 0.0f && X >= 0 && Y >= 0 && X < w && Y < h) fb[(size_t)Y * w + X] = blend565(fb[(size_t)Y * w + X], col, (uint32_t)((float)a * fminf(e * 1.6f, 1.0f)));
            }
            continue;
        }
        if (view(q, bx, by) <= 0.0f) continue;
        const float dx = bx - ax, dy = by - ay, len = fminf(fmaxf(fabsf(dx), fabsf(dy)), (float)h * 0.16f);
        const int n = (int)len + 1;
        const float full = fmaxf(fmaxf(fabsf(dx), fabsf(dy)), 1.0f), ix = dx / full, iy = dy / full;
        const float a0 = clampRangeF(22.0f - z * 0.40f, 6.0f, 19.0f);
        const int wide = (int)clampRangeF(perPx * 14.0f / z + perPx * 0.55f, 1.0f, 4.0f);      // nahe Tropfen sind dicker
#ifdef R3D_GPU
        if (R3dGpu::canvas()) {
            const float ex = ax + ix * (float)n, ey = ay + iy * (float)n, hw = (float)wide * 0.5f, k = Z_SCALE / z;
            const bool lying = fabsf(ix) > fabsf(iy);
            const float ox = lying ? 0.0f : hw, oy = lying ? hw : 0.0f;
            const float x[4] = { ax - ox, ax + ox, ex + ox, ex - ox }, y[4] = { ay - oy, ay + oy, ey + oy, ey - oy }, iz4[4] = { k, k, k, k };
            const uint8_t a1 = (uint8_t)(a0 * 7.9f), a2 = (uint8_t)(a0 * 3.2f), al[4] = { a1, a1, a2, a2 };
            R3dGpu::shaded(x, y, iz4, col, al, 0, false);
            continue;
        }
#endif
        for (int s = 0; s < n; s++) {
            const int X = (int)(ax + ix * (float)s), Y = (int)(ay + iy * (float)s);
            if (X < 0 || Y < 0 || X + wide > w || Y >= h) break;
            uint16_t* c = fb + (size_t)Y * w + X;
            const uint32_t a = (uint32_t)(a0 * (1.0f - 0.6f * (float)s / (float)n));
            for (int k = 0; k < wide; k++) c[k] = blend565(c[k], col, a);
        }
    }
    if (snow || A.level < 2) return;
    // Aufschlaege: kurze Kronen an zufaelligen Bodenstellen, nur in der unteren Bildhaelfte
    const int beat = (int)(now * 22.0f);
    for (int i = 0; i < (int)(130.0f * amount); i++) {
        const int x = (int)(hash01(i, beat, 5u) * (float)(w - 8)) + 4;
        const float t = hash01(i, beat, 6u);
        const int y = (int)(halfH + (float)h * 0.02f + t * t * (float)h * 0.46f);
        if (y >= h - 4) continue;
        const float iz = (float)s_zbufHalf[(y >> s_outZShiftY) * s_zw + (x >> s_outZShiftX)];
        if (iz < 900.0f) continue;
        const int r = (int)clampRangeF(iz * fov * (0.10f / Z_SCALE), 1.0f, 4.0f);
#ifdef R3D_GPU
        if (R3dGpu::canvas()) {
            R3dGpu::rect((float)(x - r + 1), (float)y, (float)(2 * r - 1), 1.0f, 0xEF9F, 88, 65534.0f);
            R3dGpu::rect((float)(x - r), (float)(y - 1), 1.0f, 1.0f, 0xEF9F, 88, 65534.0f);
            R3dGpu::rect((float)(x + r), (float)(y - 1), 1.0f, 1.0f, 0xEF9F, 88, 65534.0f);
            continue;
        }
#endif
        for (int k = -r; k <= r; k++) {
            const int Y = y - ((k < 0 ? -k : k) >= r ? 1 : 0);
            uint16_t& c = fb[(size_t)Y * w + x + k];
            c = blend565(c, 0xEF9F, 11);
        }
    }
}

// Ringe auf nassem Boden: Neigungen einer kleinen Kachel, je Bild neu gesetzt
static constexpr int RIP = 64;
static int8_t s_ripple[RIP * RIP][2];
static bool   s_rippleOn = false;
static void rippleStep(float now) {
    const bool on = s_atmo.on && s_atmo.level >= 2 && s_atmo.rain > 0.05f;
    if (!on && !s_rippleOn) return;
    memset(s_ripple, 0, sizeof(s_ripple));
    s_rippleOn = on;
    if (!on) return;
    for (int i = 0; i < (int)(22.0f * s_atmo.rain) + 2; i++) {
        const float t = now * 2.6f + (float)i * 0.37f, age = t - floorf(t);
        const int seq = (int)floorf(t), cx = (int)(hash01(i, seq, 8u) * RIP), cy = (int)(hash01(i, seq, 9u) * RIP);
        const float r = 1.0f + age * 7.0f, amp = (1.0f - age) * 90.0f;
        const int n = 6 + (int)(r * 6.0f);
        for (int k = 0; k < n; k++) {
            const float a = (float)k * 6.2831853f / (float)n, c = cosf(a), s = sinf(a);
            int8_t* q = s_ripple[(((int)((float)cy + s * r)) & (RIP - 1)) * RIP + (((int)((float)cx + c * r)) & (RIP - 1))];
            q[0] = (int8_t)(c * amp); q[1] = (int8_t)(s * amp);
        }
    }
}
