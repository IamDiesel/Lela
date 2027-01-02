// Lola-Kart 3D · Karts und Fahrer auf der Grafikeinheit umrechnen, Teil von LuaRenderer3DGpu.cpp
//
// Die Teile liegen einmal im eigenen Mass auf der Grafikeinheit (KartVert, gebaut von kartModel() in LuaRenderer3DStatic.h). Je
// Bild kommt fuer jedes aufgestellte Teil nur noch seine Lage dazu. Licht, Nebelstufe, Klarlack und die Fassung des gemalten
// Bilds rechnet der Prozessorweg in placeKart und projectQuad: beides zusammen aendern.

#include "LuaRenderer3DGpuKartLook.h"

static const char* KART_INST = R"(
struct Part { highp vec4 r0, r1, r2, p; highp mat4 clip; };      // Drehung mal Groesse und Ort; p: Schattenstaerke, Klarlack, Licht auf dem Bild, Groesse
layout(std140) uniform Parts { Part part[120]; };
uniform highp int uPart;
)";

static const char* VS_KART = R"(
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in highp vec2 aUv;
layout(location = 2) in highp vec4 aN;          // Flaeche
layout(location = 3) in highp vec4 aR;          // Rundung, fuer den Klarlack
layout(location = 4) in highp uint aCol;
layout(location = 5) in highp vec3 aMid;
layout(location = 6) in highp uint aMat;
uniform bool uPaint;
out highp vec3 vCoat;
out highp vec2 vUv;
flat out mediump vec3 vCol;
flat out mediump float vLight;
flat out mediump int vTex;
)" KART_LOOK_VS R"(
void main() {
    Part k = part[uPart];
    vec4 w = vec4(aPos, 1.0);
    gl_Position = k.clip * w;
    vec3 n = vec3(dot(k.r0.xyz, aN.xyz), dot(k.r1.xyz, aN.xyz), dot(k.r2.xyz, aN.xyz)) / k.p.w;
    w.xyz = aMid;
    float z = dot(vec3(dot(k.r0, w), dot(k.r1, w), dot(k.r2, w)) - tPos.xyz, tFwd.xyz);
    float mul = floor(clamp(1.0 - k.p.x * 0.5 * (1.0 - dot(n, tDay.xyz)), 0.35, 1.0) * 256.0);
    vCoat = vec3(0.0);
    vec3 r = aR.xyz;
    int look = int(k.p.y * 0.5);
    if (k.p.y > 0.5) {
        r = vec3(dot(k.r0.xyz, aR.xyz), dot(k.r1.xyz, aR.xyz), dot(k.r2.xyz, aR.xyz)) / k.p.w;
        vCoat = vec3(clamp(vec2(dot(r, tRight.xyz), dot(r, tUp.xyz)), -1.0, 1.0) * (126.0 * 257.0 / 65535.0) + 128.0 * 257.0 / 65535.0, 1.0);
    }
    kartLook(look, r, k.p.x, z);
    vTex = 0; vUv = vec2(0.0); vCol = vec3(0.0); vLight = 1.0;
    if (uPaint) {
        float r = 210.0 * max(z, 0.0) / tUp.w;
        vec3 f = r < 1.5 ? vec3(1.0, 0.0, 0.0) : r < 3.0 ? vec3(0.5, 0.0, 2.0 / 3.0) : vec3(0.25, 0.5, 2.0 / 3.0);
        vUv = f.yz + f.x * vec2(aUv.x, aUv.y * (2.0 / 3.0));
        if (k.p.z > 0.5) vLight = min(mul, 255.0) * (1.0 / 255.0);
        return;
    }
    int c = int(aCol);
    vec3 col = vec3(float(c >> 11), float((c >> 5) & 63), float(c & 31));
    if (look > 0) { vCol = col * vec3(1.0 / 31.0, 1.0 / 63.0, 1.0 / 31.0); return; }      // das Licht rechnet FS_KART dazu
    if (mul < 254.0) col = floor(col * mul * (1.0 / 256.0));
    if (z > tFog.x) { mul = max(256.0 - floor((z - tFog.x) * tFog.y), tFog.z); if (mul < 254.0) col = floor(col * mul * (1.0 / 256.0)); }
    vCol = col * vec3(1.0 / 31.0, 1.0 / 63.0, 1.0 / 31.0);
})";

static const char* VS_SHADOW_KART = R"(
layout(location = 0) in highp vec3 aPos;
uniform highp vec4 uRows[3];
out highp float vY;
void main() {
    Part k = part[uPart];
    vec4 w = vec4(aPos, 1.0);
    w = vec4(dot(k.r0, w), dot(k.r1, w), dot(k.r2, w), 1.0);
    vec3 p = vec3(dot(uRows[0], w), dot(uRows[1], w), dot(uRows[2], w)) * 2.0 - 1.0;
    vY = w.y;
    gl_Position = vec4(p.xy, max(p.z, -1.0), 1.0);
})";

static constexpr int UBO_PARTS = 5, UBO_LOOKS = 6;
static GLuint s_kaFlat, s_kaPaint, s_kaReal, s_kaRealPaint, s_kaLooks[RING * MAX_CELLS], s_kaShadow, s_kaVbo, s_kaIbo, s_kaVao, s_kaUbo[RING * MAX_CELLS];
static GLint  s_uKaFlat, s_uKaPaint, s_uKaReal, s_uKaRealPaint, s_uKaShadow, s_uKaRows;
static uint32_t s_kaEpoch = 0;
static size_t s_kaVerts = 0, s_kaIndex = 0, s_kaVertCap = 0, s_kaIndexCap = 0;
static const KartGeo* s_kaNow = nullptr;                       // gilt fuer das Fenster, das gerade gezeichnet wird

static GLuint kartProgram(const char* vs, const char* fs, GLint& part) {
    const GLuint p = program((std::string("#version 300 es\n") + STATIC_BLOCK + KART_INST + vs).c_str(), fs);
    if (!p) return 0;
    for (const auto& b : { std::pair<const char*, int>{ "Static", UBO_STATIC }, { "Parts", UBO_PARTS }, { "Looks", UBO_LOOKS } }) {
        const GLuint i = glGetUniformBlockIndex(p, b.first);
        if (i != GL_INVALID_INDEX) glUniformBlockBinding(p, i, (GLuint)b.second);
    }
    part = glGetUniformLocation(p, "uPart");
    return p;
}

static bool setupKarts() {
    s_kaFlat   = kartProgram(VS_KART, FS_ATLAS, s_uKaFlat);
    s_kaPaint  = kartProgram(VS_KART, FS_IMAGE, s_uKaPaint);
    s_kaReal      = kartProgram(VS_KART, (std::string(FS_KART_HEAD) + FS_KART).c_str(), s_uKaReal);
    s_kaRealPaint = kartProgram(VS_KART, (std::string(FS_KART_HEAD) + "#define PAINTED\n" + FS_KART).c_str(), s_uKaRealPaint);
    s_kaShadow = kartProgram(VS_SHADOW_KART, FS_SHADOW, s_uKaShadow);
    if (!s_kaFlat || !s_kaPaint || !s_kaReal || !s_kaRealPaint || !s_kaShadow) return false;
    for (GLuint p : { s_kaReal, s_kaRealPaint }) { glUseProgram(p); glUniform1i(glGetUniformLocation(p, "uNoise"), 1); }
    for (GLuint p : { s_kaFlat, s_kaPaint, s_kaReal, s_kaRealPaint }) { glUseProgram(p); glUniform1i(glGetUniformLocation(p, "uCoat"), 4); glUniform1i(glGetUniformLocation(p, "uPaint"), p == s_kaPaint || p == s_kaRealPaint); }
    s_uKaRows = glGetUniformLocation(s_kaShadow, "uRows");
    glUseProgram(s_kaShadow);
    glUniform1f(glGetUniformLocation(s_kaShadow, "uTop"), 1e6f);
    glGenBuffers(1, &s_kaVbo); glGenBuffers(1, &s_kaIbo); glGenBuffers(RING * MAX_CELLS, s_kaUbo); glGenBuffers(RING * MAX_CELLS, s_kaLooks);
    glGenVertexArrays(1, &s_kaVao);
    glBindVertexArray(s_kaVao);
    glBindBuffer(GL_ARRAY_BUFFER, s_kaVbo);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, s_kaIbo);
    const auto at = [](size_t o) { return (const void*)o; };
    constexpr GLsizei S = sizeof(KartVert);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, S, at(offsetof(KartVert, x)));
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, S, at(offsetof(KartVert, u)));
    glVertexAttribPointer(2, 4, GL_SHORT, GL_TRUE, S, at(offsetof(KartVert, n)));
    glVertexAttribPointer(3, 4, GL_BYTE, GL_TRUE, S, at(offsetof(KartVert, r)));
    glVertexAttribIPointer(4, 1, GL_UNSIGNED_SHORT, S, at(offsetof(KartVert, col)));
    glVertexAttribPointer(5, 3, GL_FLOAT, GL_FALSE, S, at(offsetof(KartVert, mid)));
    glVertexAttribIPointer(6, 1, GL_UNSIGNED_SHORT, S, at(offsetof(KartVert, mat)));
    for (int a = 0; a < 7; a++) glEnableVertexAttribArray(a);
    glBindVertexArray(0);
    return true;
}

// Neue Teile nachreichen und die Lagen dieses Fensters
static void kartUpload(const KartGeo& g, const Frame& f, const float view[4]) {
    s_kaNow = g.partCount > 0 ? &g : nullptr;
    if (!s_kaNow) return;
    const auto send = [&](GLenum kind, GLuint buf, size_t& have, size_t& cap, size_t n, size_t size, const void* data) {
        if (n == have && g.epoch == s_kaEpoch) return;
        glBindBuffer(kind, buf);
        if (n > cap || g.epoch != s_kaEpoch) {
            cap = std::max(n * 2, (size_t)60000);
            glBufferData(kind, (GLsizeiptr)(cap * size), nullptr, GL_STATIC_DRAW);
            have = 0;
        }
        glBufferSubData(kind, (GLintptr)(have * size), (GLsizeiptr)((n - have) * size), (const char*)data + have * size);
        have = n;
    };
    glBindVertexArray(s_kaVao);
    send(GL_ARRAY_BUFFER, s_kaVbo, s_kaVerts, s_kaVertCap, g.vertCount, sizeof(KartVert), g.verts);
    send(GL_ELEMENT_ARRAY_BUFFER, s_kaIbo, s_kaIndex, s_kaIndexCap, g.indexCount, sizeof(uint32_t), g.index);
    s_kaEpoch = g.epoch;
    static float B[KART_PARTS][32];
    float C[16];
    clipMatrix(f.cam, f.fixed->fovY, view, C);
    for (int i = 0; i < g.partCount; i++) {
        const float* m = g.parts[i].m;
        memcpy(B[i], m, 64);
        for (int r = 0; r < 4; r++) {                         // Lage des Teils und Kamera in einer Matrix
            for (int c = 0; c < 3; c++) B[i][16 + c * 4 + r] = C[r] * m[c] + C[4 + r] * m[4 + c] + C[8 + r] * m[8 + c];
            B[i][28 + r] = C[r] * (m[3] - f.cam.pos[0]) + C[4 + r] * (m[7] - f.cam.pos[1]) + C[8 + r] * (m[11] - f.cam.pos[2]) + C[12 + r];
        }
    }
    const GLuint u = s_kaUbo[s_ring * MAX_CELLS + s_cellNo];
    glBindBuffer(GL_UNIFORM_BUFFER, u);
    glBufferData(GL_UNIFORM_BUFFER, sizeof(B), B, GL_STREAM_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, UBO_PARTS, u);
    const GLuint l = s_kaLooks[s_ring * MAX_CELLS + s_cellNo];
    glBindBuffer(GL_UNIFORM_BUFFER, l);
    glBufferData(GL_UNIFORM_BUFFER, KART_LOOKS * 48, g.looks, GL_STREAM_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, UBO_LOOKS, l);
}

static void kartDraw(uint32_t first, uint32_t count) { glDrawElements(GL_TRIANGLES, (GLsizei)count, GL_UNSIGNED_INT, (const void*)(size_t)(first * sizeof(uint32_t))); }

static void drawKarts(const Frame& f) {
    if (!s_kaNow) return;
    const KartGeo& g = *s_kaNow;
    glEnable(GL_CULL_FACE);                       // abgewandte Flaechen; Vorderseiten laufen im (kopfstehenden) Bildziel gegen die Uhr
    glBindVertexArray(s_kaVao);
    if (s_poolTex) { bindTex(1, GL_TEXTURE_2D, s_poolTex); glActiveTexture(GL_TEXTURE0); }
    // Erst die Karts mit Materialien, dann Fahrer und alles andere: so wechselt das Programm nur einmal
    for (const bool real : { true, false }) {
        GLuint used = 0;
        for (int i = 0; i < g.partCount; i++) {
            const KartPart& p = g.parts[i];
            if ((p.m[13] > 1.5f) != real) continue;
            const uint32_t n = p.image ? p.flat : p.flat + p.painted;
            s_tris += (int)(p.flat + p.painted) / 3;
            if (!n || !p.seen) continue;
            if (!used) glUseProgram(used = real ? s_kaReal : s_kaFlat);
            glUniform1i(real ? s_uKaReal : s_uKaFlat, i);
            kartDraw(p.first, n);
        }
    }
    int bound = 0;
    for (const bool real : { true, false }) {
        GLuint used = 0;
        for (int i = 0; i < g.partCount; i++) {
            const KartPart& p = g.parts[i];
            if ((p.m[13] > 1.5f) != real || !p.image || !p.painted || !p.seen || p.image > f.imageCount) continue;
            if (!used) glUseProgram(used = real ? s_kaRealPaint : s_kaPaint);
            if (p.image != bound) { glBindTexture(GL_TEXTURE_2D, imageTex(f.images[p.image - 1])); bound = p.image; }
            glUniform1i(real ? s_uKaRealPaint : s_uKaPaint, i);
            kartDraw(p.first + p.flat, p.painted);
        }
    }
    glDisable(GL_CULL_FACE);
    glBindVertexArray(s_vao[s_ring]);
}

// Schatten der Karts in die kleine Karte; was nicht hineinfaellt, bleibt weg
static void shadowKarts(const float* rows) {
    if (!s_kaNow) return;
    const KartGeo& g = *s_kaNow;
    glBindVertexArray(s_kaVao);
    glUseProgram(s_kaShadow);
    glUniform4fv(s_uKaRows, 3, rows);
    for (int i = 0; i < g.partCount; i++) {
        const KartPart& p = g.parts[i];
        const float x = p.m[3], y = p.m[7], z = p.m[11];
        const float u = rows[0] * x + rows[1] * y + rows[2] * z + rows[3], v = rows[4] * x + rows[5] * y + rows[6] * z + rows[7];
        const float r = p.rad * sqrtf(rows[0] * rows[0] + rows[1] * rows[1] + rows[2] * rows[2]);
        if (u < -r || u > 1.0f + r || v < -r || v > 1.0f + r) continue;
        glUniform1i(s_uKaShadow, i);
        kartDraw(p.first, p.flat + p.painted);
    }
}
