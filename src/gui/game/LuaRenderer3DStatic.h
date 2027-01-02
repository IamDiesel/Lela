// Lola-Kart 3D · Feste Flaechen der Strecke fuer die Grafikeinheit sammeln, Teil von LuaRenderer3D.cpp (nur mit R3D_GPU)
//
// Alles Feste ausser Wasser, Lava und Edelsteinen wird einmal in Stuecke nahe beieinander liegender Flaechen sortiert. Je Fenster
// bleibt zu tun: die sichtbaren Stuecke heraussuchen (pickStatic). Den Rest rechnet LuaRenderer3DGpuStatic.h.

static constexpr int CHUNK_QUADS = 48;
struct StaticChunk { float x, y, z, rad, far; uint32_t first, count; uint8_t image; bool inside, both; float ax, ay, az, cut; uint32_t bentAt, bentCnt; };      // ax..: wohin die Flaechen zeigen, siehe pickStatic
static std::vector<R3dGpu::StaticVert> s_stVerts;
static std::vector<uint32_t>    s_stIndex;
static std::vector<StaticChunk> s_stChunks;
static std::vector<float>       s_stTrees;
static std::vector<uint16_t>    s_restRefs, s_restGlobal;      // was weiter der Prozessor rechnet, wie s_gridRefs
static int      s_restOff[GRID_CELLS + 1];
// Krumme Flaechen dicht vor der Kamera rechnet der Prozessor: Dort entscheidet erst der angeschnittene Rest, ob man sie von vorn
// sieht. VS_STATIC laesst genau dieselben weg (gleiche gerundete Mitte und Groesse).
struct BentQuad { float x, y, z, rad; uint16_t qi; };
static std::vector<BentQuad> s_stBent;
static std::vector<uint16_t> s_nearBent;
static constexpr float BENT_NEAR = Z_NEAR + 0.5f;
static uint64_t s_stKey = 0;
static R3dGpu::StaticGeo s_stGeo;
static std::vector<R3dGpu::StaticRun> s_stRuns;
static bool     s_stOn = false;                                // dieses Fenster nimmt den kurzen Weg

// Was entscheidet, welche Flaechen fest sind und welches Programm sie malt
static uint64_t staticKey() {
    uint64_t h = 1469598103934665603ull;
    const auto add = [&](uint64_t v) { h = (h ^ v) * 1099511628211ull; };
    add(s_worldRev); add((uint64_t)s_quadCnt); add(s_texMask); add(s_fxMask & (FX_SURFACE | FX_GLASS)); add((uint64_t)s_sprTexCnt);
    for (int i = 0; i < MAX_TEX; i++) add((uint64_t)s_liq[i].kind | (isHdSurface((uint8_t)(i + 1)) ? 256u : 0u));
    for (int i = 0; i < s_sprTexCnt; i++) add(s_sprTex[i] && s_sprTex[i]->rgb && s_sprTex[i]->w > 0 && s_sprTex[i]->h > 0);
    return h;
}

// 0 = Farbe oder Texturplatz, 1 + n = Bild, P_SURFACE = Belag, -1 = nicht fest
static int staticKind(const Quad3D& q, uint8_t& tex) {
    tex = q.texId;
    if ((q.glass && (s_fxMask & FX_GLASS)) || q.coat) return -1;
    if (tex >= 128) {
        const int i = tex - 128;
        if (i < s_sprTexCnt && s_sprTex[i] && s_sprTex[i]->rgb && s_sprTex[i]->w > 0 && s_sprTex[i]->h > 0) return i + 1;
        tex = 0;
    } else if (tex > 0) {
        if (!(s_texMask & (1u << (tex - 1)))) tex = 0;
        else if (s_liq[tex - 1].kind) return -1;
        else if (isHdSurface(tex)) return R3dGpu::P_SURFACE;
    }
    return 0;
}

static void surfaceAxes(const Quad3D& q, int8_t t[4], int8_t b[4]) {      // wie surfaceLight, ohne Sonne
    const float e1[3] = { q.x[1] - q.x[0], q.y[1] - q.y[0], q.z[1] - q.z[0] }, e2[3] = { q.x[2] - q.x[0], q.y[2] - q.y[0], q.z[2] - q.z[0] };
    const float du1 = q.u[1] - q.u[0], dv1 = q.v[1] - q.v[0], du2 = q.u[2] - q.u[0], dv2 = q.v[2] - q.v[0], det = du1 * dv2 - du2 * dv1;
    memset(t, 0, 4); memset(b, 0, 4);
    if (fabsf(det) < 1e-9f) return;
    const float s = det > 0.0f ? 1.0f : -1.0f;
    float T[3], B[3], tl = 0.0f, bl = 0.0f;
    for (int i = 0; i < 3; i++) { T[i] = (e1[i] * dv2 - e2[i] * dv1) * s; B[i] = (e2[i] * du1 - e1[i] * du2) * s; tl += T[i] * T[i]; bl += B[i] * B[i]; }
    if (tl < 1e-12f || bl < 1e-12f) return;
    for (int i = 0; i < 3; i++) { t[i] = (int8_t)lrintf(T[i] / sqrtf(tl) * 127.0f); b[i] = (int8_t)lrintf(B[i] / sqrtf(bl) * 127.0f); }
}

// Grobe Richtung einer Flaeche: 0 bis 5 die Achsen, 7 zweiseitig oder krumm. So zeigt ein Stueck geschlossen hierhin oder dorthin.
static bool bent(const Quad3D& q) {                               // die vierte Ecke liegt nicht in der Ebene der anderen, etwa Blaetter
    if (q.flags & 4) return false;
    const float d = (q.x[3] - q.x[0]) * q.nx + (q.y[3] - q.y[0]) * q.ny + (q.z[3] - q.z[0]) * q.nz;
    return fabsf(d) > 0.02f * q.rad * sqrtf(q.nx * q.nx + q.ny * q.ny + q.nz * q.nz);
}
// Richtung der ganzen krummen Flaeche und eine Ecke von der Mitte aus: von wo sie im Bild verkehrt herum liegt, malt auch projectQuad sie nicht
static void wholeFace(const Quad3D& q, int8_t t[4], int8_t b[4]) {
    const float a[3] = { q.x[2] - q.x[0], q.y[2] - q.y[0], q.z[2] - q.z[0] }, c[3] = { q.x[3] - q.x[1], q.y[3] - q.y[1], q.z[3] - q.z[1] };
    float n[3] = { a[1] * c[2] - a[2] * c[1], a[2] * c[0] - a[0] * c[2], a[0] * c[1] - a[1] * c[0] };
    if (n[0] * q.nx + n[1] * q.ny + n[2] * q.nz < 0.0f) for (float& k : n) k = -k;
    const float l = 127.0f / fmaxf(sqrtf(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]), 1e-12f), r = 127.0f / fmaxf(q.rad, 1e-6f);
    const float o[3] = { q.x[0] - q.cx, q.y[0] - q.cy, q.z[0] - q.cz };
    for (int i = 0; i < 3; i++) { t[i] = (int8_t)lrintf(n[i] * l); b[i] = (int8_t)lrintf(clampRangeF(o[i] * r, -127.0f, 127.0f)); }
}
static int facing(const Quad3D& q) {
    if ((q.flags & 1) || bent(q)) return 7;
    const float x = fabsf(q.nx), y = fabsf(q.ny), z = fabsf(q.nz);
    return y >= x && y >= z ? (q.ny > 0.0f ? 0 : 1) : x >= z ? (q.nx > 0.0f ? 2 : 3) : (q.nz > 0.0f ? 4 : 5);
}

static void buildStatic() {
    const uint64_t key = staticKey();
    if (key == s_stKey) return;
    s_stKey = key;
    s_stVerts.clear(); s_stIndex.clear(); s_stChunks.clear(); s_stTrees.clear(); s_stBent.clear();
    float lo[3] = { 1e9f, 1e9f, 1e9f }, hi[3] = { -1e9f, -1e9f, -1e9f };
    for (int i = 0; i < s_quadCnt; i++) {
        const float c[3] = { s_quads[i].cx, s_quads[i].cy, s_quads[i].cz };
        for (int k = 0; k < 3; k++) { lo[k] = fminf(lo[k], c[k]); hi[k] = fmaxf(hi[k], c[k]); }
    }
    R3dGpu::StaticGeo& G = s_stGeo;
    float inv[3];
    for (int k = 0; k < 3; k++) { G.org[k] = lo[k]; G.step[k] = fmaxf(hi[k] - lo[k], 1.0f) / 65535.0f; inv[k] = 1.0f / G.step[k]; }

    // Erst nach Programm und Bild, darin in Kacheln nach dem Ort
    struct Item { uint64_t key; int qi; };
    std::vector<Item> items;
    std::vector<uint8_t> fixed((size_t)s_quadCnt, 0);
    const auto spread = [](uint32_t v) { uint64_t x = v & 0xFFFFu; x = (x | x << 8) & 0x00FF00FFu; x = (x | x << 4) & 0x0F0F0F0Fu; x = (x | x << 2) & 0x33333333u; return (x | x << 1) & 0x55555555u; };
    for (int i = 0; i < s_quadCnt; i++) {
        const Quad3D& q = s_quads[i];
        uint8_t tex;
        const int kind = staticKind(q, tex);
        if (kind < 0) continue;
        fixed[(size_t)i] = 1;
        const uint64_t at = spread((uint32_t)((q.cx - lo[0]) * 0.25f)) | spread((uint32_t)((q.cz - lo[2]) * 0.25f)) << 1;
        items.push_back({ (uint64_t)kind << 40 | (uint64_t)((q.flags & FLAG_INTERIOR) != 0) << 39 | (uint64_t)(q.rad > 60.0f) << 38 | (uint64_t)facing(q) << 35 | at, i });
    }
    std::stable_sort(items.begin(), items.end(), [](const Item& a, const Item& b) { return a.key < b.key; });
    s_stVerts.reserve(items.size() * 4);
    for (size_t a = 0; a < items.size();) {
        size_t b = a;
        while (b < items.size() && b - a < (size_t)CHUNK_QUADS && items[b].key >> 35 == items[a].key >> 35) b++;
        StaticChunk c = {};
        c.first = (uint32_t)s_stIndex.size(); c.image = (uint8_t)(items[a].key >> 40); c.inside = (items[a].key >> 39 & 1) != 0; c.both = (items[a].key >> 35 & 7) == 7;
        c.bentAt = (uint32_t)s_stBent.size();
        float mn[3] = { 1e9f, 1e9f, 1e9f }, mx[3] = { -1e9f, -1e9f, -1e9f }, far2 = 0.0f;       // far2: Sichtweite der hartnaeckigsten Flaeche
        float nrm[CHUNK_QUADS][3];
        for (size_t i = a; i < b; i++) {
            const Quad3D& q = s_quads[items[i].qi];
            const float m[3] = { q.cx, q.cy, q.cz };
            for (int k = 0; k < 3; k++) { mn[k] = fminf(mn[k], m[k] - q.rad); mx[k] = fmaxf(mx[k], m[k] + q.rad); }
            far2 = fmaxf(far2, q.maxDist2 > 0.0f ? q.maxDist2 : 1e12f);
            R3dGpu::StaticVert v = {};
            uint8_t tex;
            staticKind(q, tex);
            const bool hd = c.image == R3dGpu::P_SURFACE, painted = (q.flags & FLAG_PAINTED) && tex >= 128;
            for (int k = 0; k < 3; k++) v.mid[k] = (uint16_t)clampRangeF((m[k] - lo[k]) * inv[k] + 0.5f, 0.0f, 65535.0f);
            v.mid[3] = q.maxDist2 > 0.0f ? (uint16_t)clampRangeF(sqrtf(q.maxDist2) * 16.0f, 1.0f, 65535.0f) : (uint16_t)0;
            const float nl = 32767.0f / fmaxf(sqrtf(q.nx * q.nx + q.ny * q.ny + q.nz * q.nz), 1e-12f);
            nrm[i - a][0] = q.nx * nl / 32767.0f; nrm[i - a][1] = q.ny * nl / 32767.0f; nrm[i - a][2] = q.nz * nl / 32767.0f;
            v.n[0] = (int16_t)(q.nx * nl); v.n[1] = (int16_t)(q.ny * nl); v.n[2] = (int16_t)(q.nz * nl);
            v.n[3] = (size_t)items[i].qi < s_treeOf.size() ? (int16_t)s_treeOf[(size_t)items[i].qi] : (int16_t)0;
            if (hd) surfaceAxes(q, v.t, v.b); else if (!(q.flags & 1) && bent(q)) wholeFace(q, v.t, v.b);
            v.col = q.col; v.tex = tex;
            v.flags = (uint8_t)((hd && q.ny * q.ny > 3.0f * (q.nx * q.nx + q.nz * q.nz) ? 1 : 0) | (q.flags & 1 ? 2 : 0) | (q.flags & 2 ? 4 : 0) |
                ((q.flags & 8) || (q.texId >= 128 && !(q.flags & FLAG_PAINTED)) ? 8 : 0) | (painted ? 16 : 0) | (!(q.flags & 1) && (v.n[3] || bent(q)) ? 32 : 0));       // im Wind drehen sich auch ebene Blaetter
            v.lum = painted ? q.lum : 255; v.rad = (uint8_t)clampRangeF(q.rad * 4.0f, 0.0f, 255.0f);
            if (v.flags & 32) s_stBent.push_back({ lo[0] + (float)v.mid[0] * G.step[0], lo[1] + (float)v.mid[1] * G.step[1], lo[2] + (float)v.mid[2] * G.step[2], (float)v.rad * 0.25f, (uint16_t)items[i].qi });
            const float u0 = hd ? floorf(q.u[0]) : 0.0f, v0 = hd ? floorf(q.v[0]) : 0.0f;
            const uint32_t at = (uint32_t)s_stVerts.size();
            const int nv = (q.flags & 4) ? 3 : 4;
            for (int k = 0; k < nv; k++) { v.x = q.x[k]; v.y = q.y[k]; v.z = q.z[k]; v.u = q.u[k] - u0; v.v = q.v[k] - v0; s_stVerts.push_back(v); }
            for (uint32_t k : { 0u, 1u, 2u }) s_stIndex.push_back(at + k);
            if (nv == 4) for (uint32_t k : { 0u, 2u, 3u }) s_stIndex.push_back(at + k);
        }
        c.bentCnt = (uint32_t)s_stBent.size() - c.bentAt;
        float r2 = 0.0f;
        for (int k = 0; k < 3; k++) { const float d = (mx[k] - mn[k]) * 0.5f; r2 += d * d; }
        c.x = (mn[0] + mx[0]) * 0.5f; c.y = (mn[1] + mx[1]) * 0.5f; c.z = (mn[2] + mx[2]) * 0.5f; c.rad = sqrtf(r2) + 0.5f; c.far = sqrtf(far2);
        c.count = (uint32_t)s_stIndex.size() - c.first;
        float ax[3] = {}, least = 1.0f;
        for (size_t i = a; i < b; i++) { const float* n = nrm[i - a]; for (int k = 0; k < 3; k++) ax[k] += n[k]; }
        const float al = sqrtf(ax[0] * ax[0] + ax[1] * ax[1] + ax[2] * ax[2]) + 1e-9f;
        for (int k = 0; k < 3; k++) ax[k] /= al;
        for (size_t i = a; i < b; i++) { const float* n = nrm[i - a]; least = fminf(least, n[0] * ax[0] + n[1] * ax[1] + n[2] * ax[2]); }
        c.ax = ax[0]; c.ay = ax[1]; c.az = ax[2]; c.cut = c.both || least < 0.05f ? 2.0f : sqrtf(fmaxf(1.0f - least * least, 0.0f));
        s_stChunks.push_back(c);
        a = b;
    }
    for (const Tree& t : s_trees) s_stTrees.insert(s_stTrees.end(), { t.x, t.y, t.z, t.h, t.phase, s_meshSway[t.mesh], 0.0f, 0.0f });

    s_restRefs.clear(); s_restGlobal.clear();
    for (int c = 0; c < GRID_CELLS; c++) {
        s_restOff[c] = (int)s_restRefs.size();
        for (int r = s_cellOff[c]; r < s_cellOff[c + 1] && r < s_gridRefCnt; r++) if (!fixed[(size_t)s_gridRefs[r]]) s_restRefs.push_back(s_gridRefs[r]);
    }
    s_restOff[GRID_CELLS] = (int)s_restRefs.size();
    for (int g = 0; g < s_globalCnt; g++) if (!fixed[(size_t)s_globalIdx[g]]) s_restGlobal.push_back((uint16_t)s_globalIdx[g]);
    G.verts = s_stVerts.data(); G.vertCount = s_stVerts.size();
    G.trees = s_stTrees.data(); G.treeCount = (int)s_trees.size();
    G.index = s_stIndex.data();
    G.rev++;
}

//! Sichtbare Stuecke dieses Fensters, je Bild von vorn nach hinten: was weiter hinten verdeckt ist, kostet dann fast nichts
static void pickStatic(float fovRY, bool track) {
    struct Seen { uint16_t group; float z; uint32_t at; };
    static std::vector<Seen> seen;
    seen.clear();
    s_nearBent.clear();
    const float reach = s_distScale2 > 0.0f ? sqrtf(s_distScale2) : 1e6f;
    for (size_t i = 0; track && i < s_stChunks.size(); i++) {
        const StaticChunk& c = s_stChunks[i];
        if (s_viewGroup != 1 && c.inside != (s_viewGroup == 2)) continue;
        const float dx = c.x - s_camX, dy = c.y - s_camY, dz = c.z - s_camZ, z = dx * s_fx + dy * s_fy + dz * s_fz;
        if (z + c.rad < Z_NEAR || outsideView(dx * s_rx + dy * s_ry + dz * s_rz, dx * s_ux + dy * s_uy + dz * s_uz, z, c.rad)) continue;
        const float lim = c.far * reach + c.rad;
        const float d2 = dx * dx + dy * dy + dz * dz;
        if (d2 > lim * lim) continue;
        if (c.cut < 1.5f && dx * c.ax + dy * c.ay + dz * c.az >= c.cut * sqrtf(d2) + c.rad) continue;      // zeigt ganz von der Kamera weg
        if (z - c.rad < BENT_NEAR) for (uint32_t k = c.bentAt; k < c.bentAt + c.bentCnt; k++) {
            const BentQuad& q = s_stBent[k];
            if ((q.x - s_camX) * s_fx + (q.y - s_camY) * s_fy + (q.z - s_camZ) * s_fz - q.rad < BENT_NEAR) s_nearBent.push_back(q.qi);
        }
        seen.push_back({ (uint16_t)(c.image * 2 + c.both), z - c.rad, (uint32_t)i });
    }
    std::sort(seen.begin(), seen.end(), [](const Seen& a, const Seen& b) { return a.group != b.group ? a.group < b.group : a.z < b.z; });
    s_stRuns.clear();
    for (const Seen& s : seen) { const StaticChunk& c = s_stChunks[s.at]; s_stRuns.push_back({ c.first, c.count, c.image, c.both }); }

    R3dGpu::StaticGeo& G = s_stGeo;
    G.runs = s_stRuns.data(); G.runCount = (int)s_stRuns.size();
    G.fovY = fovRY; G.texFar = TEX_FAR; G.wind = s_swayForce;
    G.fog[0] = s_fogStart; G.fog[1] = s_fogSlope; G.fog[2] = (float)s_fogMin; G.fog[3] = s_distScale2;
    const bool sun = s_sunStrength > 0.0f;
    G.day[0] = s_sunX; G.day[1] = s_sunY; G.day[2] = s_sunZ;
    G.sun[0] = sun ? s_sunX : 0.45f; G.sun[1] = sun ? s_sunY : 0.75f; G.sun[2] = sun ? s_sunZ : 0.48f;
    const float sec = (float)millis() * 0.001f;
    for (int i = 0; i < MAX_TEX; i++) {
        G.tex[i][0] = (float)(s_texAvg[i] >> 11); G.tex[i][1] = (float)((s_texAvg[i] >> 5) & 63); G.tex[i][2] = (float)(s_texAvg[i] & 31);
        G.tex[i][3] = s_surf[i].relief;
        G.shift[i][0] = fmodf(s_texScrollU[i] * sec, 1.0f); G.shift[i][1] = fmodf(s_texScrollV[i] * sec, 1.0f);
    }
}

// ===== Karts und Fahrer, siehe LuaRenderer3DGpuKart.h =====

struct KartModel { uint32_t first = 0, flat = 0, painted = 0; float rad = -1.0f; };
static std::vector<R3dGpu::KartVert> s_kaVerts;
static std::vector<uint32_t>  s_kaIndex;
static std::vector<KartModel> s_kaModels;
static std::vector<R3dGpu::KartPart> s_kaParts;
static R3dGpu::KartGeo s_kaGeo;
static uint32_t s_kaSeen = 0;

// Ein Teil beim ersten Auftritt uebersetzen, ab dann liegt es auf der Grafikeinheit
static const KartModel& kartModel(int id) {
    KartModel& M = s_kaModels[(size_t)(id - MAX_MESHES - 1)];
    if (M.rad >= 0.0f) return M;
    const MeshDef& m = s_meshes[id - 1];
    const float* V = s_meshV + (size_t)m.v0 * 3;
    const float* T = m.hasUv ? s_meshUv + (size_t)m.v0 * 2 : nullptr;
    const float* N = &s_kartNormal[(size_t)(m.v0 - MAX_MESH_VERTS) * 3];
    float r2 = 0.0f;
    M.first = (uint32_t)s_kaIndex.size();
    for (int pass = 0; pass < 2; pass++) {
        const size_t from = s_kaIndex.size();
        for (uint32_t f = 0; f < m.fCnt; f++) {
            const MeshFace& mf = s_meshF[m.f0 + f];
            const float* P = &s_kartPlane[(size_t)(m.f0 - MAX_MESH_FACES + f) * 4];
            const int nv = (mf.v[3] == 0xFFFFu) ? 3 : 4;
            bool paint = T != nullptr;
            for (int i = 0; i < nv && paint; i++) paint = T[mf.v[i] * 2] >= 0.0f;
            if (paint != (pass == 1)) continue;
            const uint32_t at = (uint32_t)s_kaVerts.size();
            const size_t face = (size_t)(m.f0 - MAX_MESH_FACES) + f;
            const uint16_t mat = face < s_kartMat.size() ? s_kartMat[face] : (uint16_t)0;
            float mid[3] = {};
            for (int i = 0; i < nv; i++) for (int k = 0; k < 3; k++) mid[k] += V[(size_t)mf.v[i] * 3 + k] / (float)nv;
            for (int i = 0; i < nv; i++) {
                const int vi = mf.v[i];
                const float* p = V + (size_t)vi * 3;
                const float* n = N + (size_t)vi * 3;
                if (n[0] * P[0] + n[1] * P[1] + n[2] * P[2] < 0.80f) n = P;         // scharfe Kante, wie placeKart
                R3dGpu::KartVert v = { p[0], p[1], p[2], paint ? T[vi * 2] : 0.0f, paint ? T[vi * 2 + 1] : 0.0f,
                    { (int16_t)lrintf(P[0] * 32767.0f), (int16_t)lrintf(P[1] * 32767.0f), (int16_t)lrintf(P[2] * 32767.0f), 0 },
                    { (int8_t)lrintf(n[0] * 127.0f), (int8_t)lrintf(n[1] * 127.0f), (int8_t)lrintf(n[2] * 127.0f), 0 }, mf.col, mat, { mid[0], mid[1], mid[2] } };
                s_kaVerts.push_back(v);
                r2 = fmaxf(r2, p[0] * p[0] + p[1] * p[1] + p[2] * p[2]);
            }
            for (uint32_t k : { 0u, 1u, 2u }) s_kaIndex.push_back(at + k);
            if (nv == 4) for (uint32_t k : { 0u, 2u, 3u }) s_kaIndex.push_back(at + k);
        }
        (pass ? M.painted : M.flat) = (uint32_t)(s_kaIndex.size() - from);
    }
    M.rad = sqrtf(r2);
    return M;
}

//! Alle Teile dieses Fensters uebergeben. false: zu viele, dann rechnet sie placeKart.
static bool pickKarts(size_t most = (size_t)R3dGpu::KART_PARTS) {
    R3dGpu::KartGeo& G = s_kaGeo;
    s_kaParts.clear();
    if (s_kaSeen != s_kartRev) {
        s_kaSeen = s_kartRev;
        s_kaVerts.clear(); s_kaIndex.clear(); s_kaModels.clear();
        G.epoch++;
    }
    if (s_kaModels.size() < (size_t)s_kartCnt) s_kaModels.resize((size_t)s_kartCnt);
    if (s_kartInst.size() > most) { G.partCount = 0; return false; }
    for (const KartInst& k : s_kartInst) {
        const KartModel& M = kartModel(k.id);
        const float sy = sinf(k.yaw), cy = cosf(k.yaw), sp = sinf(k.pitch), cp = cosf(k.pitch), sr = sinf(k.roll), cr = cosf(k.roll), s = k.scale;
        const float strength = (k.shade > 0.0f) ? k.shade : 0.40f, dx = k.x - s_camX, dy = k.y - s_camY, dz = k.z - s_camZ;
        const float d2 = dx * dx + dz * dz;
        const bool coat = s_meshes[k.id - 1].coat && (s_fxMask & FX_COAT) && d2 < COAT_FAR * COAT_FAR;
        const int look = (s_fxMask & FX_COAT) && d2 < 70.0f * 70.0f ? k.look : 0;              // weiter weg sieht man den Unterschied nicht mehr
        const float z = dx * s_fx + dy * s_fy + dz * s_fz, rad = M.rad * s + 0.05f;
        R3dGpu::KartPart p = { { (cy * cr + sy * sp * sr) * s, (-cy * sr + sy * sp * cr) * s, sy * cp * s, k.x,
                                 cp * sr * s, cp * cr * s, -sp * s, k.y,
                                 (-sy * cr + cy * sp * sr) * s, (sy * sr + cy * sp * cr) * s, cy * cp * s, k.z,
                                 strength, (coat ? 1.0f : 0.0f) + 2.0f * (float)look, strength >= PAINT_SHADE ? 1.0f : 0.0f, s },
            M.first, M.flat, M.painted, rad, k.paintTex >= 128 ? k.paintTex - 127 : 0,
            z + rad >= Z_NEAR && !outsideView(dx * s_rx + dy * s_ry + dz * s_rz, dx * s_ux + dy * s_uy + dz * s_uz, z, rad) };
        s_kaParts.push_back(p);
    }
    G.verts = s_kaVerts.data(); G.vertCount = s_kaVerts.size();
    G.index = s_kaIndex.data(); G.indexCount = s_kaIndex.size();
    G.parts = s_kaParts.data(); G.partCount = (int)s_kaParts.size();
    G.looks = s_kartLook[0];
    return true;
}
