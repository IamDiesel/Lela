// Lola-Kart 3D · Grafikeinheit: Gras (eingebunden von LuaRenderer3DGpu.cpp)
//
// Bueschel aus je vier Halmen stehen in Feldern von GRASS_CELL Metern. Wo welche wachsen, rechnet LuaRenderer3DGpuLife.h einmal
// je Feld aus, sobald es in Sicht kommt. Wiegen im Wind und Ausweichen vor den Karts rechnet die Grafikeinheit jedes Bild selbst.
#pragma once

struct GrassCell { int cx, cz, count; float y; GLuint vbo, vao; uint32_t used; std::vector<GrassTuft> fresh; };
static std::vector<GrassCell> s_grass;
static std::vector<std::pair<GLuint, GLuint>> s_grassOld;
static bool   s_grassOn = false, s_grassBad = false;
static float  s_grassHigh = 0.3f, s_grassFar = 30.0f;
static uint32_t s_grassFrame = 0;
static float  s_brush[16][4];
static int    s_brushCnt = 0;
static GLuint s_progGrass = 0;
static WorldLoc s_grassLoc;
static GLint  s_uGrassTime, s_uGrassHigh, s_uGrassFar, s_uGrassVerts, s_uGrassBrush, s_uGrassBrushes, s_uGrassWind, s_uGrassWide;

static const char* VS_GRASS = R"(
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in mediump vec4 aRnd;            // Drehung, Hoehe, Helligkeit, Neigung
layout(location = 2) in mediump vec4 aCol;
uniform highp float uTime, uHigh, uFar, uWide;
uniform highp vec2 uWind;
uniform int uVerts, uBrushes;                         // Ecken je Halm: 9 nah, 3 fern; uWide: weniger Halme sind dafuer breiter
uniform highp vec4 uBrush[16];                        // Kart: Ort, Kraft
out mediump vec3 vCol;
void main() {
    int blade = gl_VertexID / uVerts, k = gl_VertexID % uVerts;
    highp float t, side;
    if (uVerts == 3) { t = k == 2 ? 1.0 : 0.0; side = k == 0 ? -1.0 : k == 1 ? 1.0 : 0.0; }
    else {
        bool right = k == 1 || k == 3 || k == 5 || k == 7;
        t = k < 2 || k == 4 ? 0.0 : k == 8 ? 1.0 : 0.55;
        side = k == 8 ? 0.0 : right ? 1.0 : -1.0;     // 0 1 3 | 4 3 2 | 6 7 8
        if (k == 2 || k == 6) t = 0.55;
        if (k == 3 || k == 5 || k == 7) t = 0.55;
        if (t > 0.5 && k != 8) side *= 0.72;
    }
    highp float yaw = aRnd.x * 6.2832 + float(blade) * 1.7, far = distance(aPos, uCam);
    highp float h = uHigh * (0.55 + 0.75 * aRnd.y) * (blade == 0 ? 1.0 : 0.78) * (1.0 - smoothstep(uFar * 0.72, uFar, far));
    highp vec2 dir = vec2(cos(yaw), sin(yaw));
    // Boeen laufen sichtbar ueber die Wiese, dazu zittert jeder Halm fuer sich
    highp float gust = sin(dot(aPos.xz, uWind) * 0.42 - uTime * 2.1) * 0.5 + 0.5;
    highp vec2 bend = dir * (0.22 + 0.35 * aRnd.w) + uWind * (0.12 + 0.55 * gust * gust) + 0.07 * vec2(sin(uTime * 5.3 + aRnd.x * 40.0), cos(uTime * 4.7 + aRnd.w * 50.0));
    highp float flat_ = 0.0;
    for (int i = 0; i < uBrushes; i++) {
        highp vec3 d = aPos - uBrush[i].xyz;
        if (abs(d.y) > 2.0) continue;
        highp float l = length(d.xz), p = uBrush[i].w * (1.0 - smoothstep(1.1, 2.9, l));
        bend += d.xz / max(l, 0.05) * p * 1.9;
        flat_ = max(flat_, p);
    }
    h *= 1.0 - 0.72 * flat_;
    highp float reach = length(bend);
    bend *= 1.0 / sqrt(1.0 + reach * reach * 0.6);
    highp vec2 w2 = aPos.xz + dir * 0.10 * float(blade) + vec2(-dir.y, dir.x) * side * (uVerts == 3 ? 0.085 : 0.060) * uWide + bend * h * t * t;
    gl_Position = place(vec3(w2.x, aPos.y - 0.03 + h * t * (1.0 - 0.22 * t * min(reach, 1.5)), w2.y));
    vCol = min(aCol.rgb * (0.78 + 0.46 * t) * (0.90 + 0.22 * aRnd.z) * (0.95 + 0.14 * gust * t), vec3(1.0));
})";

static const char* FS_GRASS = "#version 300 es\n" LIFE_MAT R"(precision mediump float;
in vec3 vCol;
layout(location = 0) out vec4 oCol;
layout(location = 1) out vec4 oMat;
void main() { oCol = vec4(vCol, 1.0); oMat = LIFE_MAT; }
)";

void grassSet(bool on, float high, float farDist) { s_grassOn = on; s_grassHigh = high; s_grassFar = farDist; }
bool grassOn() { return s_grassOn && !s_grassBad; }
void grassBrush(const float at[3], float force) {
    if (!at) { s_brushCnt = 0; return; }
    if (s_brushCnt < 16) { float* b = s_brush[s_brushCnt++]; b[0] = at[0]; b[1] = at[1]; b[2] = at[2]; b[3] = force; }
}
void grassClear() {
    for (auto& c : s_grass) if (c.vbo) s_grassOld.push_back({ c.vbo, c.vao });
    s_grass.clear();
}

//! Welches Feld in Sicht fehlt noch? Das naechste zuerst, false: alles da
bool grassWanted(int& cx, int& cz) {
    if (!grassOn()) return false;
    const int R = (int)(s_grassFar / GRASS_CELL) + 1;
    const int ox = (int)floorf(s_view.cam[0] / GRASS_CELL), oz = (int)floorf(s_view.cam[2] / GRASS_CELL);
    float best = 1e9f;
    for (int z = oz - R; z <= oz + R; z++) for (int x = ox - R; x <= ox + R; x++) {
        const float dx = (x + 0.5f) * GRASS_CELL - s_view.cam[0], dz = (z + 0.5f) * GRASS_CELL - s_view.cam[2], d = sqrtf(dx * dx + dz * dz);
        if (d > s_grassFar + GRASS_CELL || d >= best || (d > GRASS_CELL * 1.5f && dx * s_view.fwd[0] + dz * s_view.fwd[2] < 0.0f)) continue;
        bool have = false;
        for (const auto& c : s_grass) if (c.cx == x && c.cz == z) { have = true; break; }
        if (!have) { best = d; cx = x; cz = z; }
    }
    return best < 1e9f;
}

void grassPut(int cx, int cz, const GrassTuft* t, int n) {
    if (s_grass.size() >= 260) {                              // am laengsten nicht gesehen: weg damit
        size_t old = 0;
        for (size_t i = 1; i < s_grass.size(); i++) if (s_grass[i].used < s_grass[old].used) old = i;
        if (s_grass[old].vbo) s_grassOld.push_back({ s_grass[old].vbo, s_grass[old].vao });
        s_grass.erase(s_grass.begin() + (long)old);
    }
    GrassCell c = { cx, cz, n, 0.0f, 0, 0, s_grassFrame, std::vector<GrassTuft>(t, t + n) };
    for (int i = 0; i < n; i++) c.y += t[i].at[1] / (float)n;
    s_grass.push_back(std::move(c));
}

static void uploadGrass(GrassCell& c) {
    glGenVertexArrays(1, &c.vao);
    glGenBuffers(1, &c.vbo);
    glBindVertexArray(c.vao);
    glBindBuffer(GL_ARRAY_BUFFER, c.vbo);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)((size_t)c.count * sizeof(GrassTuft)), c.fresh.data(), GL_STATIC_DRAW);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(GrassTuft), (const void*)offsetof(GrassTuft, at));
    glVertexAttribPointer(1, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(GrassTuft), (const void*)offsetof(GrassTuft, rnd));
    glVertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(GrassTuft), (const void*)offsetof(GrassTuft, col));
    for (int a = 0; a < 3; a++) { glEnableVertexAttribArray(a); glVertexAttribDivisor(a, 1); }
    glBindVertexArray(0);
    std::vector<GrassTuft>().swap(c.fresh);
}

static bool setupGrass() {
    s_progGrass = program((std::string("#version 300 es\n") + GLSL_WORLD + VS_GRASS).c_str(), FS_GRASS);
    if (!s_progGrass) return false;
    s_grassLoc = worldLoc(s_progGrass);
    const auto at = [](const char* n) { return glGetUniformLocation(s_progGrass, n); };
    s_uGrassTime = at("uTime"); s_uGrassHigh = at("uHigh"); s_uGrassFar = at("uFar"); s_uGrassVerts = at("uVerts");
    s_uGrassBrush = at("uBrush"); s_uGrassBrushes = at("uBrushes"); s_uGrassWind = at("uWind"); s_uGrassWide = at("uWide");
    return true;
}

static void drawGrass() {
    for (auto& o : s_grassOld) { glDeleteBuffers(1, &o.first); glDeleteVertexArrays(1, &o.second); }
    s_grassOld.clear();
    if (!grassOn() || s_grass.empty()) return;
    if (!s_progGrass && !setupGrass()) { s_grassBad = true; return; }
    s_grassFrame++;
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_GREATER);
    glDepthMask(GL_TRUE);
    glDisable(GL_BLEND);
    glUseProgram(s_progGrass);
    setWorld(s_grassLoc);
    glUniform1f(s_uGrassTime, s_moteClock);
    glUniform1f(s_uGrassHigh, s_grassHigh);
    glUniform1f(s_uGrassFar, s_grassFar);
    glUniform2f(s_uGrassWind, 0.87f, 0.49f);
    if (s_brushCnt) glUniform4fv(s_uGrassBrush, s_brushCnt, &s_brush[0][0]);
    const float tanX = 0.5f * (float)s_cell.w / s_view.fov;
    for (auto& c : s_grass) {
        const float dx = (c.cx + 0.5f) * GRASS_CELL - s_view.cam[0], dz = (c.cz + 0.5f) * GRASS_CELL - s_view.cam[2], dy = c.y - s_view.cam[1];
        const float d = sqrtf(dx * dx + dz * dz), r = GRASS_CELL * 0.75f;
        if (d > s_grassFar + r) continue;
        c.used = s_grassFrame;
        if (c.count == 0) continue;
        const float z = dx * s_view.fwd[0] + dy * s_view.fwd[1] + dz * s_view.fwd[2], x = dx * s_view.right[0] + dy * s_view.right[1] + dz * s_view.right[2];
        if (z < -r || fabsf(x) > (z + r) * tanX + r * 1.5f) continue;
        if (!c.vbo) uploadGrass(c);
        // Nah gebogene Halme, dahinter ein Dreieck je Halm, ganz hinten nur zwei Halme je Bueschel. Mit der Entfernung stehen
        // gleitend weniger Bueschel da (ihre Reihenfolge ist zufaellig), dafuer werden die Halme breiter.
        const bool close = d < 13.0f, distant = d > 26.0f;
        const float part = fminf(1.0f, fmaxf(0.34f, 1.15f - d * 0.021f));
        glUniform1i(s_uGrassVerts, close ? 9 : 3);
        glUniform1f(s_uGrassWide, (distant ? 1.35f : 1.0f) / sqrtf(part));
        // Nur Felder, in denen ein Kart steht, muessen den Karts ausweichen
        bool touched = false;
        for (int i = 0; i < s_brushCnt && !touched; i++) {
            touched = fabsf(s_brush[i][0] - s_view.cam[0] - dx) < GRASS_CELL * 0.5f + 3.0f && fabsf(s_brush[i][2] - s_view.cam[2] - dz) < GRASS_CELL * 0.5f + 3.0f;
        }
        glUniform1i(s_uGrassBrushes, touched ? s_brushCnt : 0);
        glBindVertexArray(c.vao);
        glDrawArraysInstanced(GL_TRIANGLES, 0, close ? 36 : distant ? 6 : 12, (GLsizei)ceilf((float)c.count * part));
    }
}
