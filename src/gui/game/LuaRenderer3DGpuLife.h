// Lola-Kart 3D · Grafikeinheit: Was Fell, Gras und Baeume vom Zeichner wissen muessen (eingebunden von LuaRenderer3D.cpp)
//
// Gezeichnet wird in LuaRenderer3DGpuFur.h und LuaRenderer3DGpuGrass.h. Hier steht, welche Flaechen Fell tragen, wo Gras waechst
// und wie sich Baeume biegen. Mit "Prozessor" ist nichts davon aktiv, die Strecke bleibt dieselbe.
#pragma once

// ===== Fell =====

//! Fell auf ein Teil der 3D-Karts: auf alle bemalten Flaechen und auf einfarbige, deren Farbe in cols steht.
//! face = true: vorn (+z) kurz, damit das Gesicht zu sehen bleibt
void setMeshFur(int id, float length, bool face, const uint16_t* cols, int colCnt) {
    if (id <= MAX_MESHES || !meshOk(id)) return;
    const MeshDef& m = s_meshes[id - 1];
    const float* V = s_meshV + (size_t)m.v0 * 3;
    const float* T = m.hasUv ? s_meshUv + (size_t)m.v0 * 2 : nullptr;
    const float* P = &s_kartPlane[(size_t)(m.f0 - MAX_MESH_FACES) * 4];
    struct Sum { float n[3]; };
    std::map<std::array<int, 3>, Sum> sums;                  // Punkte an derselben Stelle teilen sich die Richtung, sonst klafft das Fell
    const auto key = [&](int v) { return std::array<int, 3>{ (int)lrintf(V[v * 3] * 500.0f), (int)lrintf(V[v * 3 + 1] * 500.0f), (int)lrintf(V[v * 3 + 2] * 500.0f) }; };
    std::vector<int> use;
    for (int f = 0; f < (int)m.fCnt; f++) {
        const MeshFace& q = s_meshF[m.f0 + f];
        bool painted = T != nullptr;
        for (int k = 0; painted && k < 4; k++) if (q.v[k] != 0xFFFFu && T[q.v[k] * 2] < 0.0f) painted = false;
        bool ok = painted;
        for (int c = 0; !ok && c < colCnt; c++) ok = cols[c] == q.col;
        if (!ok) continue;
        use.push_back(painted ? f : ~f);
        for (int k = 0; k < 4; k++) if (q.v[k] != 0xFFFFu) { Sum& s = sums[key(q.v[k])]; for (int i = 0; i < 3; i++) s.n[i] += P[f * 4 + i]; }
    }
    std::vector<R3dGpu::FurVert> out;
    for (int u : use) {
        const int f = u < 0 ? ~u : u;
        const MeshFace& q = s_meshF[m.f0 + f];
        static const int ORDER[6] = { 0, 1, 2, 0, 2, 3 };
        for (int k = 0; k < (q.v[3] == 0xFFFFu ? 3 : 6); k++) {
            const int v = q.v[ORDER[k]];
            const float* n = sums[key(v)].n;
            const float l = fmaxf(sqrtf(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]), 1e-6f);
            const float front = face ? clampRangeF((n[2] / l - 0.05f) * 1.8f, 0.0f, 1.0f) : 0.0f;
            out.push_back({ V[v * 3], V[v * 3 + 1], V[v * 3 + 2], u < 0 ? -1.0f : T[v * 2], u < 0 ? 0.0f : T[v * 2 + 1],
                { (int8_t)(n[0] / l * 127.0f), (int8_t)(n[1] / l * 127.0f), (int8_t)(n[2] / l * 127.0f), (int8_t)(127.0f * (1.0f - 0.82f * front)) },
                { (uint8_t)((q.col >> 11) * 255 / 31), (uint8_t)(((q.col >> 5) & 63) * 255 / 63), (uint8_t)((q.col & 31) * 255 / 31), 255 } });
        }
    }
    R3dGpu::furDefine(id, std::move(out), length);
}

//! Alle Teile mit Fell dieses Bildes vormerken, sie kommen nach den Flaechen (drawFur)
static void pushFur() {
    const float sun[3] = { s_sunX, s_sunY, s_sunZ };
    R3dGpu::furLight(sun);
    for (const KartInst& k : s_kartInst) {
        if (!R3dGpu::furHas(k.id)) continue;
        const float sy = sinf(k.yaw), cy = cosf(k.yaw), sp = sinf(k.pitch), cp = cosf(k.pitch), sr = sinf(k.roll), cr = cosf(k.roll), s = k.scale;
        const float strength = k.shade > 0.0f ? k.shade : 0.40f;
        R3dGpu::furPush({ k.id, { (cy * cr + sy * sp * sr) * s, (-cy * sr + sy * sp * cr) * s, sy * cp * s, cp * sr * s, cp * cr * s, -sp * s,
            (-sy * cr + cy * sp * sr) * s, (sy * sr + cy * sp * cr) * s, cy * cp * s }, { k.x, k.y, k.z }, strength, strength >= PAINT_SHADE,
            k.paintTex >= 128 ? s_sprTex[k.paintTex - 128] : nullptr });
    }
}

// ===== Baeume: feste Modelle der Strecke, die sich im Wind biegen =====

struct Tree { float x, y, z, h, phase; int mesh; };
static std::vector<Tree>     s_trees;
static std::vector<uint16_t> s_treeOf;                  // je fester Flaeche: Baum + 1, 0 = steht still
static float s_meshSway[MAX_MESHES + 1] = {};           // wie biegsam das Modell ist, 1 = Palme
static float s_swayForce = 0.0f;

void setMeshSway(int id, float force) { if (id >= 1 && id <= MAX_MESHES) s_meshSway[id] = force; }

static void plantTree(int mesh, int first, int count, float x, float y, float z, float h) {
    if (mesh < 1 || mesh > MAX_MESHES || s_meshSway[mesh] <= 0.0f || s_trees.size() >= 65000) return;
    s_trees.push_back({ x, y, z, h, x * 0.13f + z * 0.07f, mesh });
    s_treeOf.resize((size_t)(first + count), 0);
    for (int i = 0; i < count; i++) s_treeOf[(size_t)(first + i)] = (uint16_t)s_trees.size();
}

//! Flaeche eines Baums im Wind. Unten steht er fest, oben biegt er sich, was weit vom Stamm haengt, wippt dazu auf und ab
static bool swayQuad(int qi, Quad3D& out) {
    if (s_swayForce <= 0.0f || (size_t)qi >= s_treeOf.size() || !s_treeOf[(size_t)qi]) return false;
    const Tree& t = s_trees[s_treeOf[(size_t)qi] - 1u];
    const float dx = t.x - s_camX, dz = t.z - s_camZ;
    if (dx * dx + dz * dz > 130.0f * 130.0f) return false;
    out = s_quads[qi];
    const float force = s_swayForce * s_meshSway[t.mesh], now = R3dGpu::lifeClock();
    const float gust = 0.55f + 0.45f * sinf(now * 0.63f + t.phase), lean = t.h * force * (0.022f + 0.034f * gust * sinf(now * 1.35f + t.phase * 2.0f));
    for (int i = 0; i < 4; i++) {
        const float k = clampRangeF((out.y[i] - t.y) / t.h, 0.0f, 1.3f), off = lean * k * k, rx = out.x[i] - t.x, rz = out.z[i] - t.z;
        const float r = sqrtf(rx * rx + rz * rz);
        out.x[i] += off * 0.87f;
        out.z[i] += off * 0.49f;
        out.y[i] += force * 0.075f * r * k * sinf(now * 2.6f + t.phase + (rx - rz) * 5.0f / t.h) * (0.5f + 0.5f * gust);
    }
    return true;
}

// ===== Gras =====

static std::unordered_map<int64_t, std::vector<int>> s_meadow;    // Feld -> Flaechen, die nach oben zeigen
static bool  s_meadowReady = false, s_meadowAny = false;
static int   s_meadowQuads = 0;
static float s_grassDense = 0.0f;                                 // Bueschel je Quadratmeter

static int64_t meadowKey(int cx, int cz) { return ((int64_t)cx << 32) ^ (uint32_t)cz; }
static bool grassy(const Quad3D& q) {
    return q.texId >= 1 && q.texId <= MAX_TEX && s_surf[q.texId - 1].kind == SURF_GRASS && s_surf[q.texId - 1].relief < 1.35f && !(q.flags & FLAG_INTERIOR);
}

static void lifeClear() {
    s_trees.clear();
    s_treeOf.clear();
    s_meadow.clear();
    s_meadowReady = s_meadowAny = false;
    R3dGpu::grassClear();
}

static void mapMeadow() {
    s_meadow.clear();
    R3dGpu::grassClear();
    s_meadowReady = true;
    s_meadowQuads = s_quadCnt;
    s_meadowAny = false;
    for (int qi = 0; qi < s_quadCnt && !s_meadowAny; qi++) s_meadowAny = grassy(s_quads[qi]);
    for (int qi = 0; qi < s_quadCnt; qi++) {
        const Quad3D& q = s_quads[qi];
        const float n = sqrtf(q.nx * q.nx + q.ny * q.ny + q.nz * q.nz);
        if (fabsf(q.ny) < 0.55f * n || (qi < (int)s_treeOf.size() && s_treeOf[(size_t)qi])) continue;
        float x0 = q.x[0], x1 = x0, z0 = q.z[0], z1 = z0;
        for (int i = 1; i < 4; i++) { x0 = fminf(x0, q.x[i]); x1 = fmaxf(x1, q.x[i]); z0 = fminf(z0, q.z[i]); z1 = fmaxf(z1, q.z[i]); }
        const float C = R3dGpu::GRASS_CELL;
        const int a0 = (int)floorf((x0 - 0.3f) / C), a1 = (int)floorf((x1 + 0.3f) / C), b0 = (int)floorf((z0 - 0.3f) / C), b1 = (int)floorf((z1 + 0.3f) / C);
        for (int b = b0; b <= b1; b++) for (int a = a0; a <= a1; a++) s_meadow[meadowKey(a, b)].push_back(qi);
    }
}

//! Liegt (x, z) auf der Flaeche? Dann steht ihre Hoehe dort in y
static bool heightOn(const Quad3D& q, float x, float z, float& y) {
    for (int t = 0; t < ((q.flags & 4) ? 1 : 2); t++) {
        const int a = 0, b = 1 + t, c = 2 + t;
        const float d = (q.z[b] - q.z[c]) * (q.x[a] - q.x[c]) + (q.x[c] - q.x[b]) * (q.z[a] - q.z[c]);
        if (fabsf(d) < 1e-6f) continue;
        const float u = ((q.z[b] - q.z[c]) * (x - q.x[c]) + (q.x[c] - q.x[b]) * (z - q.z[c])) / d;
        const float v = ((q.z[c] - q.z[a]) * (x - q.x[c]) + (q.x[a] - q.x[c]) * (z - q.z[c])) / d;
        if (u < 0.0f || v < 0.0f || u + v > 1.0f) continue;
        y = u * q.y[a] + v * q.y[b] + (1.0f - u - v) * q.y[c];
        return true;
    }
    return false;
}

// ===== Untergrund =====

static uint8_t s_ground[MAX_TEX + 1] = {};                // je Textur: Nummer des Untergrunds (render/ground_cover.lua), 0 = unbekannt. Platz 0: einfarbige Flaechen
static constexpr uint8_t GROUND_WATER = 1;

void setTexGround(int slot, int code) { if (slot >= 0 && slot <= MAX_TEX) s_ground[slot] = (uint8_t)code; }

//! Worauf steht ein Kart bei (x, y, z)? Nummer der obersten bekannten Flaeche unter ihm, 0 = keine. waterY: Spiegel des Wassers, das dort
//! ueber dem Boden steht, sonst -1e9. Liegt das Wasser unter der Fahrbahn (Bruecke, Steg), zaehlt es nicht.
//! Einfarbige Flaechen sind auch Linien und Felder auf der Fahrbahn, darum geht eine Textur vor. Was das Bild gerade weglaesst
//! (setViewGroup: abgelassenes Becken, Mauer, die noch steht), zaehlt nur, wenn sonst nichts da ist, Wasser dann gar nicht.
int groundAt(float x, float y, float z, float& waterY) {
    waterY = -1e9f;
    if (!s_meadowReady || s_meadowQuads != s_quadCnt) mapMeadow();
    const auto it = s_meadow.find(meadowKey((int)floorf(x / R3dGpu::GRASS_CELL), (int)floorf(z / R3dGpu::GRASS_CELL)));
    if (it == s_meadow.end()) return 0;
    enum { TEXTURED, PLAIN, HIDDEN, KINDS };
    float top[KINDS] = { -1e9f, -1e9f, -1e9f }, h;
    int code[KINDS] = {};
    for (int qi : it->second) {
        const Quad3D& q = s_quads[qi];
        const int c = q.texId <= MAX_TEX ? s_ground[q.texId] : 0;
        if ((c == 0 && q.texId != 0) || !heightOn(q, x, z, h)) continue;
        const bool hidden = s_viewGroup != 1 && ((q.flags & FLAG_INTERIOR) != 0) != (s_viewGroup == 2);
        if (c == GROUND_WATER) {
            if (!hidden && h > y - 1.1f && h < y + 2.0f) waterY = fmaxf(waterY, h);
            continue;
        }
        const int k = hidden ? HIDDEN : q.texId == 0 ? PLAIN : TEXTURED;
        if (h > y - 1.3f && h < y + 0.6f && h > top[k]) { top[k] = h; code[k] = c; }
    }
    if (waterY < fmaxf(top[TEXTURED], top[PLAIN]) - 0.05f) waterY = -1e9f;
    return code[TEXTURED] ? code[TEXTURED] : code[PLAIN] ? code[PLAIN] : code[HIDDEN];
}

static void growCell(int cx, int cz, std::vector<R3dGpu::GrassTuft>& out) {
    out.clear();
    const auto it = s_meadow.find(meadowKey(cx, cz));
    if (it == s_meadow.end()) return;
    bool any = false;
    for (int qi : it->second) any = any || grassy(s_quads[qi]);
    if (!any) return;
    uint32_t seed = (uint32_t)(cx * 73856093) ^ (uint32_t)(cz * 19349663) ^ 0x9E3779B9u;
    const auto rnd = [&]() { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return (float)(seed >> 8) / 16777216.0f; };
    // Umriss je Flaeche: So faellt fast alles weg, bevor gerechnet wird
    struct Box { const Quad3D* q; float x0, x1, z0, z1; bool grass; };
    static std::vector<Box> boxes;
    boxes.clear();
    for (int qi : it->second) {
        const Quad3D& q = s_quads[qi];
        Box b = { &q, q.x[0], q.x[0], q.z[0], q.z[0], grassy(q) };
        for (int i = 1; i < 4; i++) { b.x0 = fminf(b.x0, q.x[i]); b.x1 = fmaxf(b.x1, q.x[i]); b.z0 = fminf(b.z0, q.z[i]); b.z1 = fmaxf(b.z1, q.z[i]); }
        boxes.push_back(b);
    }
    const auto inside = [](const Box& b, float x, float z, float rim) { return x >= b.x0 - rim && x <= b.x1 + rim && z >= b.z0 - rim && z <= b.z1 + rim; };
    const float C = R3dGpu::GRASS_CELL;
    for (int n = (int)(C * C * s_grassDense); n > 0; n--) {
        const float x = ((float)cx + rnd()) * C, z = ((float)cz + rnd()) * C;
        float y = -1e9f, h;
        const Quad3D* on = nullptr;
        for (const Box& b : boxes) if (b.grass && inside(b, x, z, 0.0f) && heightOn(*b.q, x, z, h) && h > y) { y = h; on = b.q; }
        if (!on) continue;
        // Fahrbahn, Platten und alles andere, was knapp ueber dem Rasen liegt, bleibt frei, mit etwas Rand
        bool clear = true;
        for (const Box& b : boxes) {
            if (b.grass || !inside(b, x, z, 0.35f)) continue;
            for (int k = 0; clear && k < 5; k++) {
                const float ox = k == 1 ? 0.35f : k == 2 ? -0.35f : 0.0f, oz = k == 3 ? 0.35f : k == 4 ? -0.35f : 0.0f;
                if (heightOn(*b.q, x + ox, z + oz, h) && h > y - 0.06f && h < y + 1.6f) clear = false;
            }
            if (!clear) break;
        }
        if (!clear) continue;
        const uint16_t c = s_texAvg[on->texId - 1];
        R3dGpu::GrassTuft t;
        t.at[0] = x; t.at[1] = y; t.at[2] = z;
        for (int i = 0; i < 4; i++) t.rnd[i] = (uint8_t)(rnd() * 255.0f);
        t.col[0] = (uint8_t)((c >> 11) * 255 / 31); t.col[1] = (uint8_t)(((c >> 5) & 63) * 255 / 63); t.col[2] = (uint8_t)((c & 31) * 255 / 31); t.col[3] = 255;
        out.push_back(t);
    }
}

//! Vor jedem Bild: neue Felder in Sicht bepflanzen, hoechstens drei je Bild
static void growGrass() {
    if (!R3dGpu::grassOn() || s_onlyMeshes) return;
    if (!s_meadowReady || s_meadowQuads != s_quadCnt) mapMeadow();
    if (!s_meadowAny) return;
    static std::vector<R3dGpu::GrassTuft> tufts;
    int cx, cz;
    for (int i = 0; i < 3 && R3dGpu::grassWanted(cx, cz); i++) { growCell(cx, cz, tufts); R3dGpu::grassPut(cx, cz, tufts.data(), (int)tufts.size()); }
}

//! level 0 = still, 1 = lichtes Gras, 2 = dichtes Gras; high: Hoehe der Halme in Metern
void setSway(int level, float high) {
    const float dense = level >= 2 ? 6.0f : 2.5f;
    if (dense != s_grassDense) { s_grassDense = dense; R3dGpu::grassClear(); }
    s_swayForce = level > 0 ? 1.0f : 0.0f;
    R3dGpu::grassSet(level > 0 && high > 0.0f, high, level >= 2 ? 44.0f : 28.0f);
}
