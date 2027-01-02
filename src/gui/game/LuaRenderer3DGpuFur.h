// Lola-Kart 3D · Grafikeinheit: Flauschfell (eingebunden von LuaRenderer3DGpu.cpp)
//
// Ueber ein Teil der Figur legen sich mehrere duenne Schalen, jede etwas weiter aussen. In jeder bleibt nur stehen, wo ein Haar
// ist, und nach aussen werden es weniger. Farbe und Zeichnung kommen Punkt fuer Punkt von der Flaeche darunter: Lolas Streifen
// bleiben Lolas Streifen. Im Gesicht ist das Fell kurz, damit Augen und Nase zu erkennen sind. Wer Fell hat: render/kart3d.lua
#pragma once

struct FurMesh { std::vector<FurVert> v; float length = 0.0f; int count = 0; GLuint vbo = 0, vao = 0; };
static std::unordered_map<int, FurMesh> s_fur;
static std::vector<FurInst> s_furList;
static std::vector<std::pair<GLuint, GLuint>> s_furOld;       // erst beim Zeichnen loeschen, da gilt der Kontext
static bool   s_furOn = false, s_furBad = false;
static GLuint s_progFur = 0;
static WorldLoc s_furLoc;
static GLint  s_uFurRot, s_uFurAt, s_uFurLen, s_uFurWind, s_uFurSun, s_uFurShells;
static float  s_furSun[3] = { 0, 1, 0 };
static constexpr float FUR_FAR = 15.0f;

static const char* VS_FUR = R"(
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in highp vec2 aUv;
layout(location = 2) in mediump vec4 aN;
layout(location = 3) in mediump vec4 aCol;
uniform highp mat3 uRot;
uniform highp vec3 uAt, uWind;
uniform highp float uLen, uShells;
uniform highp vec4 uSun;                      // Richtung, Kraft; negativ: gemalte Flaechen bleiben gleich hell
out highp vec3 vAt;
out highp vec2 vUv;
out mediump vec3 vCol;
out mediump float vLight;
flat out mediump float vH;
void main() {
    highp float h = (float(gl_InstanceID) + 1.0) / uShells, len = uLen * max(aN.w, 0.0);
    highp vec3 n = normalize(uRot * aN.xyz);
    highp vec3 blow = uWind - n * min(dot(uWind, n), 0.0) * 0.9;             // der Wind drueckt Haare an, aber nicht in die Haut
    highp vec3 w = uAt + uRot * aPos + (n * h + (blow + vec3(0.0, -0.30, 0.0)) * h * h) * len;
    gl_Position = place(w);
    vAt = aPos;
    vUv = vec2(aUv.x, aUv.y * (2.0 / 3.0));
    vCol = aCol.rgb;
    highp float d = dot(n, uSun.xyz), m = clamp(1.0 - abs(uSun.w) * 0.5 * (1.0 - d), 0.35, 1.0);
    vLight = aUv.x >= 0.0 && uSun.w < 0.0 ? 1.0 : m;
    vH = h;
})";

static const char* FS_FUR = "#version 300 es\n" LIFE_MAT R"(precision highp float;
uniform mediump sampler2D uImage;
in vec3 vAt;
in vec2 vUv;
in mediump vec3 vCol;
in mediump float vLight;
flat in mediump float vH;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oMat;
float hash(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
void main() {
    vec3 q = vAt * 74.0 + 400.0, cell = floor(q);
    float r = hash(cell), thick = length(fract(q) - 0.5);
    if (vH > 0.25 + 0.75 * r || thick > 0.80 * (1.05 - vH * 0.75)) discard;
    vec3 c = vUv.x >= 0.0 ? textureLod(uImage, vUv, 0.0).rgb : vCol;
    float clump = hash(floor(vAt * 17.0 + 90.0));
    oCol = vec4(min(c * vLight * (0.80 + 0.26 * vH + 0.10 * (r - 0.5) + 0.08 * (clump - 0.5)), 1.0), 1.0);
    oMat = LIFE_MAT;
})";

void furSet(bool on) { s_furOn = on; if (!on) s_furList.clear(); }
bool furOn() { return s_furOn && !s_furBad; }
bool furHas(int id) { return s_fur.find(id) != s_fur.end(); }
void furLight(const float sun[3]) { memcpy(s_furSun, sun, sizeof(s_furSun)); }

void furDefine(int id, std::vector<FurVert>&& tris, float length) {
    if (tris.empty()) return;
    FurMesh& f = s_fur[id];
    if (f.vbo) { s_furOld.push_back({ f.vbo, f.vao }); f.vbo = f.vao = 0; }
    f.count = (int)tris.size();
    f.length = length;
    f.v = std::move(tris);
}

void furClear() {
    for (auto& it : s_fur) if (it.second.vbo) s_furOld.push_back({ it.second.vbo, it.second.vao });
    s_fur.clear();
    s_furList.clear();
}

void furPush(const FurInst& i) { if (furOn() && s_furList.size() < 400) s_furList.push_back(i); }

static bool setupFur() {
    s_progFur = program((std::string("#version 300 es\n") + GLSL_WORLD + VS_FUR).c_str(), FS_FUR);
    if (!s_progFur) return false;
    s_furLoc = worldLoc(s_progFur);
    s_uFurRot = glGetUniformLocation(s_progFur, "uRot");   s_uFurAt = glGetUniformLocation(s_progFur, "uAt");
    s_uFurLen = glGetUniformLocation(s_progFur, "uLen");   s_uFurWind = glGetUniformLocation(s_progFur, "uWind");
    s_uFurSun = glGetUniformLocation(s_progFur, "uSun");   s_uFurShells = glGetUniformLocation(s_progFur, "uShells");
    glUseProgram(s_progFur);
    glUniform1i(glGetUniformLocation(s_progFur, "uImage"), 0);
    return true;
}

static void uploadFur(FurMesh& f) {
    glGenVertexArrays(1, &f.vao);
    glGenBuffers(1, &f.vbo);
    glBindVertexArray(f.vao);
    glBindBuffer(GL_ARRAY_BUFFER, f.vbo);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(f.v.size() * sizeof(FurVert)), f.v.data(), GL_STATIC_DRAW);
    const auto at = [](size_t o) { return (const void*)o; };
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(FurVert), at(offsetof(FurVert, x)));
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(FurVert), at(offsetof(FurVert, u)));
    glVertexAttribPointer(2, 4, GL_BYTE, GL_TRUE, sizeof(FurVert), at(offsetof(FurVert, n)));
    glVertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(FurVert), at(offsetof(FurVert, col)));
    for (int a = 0; a < 4; a++) glEnableVertexAttribArray(a);
    std::vector<FurVert>().swap(f.v);
}

// Fahrtwind aus dem Weg der Kamera, je Fenster geglaettet
static void furWind(float out[3]) {
    struct Track { float cam[3], wind[3], t; };
    static Track tracks[MAX_CELLS] = {};
    Track& k = tracks[s_cellNo];
    const float dt = s_moteClock - k.t;
    if (dt > 0.001f && dt < 0.3f) {
        float v[3], l = 0.0f;
        for (int i = 0; i < 3; i++) { v[i] = (k.cam[i] - s_view.cam[i]) / dt; l += v[i] * v[i]; }
        l = sqrtf(l);
        const float ease = 1.0f - expf(-6.0f * dt);
        if (l < 110.0f) for (int i = 0; i < 3; i++) k.wind[i] += (v[i] * 0.022f - k.wind[i]) * ease;
    }
    if (dt != 0.0f) { memcpy(k.cam, s_view.cam, sizeof(k.cam)); k.t = s_moteClock; }
    const float speed = sqrtf(k.wind[0] * k.wind[0] + k.wind[1] * k.wind[1] + k.wind[2] * k.wind[2]), a = 0.10f + 0.22f * speed;
    const float cap = speed > 0.95f ? 0.95f / speed : 1.0f;
    out[0] = k.wind[0] * cap + a * sinf(s_moteClock * 13.0f);
    out[1] = k.wind[1] * cap * 0.3f + a * 0.6f * sinf(s_moteClock * 17.0f + 1.0f);
    out[2] = k.wind[2] * cap + a * cosf(s_moteClock * 11.0f);
}

//! Nach den Flaechen der Szene, mit Tiefe: Fell verdeckt und wird verdeckt wie alles andere
static void drawFur() {
    for (auto& o : s_furOld) { glDeleteBuffers(1, &o.first); glDeleteVertexArrays(1, &o.second); }
    s_furOld.clear();
    if (s_furList.empty()) return;
    if (!furOn() || (!s_progFur && !setupFur())) { s_furBad = furOn(); s_furList.clear(); return; }
    float wind[3];
    furWind(wind);
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_GREATER);
    glDepthMask(GL_TRUE);
    glDisable(GL_BLEND);
    glUseProgram(s_progFur);
    setWorld(s_furLoc);
    glUniform3fv(s_uFurWind, 1, wind);
    glActiveTexture(GL_TEXTURE0);
    for (const FurInst& i : s_furList) {
        auto it = s_fur.find(i.id);
        if (it == s_fur.end()) continue;
        const float dx = i.at[0] - s_view.cam[0], dy = i.at[1] - s_view.cam[1], dz = i.at[2] - s_view.cam[2];
        const float z = dx * s_view.fwd[0] + dy * s_view.fwd[1] + dz * s_view.fwd[2];
        if (z < 0.2f || z > FUR_FAR) continue;
        FurMesh& f = it->second;
        if (!f.vbo) uploadFur(f);
        const GLuint tex = i.paint ? imageTex(i.paint) : 0;
        if (tex) glBindTexture(GL_TEXTURE_2D, tex);
        // Anzahl der Schalen nach der Laenge der Haare im Bild, zum Ende der Reichweite wird das Fell kuerzer
        const float fade = std::min(1.0f, (FUR_FAR - z) * 0.33f), px = f.length * s_view.fov / std::max(z, 0.5f);
        const int shells = std::max(3, std::min(14, (int)(px * 0.9f) + 3));
        glUniformMatrix3fv(s_uFurRot, 1, GL_TRUE, i.m);
        glUniform3fv(s_uFurAt, 1, i.at);
        glUniform1f(s_uFurLen, f.length * fade);
        glUniform1f(s_uFurShells, (float)shells);
        glUniform4f(s_uFurSun, s_furSun[0], s_furSun[1], s_furSun[2], i.paintShade ? i.shade : -i.shade);
        glBindVertexArray(f.vao);
        glDrawArraysInstanced(GL_TRIANGLES, 0, f.count, shells);
    }
    s_furList.clear();
}
