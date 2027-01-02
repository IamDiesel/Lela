// Lola-Kart 3D · Grafikeinheit: alles, was nach der 3D-Szene ins Bild kommt (eingebunden von LuaRenderer3DGpu.cpp)
//
// Figuren, Rauch, Funken, Reifenspuren, Schrift und Anzeigen werden nicht in einen Bildpuffer gemalt, sondern als Vierecke in
// der Reihenfolge der Aufrufe gesammelt und in einem Rutsch gezeichnet. Jedes Viereck hat eine Tiefe im Mass des Tiefenpuffers:
// Was in der Welt steht, wird so von Huegeln und Karts verdeckt, Anzeigen liegen mit NEAR immer vorn.
#pragma once

struct Quad2 { float x, y, iz, u, v; uint8_t col[4]; uint8_t kind[4]; uint8_t add[4]; };   // add: Dunst, zaehlt zur Farbe dazu
enum Kind : uint8_t { K_SOLID, K_MASK, K_IMAGE, K_CUTOUT, K_CIRCLE, K_GLOW, K_LIGHT, K_READY, K_PANE, K_HALO, K_SHINE, K_RING };
struct Batch { uint32_t first, count; GLuint tex; bool glow; };

static constexpr int MASK_SZ = 2048, MAX_QUADS = 40000;
static std::vector<Quad2> s_q;
static std::vector<Batch> s_batches;
static GLuint s_progQuad, s_progGlow, s_quadVao, s_quadVbo, s_quadIbo, s_maskTex;
static GLint  s_uQuadView, s_uGlowView;
static int    s_maskX = 0, s_maskY = 0, s_maskRow = 0;
static std::unordered_map<const uint8_t*, uint32_t> s_maskAt;       // Maske -> x | y << 16
static bool   s_maskStale = false;
struct Painted { GLuint tex; int w, h; uint32_t used; };
static std::unordered_map<uint64_t, Painted> s_painted;            // Bilder mit Deckkraft
static std::vector<GLuint> s_graveyard;                            // erst nach dem Bild loeschen, die Liste kennt sie noch
static uint32_t s_frameNo = 0;

static const char* VS_QUAD = R"(#version 300 es
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in highp vec2 aUv;
layout(location = 2) in mediump vec4 aCol;
layout(location = 3) in mediump uvec4 aKind;
layout(location = 4) in mediump vec4 aAdd;
out mediump vec3 vAdd;
uniform highp vec4 uView;
out highp vec2 vUv;
out mediump vec4 vCol;
flat out mediump ivec2 vKind;
flat out highp float vIz;
void main() {
    gl_Position = vec4(aPos.xy * uView.xy + uView.zw, aPos.z * (2.0 / 65536.0) - 1.0, 1.0);
    if (aKind.x == 8u) gl_Position *= 54000.0 / aPos.z;      // Fenster an der Wand: richtig verzerrt
    vUv = aUv; vCol = aCol; vAdd = aAdd.rgb; vKind = ivec2(aKind.xy); vIz = aPos.z;
})";

// Farben kommen mit der Deckkraft malgenommen heraus. Licht dazuzaehlen heisst dann einfach: Deckkraft 0.
static const char* FS_QUAD = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage;
uniform mediump sampler2D uMask;
in vec2 vUv;
in mediump vec4 vCol;
in mediump vec3 vAdd;
flat in mediump ivec2 vKind;
flat in highp float vIz;
out mediump vec4 oCol;
void main() {
    mediump vec4 c = vCol;
    if (vKind.x == 1) {
        c.a *= vKind.y == 1 ? textureLod(uMask, vUv * (1.0 / 2048.0), 0.0).r : texelFetch(uMask, ivec2(vUv), 0).r;      // MASK_SZ
        if (c.a < 0.026) discard;
        if (c.a > 0.979) c.a = 1.0;
    } else if (vKind.x == 2 || vKind.x == 3) {
        mediump vec4 t = textureLod(uImage, vUv, 0.0);
        if (vKind.x == 3) { if (t.a < 0.43) discard; t.a = 1.0; }
        else { if (t.a < 0.065) discard; if (t.a > 0.959) t.a = 1.0; }
        c = vec4(t.rgb * c.rgb * (255.0 / 128.0) + vAdd, t.a * c.a);      // Farbfaktor bis 2, siehe image()
        c.rgb = min(c.rgb, vec3(1.0));
    } else if (vKind.x == 7) {
        oCol = textureLod(uImage, vUv, 0.0);
        return;
    } else if (vKind.x == 4) {
        if (dot(vUv, vUv) > 1.0) discard;
    } else if (vKind.x == 8) {
        float u = abs(vUv.x), v = vUv.y;
        if (vKind.y == 1 && (u < 0.07 || abs(v) < 0.08)) discard;
        if (vKind.y == 2) {                                  // Umriss einer sitzenden Katze, wie catShape
            float body = v + 1.0, head = v + 0.02;
            if (u * u * 5.0 + body * body * 1.3 < 1.0 || u * u * 9.0 + head * head * 11.0 < 1.0) discard;
            if (v > 0.05 && v < 0.52 && abs(u - 0.21) < (0.52 - v) * 0.30) discard;
        }
        c.a *= (26.0 - 6.0 * v * v - 5.0 * u * u) / 32.0;
    } else if (vKind.x >= 9) {
        float r2 = dot(vUv, vUv), r = sqrt(r2), k;
        if (r2 >= 1.0) discard;
        if (vKind.x == 9) {                                  // Lampe, wie glowsDraw
            float q = 1.0 - r2;
            k = q * q * (q * q * 0.85 + 0.22);
            if (q > 0.80 && c.a > 0.25) c.rgb = mix(c.rgb, vec3(1.0), 0.375);
        } else if (vKind.x == 10) k = (1.0 - r) * (1.0 - r);
        else k = (0.45 + 0.55 * smoothstep(0.55, 0.93, r)) * (1.0 - smoothstep(0.93, 1.0, r));
        c.a = min(c.a * 2.0 * k, 1.0);
        if (vKind.y == 1) { oCol = vec4(c.rgb * c.a, 0.0); return; }
    }
    oCol = vec4(c.rgb * c.a, c.a);
})";

// Rauch und Glut laufen kurz vor dem Boden weich aus, wenn die Grafikeinheit beim Zeichnen die Tiefe darunter verraet
static const char* FS_GLOW = R"(
precision highp float;
in vec2 vUv;
in mediump vec4 vCol;
flat in mediump ivec2 vKind;
flat in highp float vIz;
uniform mediump sampler2D uImage;
uniform mediump sampler2D uMask;
out mediump vec4 oCol;
void main() {
    float k = 1.0 - dot(vUv, vUv);
    if (k <= 0.0) discard;
    float a = vCol.a * k * (vKind.x == 6 ? k : 1.0);
#ifdef SEES_DEPTH
    float soft = exp2(float(vKind.y) * 0.125 - 24.0);
    a *= clamp((vIz - gl_LastFragDepthARM * 65536.0) * soft, 0.0, 1.0);
#endif
    if (a < 0.022) discard;
    oCol = vec4(vCol.rgb * a, vKind.x == 6 ? 0.0 : a);
})";

static bool setupCanvas() {
    s_progQuad = program(VS_QUAD, FS_QUAD);
    const char* ext = (const char*)glGetString(GL_EXTENSIONS);
    const bool sees = ext && strstr(ext, "GL_ARM_shader_framebuffer_fetch_depth_stencil");
    const std::string head = sees ? "#version 300 es\n#extension GL_ARM_shader_framebuffer_fetch_depth_stencil : require\n#define SEES_DEPTH\n" : "#version 300 es\n";
    s_progGlow = program(VS_QUAD, (head + FS_GLOW).c_str());
    if (!s_progGlow) s_progGlow = program(VS_QUAD, (std::string("#version 300 es\n") + FS_GLOW).c_str());
    if (!s_progQuad || !s_progGlow) return false;
    s_uQuadView = glGetUniformLocation(s_progQuad, "uView");
    s_uGlowView = glGetUniformLocation(s_progGlow, "uView");
    for (GLuint p : { s_progQuad, s_progGlow }) {
        glUseProgram(p);
        glUniform1i(glGetUniformLocation(p, "uImage"), 0);
        glUniform1i(glGetUniformLocation(p, "uMask"), 1);
    }
    glGenVertexArrays(1, &s_quadVao);
    glGenBuffers(1, &s_quadVbo);
    glGenBuffers(1, &s_quadIbo);
    glBindVertexArray(s_quadVao);
    glBindBuffer(GL_ARRAY_BUFFER, s_quadVbo);
    const auto at = [](size_t o) { return (const void*)o; };
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(Quad2), at(offsetof(Quad2, x)));
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(Quad2), at(offsetof(Quad2, u)));
    glVertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(Quad2), at(offsetof(Quad2, col)));
    glVertexAttribIPointer(3, 4, GL_UNSIGNED_BYTE, sizeof(Quad2), at(offsetof(Quad2, kind)));
    glVertexAttribPointer(4, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(Quad2), at(offsetof(Quad2, add)));
    for (int a = 0; a < 5; a++) glEnableVertexAttribArray(a);
    std::vector<uint32_t> idx;
    idx.reserve(MAX_QUADS * 6);
    for (uint32_t i = 0; i < (uint32_t)MAX_QUADS * 4; i += 4) for (uint32_t k : { 0u, 1u, 2u, 0u, 2u, 3u }) idx.push_back(i + k);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, s_quadIbo);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, (GLsizeiptr)(idx.size() * 4), idx.data(), GL_STATIC_DRAW);
    s_maskTex = target2D(GL_R8, MASK_SZ, MASK_SZ);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);      // nur fuer skalierte Schrift, alles andere liest mit texelFetch
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    return true;
}

// Die gesammelten Vierecke zeichnen
static void flushQuads() {
    if (s_q.empty()) { s_batches.clear(); return; }
    glBindVertexArray(s_quadVao);
    glBindBuffer(GL_ARRAY_BUFFER, s_quadVbo);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(s_q.size() * sizeof(Quad2)), s_q.data(), GL_STREAM_DRAW);
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_GEQUAL);
    glDepthMask(GL_FALSE);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, s_maskTex);
    glActiveTexture(GL_TEXTURE0);
    const float vx = 2.0f / (float)s_w, vy = 2.0f / (float)s_h;
    for (int k = 0; k < 2; k++) {
        glUseProgram(k ? s_progGlow : s_progQuad);
        glUniform4f(k ? s_uGlowView : s_uQuadView, vx, vy, (float)s_cell.x * vx - 1.0f, (float)s_cell.y * vy - 1.0f);
    }
    bool glow = true;
    for (size_t i = 0; i < s_batches.size(); i++) {
        const Batch& b = s_batches[i];
        if (b.glow != glow) { glUseProgram(b.glow ? s_progGlow : s_progQuad); glow = b.glow; }
        if (b.tex) glBindTexture(GL_TEXTURE_2D, b.tex);
        glDrawElements(GL_TRIANGLES, (GLsizei)(b.count / 4 * 6), GL_UNSIGNED_INT, (const void*)(size_t)(b.first / 4 * 6 * sizeof(uint32_t)));
    }
    glDisable(GL_BLEND);
    s_q.clear();
    s_batches.clear();
}

static Quad2* addQuad(GLuint tex, bool glow) {
    if (s_q.size() + 4 > (size_t)MAX_QUADS * 4) flushQuads();
    Batch* b = s_batches.empty() ? nullptr : &s_batches.back();
    if (!b || b->glow != glow || (tex && b->tex && b->tex != tex)) {
        s_batches.push_back({ (uint32_t)s_q.size(), 0, tex, glow });
        b = &s_batches.back();
    }
    if (tex) b->tex = tex;
    b->count += 4;
    s_q.resize(s_q.size() + 4);
    return &s_q[s_q.size() - 4];
}

static void paint(Quad2* q, uint16_t c, uint8_t alpha, Kind kind, uint8_t extra = 0) {
    const uint8_t r = (uint8_t)((c >> 11) * 255 / 31), g = (uint8_t)(((c >> 5) & 63) * 255 / 63), b = (uint8_t)((c & 31) * 255 / 31);
    for (int i = 0; i < 4; i++) {
        q[i].col[0] = r; q[i].col[1] = g; q[i].col[2] = b; q[i].col[3] = alpha;
        q[i].kind[0] = kind; q[i].kind[1] = extra; q[i].kind[2] = q[i].kind[3] = 0;
        memset(q[i].add, 0, 4);
    }
}

#if __has_include("LuaRenderer3DGpuLight.h")
static void lightSprite(const DecodedPng& p, const float x[4], const float y[4], float iz);
static void lightTint(const float x[4], const float y[4], float iz, float mul[3], float add[3]);
#endif

static uint8_t to255(float v) { return (uint8_t)(v <= 0.0f ? 0 : v >= 1.0f ? 255 : (int)(v * 255.0f + 0.5f)); }

static void place(Quad2* q, float x0, float y0, float x1, float y1, float iz, float u0, float v0, float u1, float v1) {
    q[0].x = x0; q[0].y = y0; q[0].u = u0; q[0].v = v0;
    q[1].x = x1; q[1].y = y0; q[1].u = u1; q[1].v = v0;
    q[2].x = x1; q[2].y = y1; q[2].u = u1; q[2].v = v1;
    q[3].x = x0; q[3].y = y1; q[3].u = u0; q[3].v = v1;
    for (int i = 0; i < 4; i++) q[i].iz = iz;
}

// RGB565 samt Deckkraft als Textur; empty >= 0: diese Farbe ist durchsichtig (dann ohne a)
static GLuint upload(const uint16_t* rgb, const uint8_t* a, int w, int h, int stride, int empty) {
    static std::vector<uint8_t> px;
    px.resize((size_t)w * h * 4);
    uint8_t* d = px.data();
    for (int y = 0; y < h; y++) {
        const uint16_t* s = rgb + (size_t)y * stride;
        for (int x = 0; x < w; x++, d += 4) {
            const uint16_t c = s[x];
            d[0] = (uint8_t)((c >> 11) * 255 / 31); d[1] = (uint8_t)(((c >> 5) & 63) * 255 / 63); d[2] = (uint8_t)((c & 31) * 255 / 31);
            d[3] = a ? a[(size_t)y * stride + x] : 255;
            if (empty >= 0 && c == empty) d[0] = d[1] = d[2] = d[3] = 0;
        }
    }
    const GLuint t = target2D(GL_RGBA8, w, h);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, px.data());
    return t;
}

static GLuint paintedTex(uint64_t key, const uint16_t* rgb, const uint8_t* a, int w, int h) {
    Painted& p = s_painted[key];
    if (p.tex && (p.w != w || p.h != h)) { s_graveyard.push_back(p.tex); p.tex = 0; }
    if (!p.tex) { glActiveTexture(GL_TEXTURE0); p.tex = upload(rgb, a, w, h, w, -1); p.w = w; p.h = h; }
    p.used = s_frameNo;
    return p.tex;
}

static void dropPainted(const DecodedPng* png) {
    for (auto it = s_painted.begin(); it != s_painted.end();) {
        if (png && it->first != (uint64_t)(uintptr_t)png) { ++it; continue; }
        s_graveyard.push_back(it->second.tex);
        it = s_painted.erase(it);
    }
}

// Zwischen zwei Bildern: aufraeumen
static void tidyCanvas() {
    s_frameNo++;
    if (!s_graveyard.empty()) { glDeleteTextures((GLsizei)s_graveyard.size(), s_graveyard.data()); s_graveyard.clear(); }
    if ((s_frameNo & 63) == 0) {
        for (auto it = s_painted.begin(); it != s_painted.end();) {
            if (s_frameNo - it->second.used < 600) { ++it; continue; }
            glDeleteTextures(1, &it->second.tex);
            it = s_painted.erase(it);
        }
    }
    if (s_maskStale) { s_maskAt.clear(); s_maskX = s_maskY = s_maskRow = 0; s_maskStale = false; }
}

// ----- fuer den Rest der Engine, Masse in Bildpunkten des Fensters -----

void masksCleared() { s_maskStale = true; }

void rect(float x, float y, float w, float h, uint16_t col, uint8_t alpha, float iz) {
    if (w <= 0.0f || h <= 0.0f || alpha == 0) return;
    if (iz >= NEAR) worldDone();
    Quad2* q = addQuad(0, false);
    place(q, x, y, x + w, y + h, iz, 0, 0, 0, 0);
    paint(q, col, alpha, K_SOLID);
}

void gradient(float y0, float y1, const uint8_t top[3], const uint8_t bottom[3]) {
    worldDone();
    Quad2* q = addQuad(0, false);
    place(q, 0, y0, (float)s_cell.w, y1, NEAR, 0, 0, 0, 0);
    paint(q, 0, 255, K_SOLID);
    for (int i = 0; i < 4; i++) memcpy(q[i].col, i < 2 ? top : bottom, 3);
}

void circle(float cx, float cy, float r, uint16_t col) {
    worldDone();
    Quad2* q = addQuad(0, false);
    const float e = (r + 0.5f) / sqrtf(r * r + 0.4f);             // dieselben Bildpunkte wie zeilenweise gefuellt
    place(q, cx - r, cy - r, cx + r + 1.0f, cy + r + 1.0f, NEAR, -e, -e, e, e);
    paint(q, col, 255, K_CIRCLE);
}

void line(int x0, int y0, int x1, int y1, uint16_t col) {
    worldDone();
    Quad2* q = addQuad(0, false);
    const bool flat = abs(x1 - x0) >= abs(y1 - y0);
    if (flat ? x1 < x0 : y1 < y0) { std::swap(x0, x1); std::swap(y0, y1); }
    place(q, (float)x0, (float)y0, (float)x1 + 1.0f, (float)y1 + 1.0f, NEAR, 0, 0, 0, 0);
    if (flat) { q[0].y = (float)y0; q[3].y = (float)y0 + 1.0f; q[1].y = (float)y1; q[2].y = (float)y1 + 1.0f; }
    else      { q[0].x = (float)x0; q[1].x = (float)x0 + 1.0f; q[3].x = (float)x1; q[2].x = (float)x1 + 1.0f; }
    paint(q, col, 255, K_SOLID);
}

void poly(const float* x, const float* y, int n, float z0, float gx, float gy, uint16_t col, uint8_t alpha) {
    for (int i = 1; i + 1 < n; i += 2) {
        const int k[4] = { 0, i, i + 1, i + 2 < n ? i + 2 : i + 1 };
        Quad2* q = addQuad(0, false);
        for (int c = 0; c < 4; c++) { q[c].x = x[k[c]]; q[c].y = y[k[c]]; q[c].iz = z0 + gx * x[k[c]] + gy * y[k[c]]; q[c].u = q[c].v = 0.0f; }
        paint(q, col, alpha, K_SOLID);
    }
}

void glow(float cx, float cy, float r, float iz, float soft, uint16_t col, uint8_t alpha, bool add) {
    Quad2* q = addQuad(0, true);
    place(q, cx - r, cy - r, cx + r, cy + r, iz < NEAR ? iz : NEAR, -1, -1, 1, 1);
    const float s = (log2f(soft > 1e-7f ? soft : 1e-7f) + 24.0f) * 8.0f;
    paint(q, col, alpha, add ? K_LIGHT : K_GLOW, (uint8_t)(s < 0.0f ? 0.0f : s > 255.0f ? 255.0f : s));
}

void mask(const uint8_t* a, int w, int h, float x, float y, uint16_t col, uint8_t alpha, float zoom) {
    if (!a || w <= 0 || h <= 0 || w > MASK_SZ || h > MASK_SZ) return;
    worldDone();
    auto it = s_maskAt.find(a);
    if (it == s_maskAt.end()) {
        if (s_maskX + w > MASK_SZ) { s_maskX = 0; s_maskY += s_maskRow; s_maskRow = 0; }
        if (s_maskY + h > MASK_SZ) { flushQuads(); s_maskAt.clear(); s_maskX = s_maskY = s_maskRow = 0; }
        glActiveTexture(GL_TEXTURE1);
        glBindTexture(GL_TEXTURE_2D, s_maskTex);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        glTexSubImage2D(GL_TEXTURE_2D, 0, s_maskX, s_maskY, w, h, GL_RED, GL_UNSIGNED_BYTE, a);
        glActiveTexture(GL_TEXTURE0);
        it = s_maskAt.emplace(a, (uint32_t)s_maskX | (uint32_t)s_maskY << 16).first;
        s_maskX += w;
        if (h > s_maskRow) s_maskRow = h;
    }
    const float u = (float)(it->second & 0xFFFF), v = (float)(it->second >> 16);
    Quad2* q = addQuad(0, false);
    if (zoom != 1.0f) {                                          // einen halben Bildpunkt innen bleiben, sonst scheint der Nachbar durch
        const float e = 0.5f * zoom, W = (float)w, H = (float)h;
        place(q, x + e, y + e, x + W * zoom - e, y + H * zoom - e, NEAR, u + 0.5f, v + 0.5f, u + W - 0.5f, v + H - 0.5f);
        paint(q, col, alpha, K_MASK, 1);
        return;
    }
    place(q, x, y, x + (float)w, y + (float)h, NEAR, u, v, u + (float)w, v + (float)h);
    paint(q, col, alpha, K_MASK);
}

void image(const DecodedPng& p, const float x[4], const float y[4], float iz, bool flip, bool cutout, const float* tint) {
    dropChanged();
    if (iz >= NEAR) worldDone();
#if __has_include("LuaRenderer3DGpuLight.h")
    float lit[6] = { 1, 1, 1, 0, 0, 0 };
    if (iz < NEAR) {
        lightSprite(p, x, y, iz);
        lightTint(x, y, iz, lit, lit + 3);                       // liegt ueber dem Tageslicht
        for (int k = 0; tint && k < 3; k++) { lit[k + 3] += tint[k + 3] * lit[k]; lit[k] *= tint[k]; }
        tint = lit;
    }
#endif
    Quad2* q = addQuad(paintedTex((uint64_t)(uintptr_t)&p, p.rgb, p.alpha, p.w, p.h), false);
    const float l = flip ? 1.0f : 0.0f;
    const float u[4] = { l, 1.0f - l, 1.0f - l, l };
    for (int i = 0; i < 4; i++) { q[i].x = x[i]; q[i].y = y[i]; q[i].iz = iz; q[i].u = u[i]; q[i].v = i < 2 ? 0.0f : 1.0f; }
    paint(q, 0xFFFF, 255, cutout ? K_CUTOUT : K_IMAGE);
    for (int i = 0; i < 4; i++) for (int k = 0; k < 3; k++) {
        q[i].col[k] = tint ? to255(tint[k] * (128.0f / 255.0f)) : 128;
        q[i].add[k] = tint ? to255(tint[k + 3]) : 0;
    }
}

void halo(float cx, float cy, float r, uint16_t col, float power, int shape, bool add) {
    if (SKIP(16)) return;
    Quad2* q = addQuad(0, false);
    place(q, cx - r, cy - r, cx + r, cy + r, NEAR, -1, -1, 1, 1);
    paint(q, col, to255(power * 0.5f), shape == 0 ? K_HALO : shape == 1 ? K_SHINE : K_RING, add ? 1 : 0);
}

void shaded(const float x[4], const float y[4], const float iz[4], uint16_t col, const uint8_t alpha[4], int look, bool pane) {
    if (SKIP(32)) return;
    Quad2* q = addQuad(0, false);
    paint(q, col, 255, pane ? K_PANE : K_SOLID, (uint8_t)look);
    for (int i = 0; i < 4; i++) {
        q[i].x = x[i]; q[i].y = y[i]; q[i].iz = iz[i]; q[i].col[3] = alpha[i];
        q[i].u = i == 1 || i == 2 ? 1.0f : -1.0f; q[i].v = i < 2 ? 1.0f : -1.0f;
    }
}

void bitmap(uint32_t id, const uint16_t* rgb, const uint8_t* a, int w, int h, float x, float y) {
    worldDone();
    Quad2* q = addQuad(paintedTex((uint64_t)id | 1ull << 63, rgb, a, w, h), false);
    place(q, x, y, x + (float)w, y + (float)h, NEAR, 0, 0, 1, 1);
    paint(q, 0xFFFF, 255, K_IMAGE);
    for (int i = 0; i < 4; i++) q[i].col[0] = q[i].col[1] = q[i].col[2] = 128;
}

void paste(const uint16_t* rgb, int stride, int w, int h, int empty, float x, float y, float dw, float dh, bool smooth) {
    worldDone();
    glActiveTexture(GL_TEXTURE0);
    const GLuint t = upload(rgb, nullptr, w, h, stride, empty);
    if (smooth) { glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR); }
    s_graveyard.push_back(t);
    Quad2* q = addQuad(t, false);
    place(q, x, y, x + dw, y + dh, NEAR, 0, 0, 1, 1);
    paint(q, 0xFFFF, 255, K_READY);
}

// Wie image(), aber unterhalb von yEnd abgeschnitten (Figuren im Wasser oder hinter einer Kante)
void clippedImage(const DecodedPng& p, float x, float y, float w, float h, float yEnd, float shear, bool flip) {
    const float k = (yEnd - y) / h;
    if (k <= 0.0f) return;
    const float low = shear * (1.0f - k), xs[4] = { x + shear, x + w + shear, x + w + low, x + low }, ys[4] = { y, y, yEnd, yEnd };
    image(p, xs, ys, NEAR, flip, false);
    Quad2* q = &s_q[s_q.size() - 4];
    q[2].v = q[3].v = k;
}
