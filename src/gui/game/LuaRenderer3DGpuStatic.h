// Lola-Kart 3D · Feste Flaechen der Strecke auf der Grafikeinheit umrechnen, Teil von LuaRenderer3DGpu.cpp
//
// Die Ecken liegen einmal in der Welt fest (StaticVert, gebaut von buildStatic() in LuaRenderer3D.cpp). Der Prozessor sucht je
// Fenster nur noch die Stuecke heraus, die im Bild liegen koennen. Abgewandte laesst die Grafikeinheit selbst weg. Was projectQuad sonst je Flaeche entscheidet (zu
// weit weg, Nebelstufe, Fassung des gemalten Bilds, Wind in den Palmen), steht hier noch einmal: beides zusammen aendern.
// Alle Ecken einer Flaeche rechnen mit derselben gespeicherten Mitte, sonst blieben von einer Flaeche halbe Dreiecke stehen.

static const char* STATIC_BLOCK = R"(
layout(std140) uniform Static {
    highp vec4 tPos, tRight, tUp, tFwd;         // w: halbe Breite, halbe Hoehe, Brennweite x und y
    highp vec4 tFog;                            // Anfang, Steigung, kleinster Wert, Sichtweite zum Quadrat
    highp mat4 tClip;                           // Ort neben der Kamera -> Bild, mit 54000 / Tiefe als Tiefe
    highp vec4 tView, tOrg, tStep;              // tOrg.w: ab hier genuegt die Durchschnittsfarbe
    highp vec4 tSun;                            // Richtung, w: Staerke des Winds
    highp vec4 tDay;                            // Richtung der Sonne wie am Himmel
    highp vec4 tTex[16];                        // Durchschnittsfarbe, Tiefe des Reliefs
    highp vec4 tShift[16];
};
)";

static const char* VS_STATIC = R"(
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in highp vec2 aUv;
layout(location = 2) in highp uvec4 aMid;       // Mitte im Kasten der Strecke, Sichtweite
layout(location = 3) in highp ivec4 aNorm;      // Richtung, Nummer des Baums
layout(location = 4) in highp vec4 aTan;        // Achsen der Textur, sonst wholeFace
layout(location = 5) in highp vec4 aBit;
layout(location = 6) in highp uvec4 aLook;      // Farbe (2), Texturplatz, Zusatzbits
layout(location = 7) in highp uvec4 aMore;      // Helligkeit, Radius
uniform highp sampler2D uTrees;
#ifdef SURFACE
out highp vec2 vUv;
flat out highp ivec4 vInfo;
flat out mediump vec2 vSun;
flat out highp int vExtra;
#else
out highp vec3 vCoat;
out highp vec2 vUv;
flat out mediump vec3 vCol;
flat out mediump float vLight;
flat out mediump int vTex;
#endif
void main() {
    uint flags = aLook.w;
    int tex = int(aLook.z);
    vec3 mid = tOrg.xyz + vec3(aMid.xyz) * tStep.xyz - tPos.xyz;
    float far = float(aMid.w) * 0.0625;
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    vUv = aUv;
#ifdef SURFACE
    vInfo = ivec4(0); vSun = vec2(0.0); vExtra = 0;
#else
    vCoat = vec3(0.0); vCol = vec3(0.0); vLight = 1.0; vTex = 0;
#endif
    if (far > 0.0 && tFog.w > 0.0 && dot(mid, mid) > far * far * tFog.w) return;
    if ((flags & 32u) != 0u && dot(mid, vec3(aNorm.xyz)) >= 0.0) return;     // krumme Flaeche: ganz oder gar nicht
#ifndef SURFACE
    if ((flags & 32u) != 0u && dot(mid + aBit.xyz * (float(aMore.y) * 0.25), aTan.xyz) > 0.0) return;      // siehe wholeFace
#endif
    if ((flags & 32u) != 0u && dot(mid, tFwd.xyz) - float(aMore.y) * 0.25 < 1.35) return;       // BENT_NEAR, die rechnet der Prozessor
    vec3 at = aPos;
    if (aNorm.w != 0 && tSun.w > 0.0) {                                     // Palme im Wind, wie swayQuad
        int n = (aNorm.w & 65535) - 1;
        ivec2 p = ivec2((n & 255) * 2, n >> 8);
        vec4 t = texelFetch(uTrees, p, 0), s = texelFetch(uTrees, p + ivec2(1, 0), 0);    // Ort, Hoehe; Takt, Biegsamkeit
        vec2 d = t.xz - tPos.xz;
        if (dot(d, d) <= 16900.0) {
            float force = tSun.w * s.y, now = tStep.w, gust = 0.55 + 0.45 * sin(now * 0.63 + s.x);
            float lean = t.w * force * (0.022 + 0.034 * gust * sin(now * 1.35 + s.x * 2.0));
            float k = clamp((at.y - t.y) / t.w, 0.0, 1.3);
            vec2 r = at.xz - t.xz;
            at.xz += lean * k * k * vec2(0.87, 0.49);
            at.y += force * 0.075 * length(r) * k * sin(now * 2.6 + s.x + (r.x - r.y) * 5.0 / t.w) * (0.5 + 0.5 * gust);
        }
    }
    gl_Position = tClip * vec4(at - tPos.xyz, 1.0);
    if ((flags & 8u) != 0u) gl_Position.z += (54000.0 * 0.003 + 1.5 * gl_Position.w) * (2.0 / 65536.0);      // Aufkleber ein wenig davor
    float z = dot(mid, tFwd.xyz);

    if (tex > 0 && tex < 128) vUv += tShift[tex - 1].xy;
    float light = float(aMore.x) * (1.0 / 255.0), mul = 256.0;
    if ((flags & 4u) == 0u && z > tFog.x) mul = max(256.0 - floor((z - tFog.x) * tFog.y), tFog.z);
#ifdef SURFACE
    light = mul >= 244.0 ? 255.0 : mul >= 216.0 ? 223.0 : mul >= 184.0 ? 191.0 : mul >= 152.0 ? 159.0 : 128.0;
    vInfo = ivec4(0, tex, int(light), int(flags & 1u));
    vSun = trunc(clamp(vec2(dot(aTan.xyz, tSun.xyz), dot(aBit.xyz, tSun.xyz)) * 110.0 * tTex[tex - 1].w, -127.0, 127.0));
#else
    int c = int(aLook.x) | (int(aLook.y) << 8);
    vec3 col = vec3(float(c >> 11), float((c >> 5) & 63), float(c & 31));
    if (tex >= 128) {                                                       // eigenes Bild, gemalt: Fassung nach der Groesse
        if ((flags & 16u) != 0u) {
            float r = 210.0 * max(z, 0.0) / tUp.w;
            vec3 f = r < 1.5 ? vec3(1.0, 0.0, 0.0) : r < 3.0 ? vec3(0.5, 0.0, 2.0 / 3.0) : vec3(0.25, 0.5, 2.0 / 3.0);
            vUv = f.yz + f.x * vec2(aUv.x, aUv.y * (2.0 / 3.0));
        }
        vLight = light;
        return;
    }
    if (tex > 0 && z - float(aMore.y) * 0.25 > tOrg.w) { col = tTex[tex - 1].rgb; tex = 0; }
    if (tex > 0) vLight = (mul >= 244.0 ? 255.0 : mul >= 216.0 ? 223.0 : mul >= 184.0 ? 191.0 : mul >= 152.0 ? 159.0 : 128.0) / 255.0;
    else if (mul < 254.0) col = floor(col * mul * (1.0 / 256.0));
    vCol = col * vec3(1.0 / 31.0, 1.0 / 63.0, 1.0 / 31.0);
    vTex = tex;
#endif
})";

static bool setupKarts();

struct StaticBlock { float pos[4], right[4], up[4], fwd[4], fog[4], clip[16], view[4], org[4], step[4], sun[4], day[4], tex[16][4], shift[16][4]; };
static constexpr int UBO_STATIC = 4, UNIT_TREES = 10;
static GLuint s_stAtlas, s_stImage, s_stSurface, s_stVbo, s_stVao[RING], s_stUbo[RING * MAX_CELLS], s_stTrees;
static uint32_t s_stRev = 0;
static bool s_stOk = false, s_stTried = false;

static GLuint staticProgram(const char* fs, bool surface) {
    const std::string vs = std::string("#version 300 es\n") + (surface ? "#define SURFACE\n" : "") + STATIC_BLOCK + VS_STATIC;
    const GLuint p = surface ? lookProgram(vs.c_str(), fs) : program(vs.c_str(), fs);
    if (!p) return 0;
    glUseProgram(p);
    glUniform1i(glGetUniformLocation(p, "uTrees"), UNIT_TREES);
    const GLuint b = glGetUniformBlockIndex(p, "Static");
    if (b != GL_INVALID_INDEX) glUniformBlockBinding(p, b, UBO_STATIC);
    return p;
}

bool staticReady() {
    if (s_stTried || !ready()) return s_stOk;
    s_stTried = true;
    if (!setupLook()) return false;
    s_stAtlas = staticProgram(FS_ATLAS, false);
    s_stImage = staticProgram(FS_IMAGE, false);
    s_stSurface = staticProgram(FS_SURFACE, true);
    if (!s_stAtlas || !s_stImage || !s_stSurface) return false;
    for (GLuint p : { s_stAtlas, s_stImage }) { glUseProgram(p); glUniform1i(glGetUniformLocation(p, "uCoat"), 4); }
    units(s_stSurface, { { "uSurf", 0 }, { "uSlope", 1 }, { "uMacro", 2 }, { "uPool", 3 }, { "uRipple", 4 }, { "uCloud", 9 } });
    glGenBuffers(1, &s_stVbo);
    glGenBuffers(RING * MAX_CELLS, s_stUbo);
    glGenVertexArrays(RING, s_stVao);
    for (int i = 0; i < RING; i++) {
        glBindVertexArray(s_stVao[i]);
        glBindBuffer(GL_ARRAY_BUFFER, s_stVbo);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, s_ibo[i]);
        const auto at = [](size_t o) { return (const void*)o; };
        constexpr GLsizei S = sizeof(StaticVert);
        glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, S, at(offsetof(StaticVert, x)));
        glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, S, at(offsetof(StaticVert, u)));
        glVertexAttribIPointer(2, 4, GL_UNSIGNED_SHORT, S, at(offsetof(StaticVert, mid)));
        glVertexAttribIPointer(3, 4, GL_SHORT, S, at(offsetof(StaticVert, n)));
        glVertexAttribPointer(4, 4, GL_BYTE, GL_TRUE, S, at(offsetof(StaticVert, t)));
        glVertexAttribPointer(5, 4, GL_BYTE, GL_TRUE, S, at(offsetof(StaticVert, b)));
        glVertexAttribIPointer(6, 4, GL_UNSIGNED_BYTE, S, at(offsetof(StaticVert, col)));
        glVertexAttribIPointer(7, 4, GL_UNSIGNED_BYTE, S, at(offsetof(StaticVert, lum)));
        for (int a = 0; a < 8; a++) glEnableVertexAttribArray(a);
    }
    glBindVertexArray(0);
    if (glGetError() != GL_NO_ERROR || !setupKarts()) return false;
    return s_stOk = true;
}

// Wie projectQuad: x = halbe Breite + Brennweite * rechts / Tiefe, iz = 54000 / Tiefe. w ist die Tiefe, geschnitten wird von selbst.
static void clipMatrix(const Camera& C, float fovY, const float view[4], float m[16]) {
    for (int i = 0; i < 3; i++) {
        m[i * 4 + 0] = (C.halfW * C.fwd[i] + C.fov * C.right[i]) * view[0] + view[2] * C.fwd[i];
        m[i * 4 + 1] = (C.halfH * C.fwd[i] - fovY * C.up[i]) * view[1] + view[3] * C.fwd[i];
        m[i * 4 + 2] = -C.fwd[i];
        m[i * 4 + 3] = C.fwd[i];
    }
    m[12] = m[13] = m[15] = 0.0f;
    m[14] = 54000.0f * 2.0f / 65536.0f;
}

// Ecken der Strecke (nur wenn sie neu ist) und die Kamera dieses Fensters
static void staticUpload(const StaticGeo& g, const Frame& f, const float view[4]) {
    if (g.rev != s_stRev && g.vertCount) {
        s_stRev = g.rev;
        glBindBuffer(GL_ARRAY_BUFFER, s_stVbo);
        glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(g.vertCount * sizeof(StaticVert)), g.verts, GL_STATIC_DRAW);
        if (s_stTrees) glDeleteTextures(1, &s_stTrees);
        glGenTextures(1, &s_stTrees);
        glActiveTexture(GL_TEXTURE0 + UNIT_TREES);
        glBindTexture(GL_TEXTURE_2D, s_stTrees);
        const int rows = g.treeCount / 256 + 1;
        std::vector<float> t((size_t)rows * 512 * 4, 0.0f);
        if (g.treeCount) memcpy(t.data(), g.trees, (size_t)g.treeCount * 8 * sizeof(float));
        glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA32F, 512, rows);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 512, rows, GL_RGBA, GL_FLOAT, t.data());
        texMode(GL_TEXTURE_2D, GL_NEAREST, GL_NEAREST, GL_CLAMP_TO_EDGE);
    }
    StaticBlock B;
    const Camera& C = f.cam;
    put3(B.pos, C.pos, C.halfW); put3(B.right, C.right, C.halfH); put3(B.up, C.up, C.fov); put3(B.fwd, C.fwd, g.fovY);
    memcpy(B.fog, g.fog, 16); memcpy(B.view, view, 16);
    clipMatrix(C, g.fovY, view, B.clip);
    put3(B.org, g.org, g.texFar); put3(B.step, g.step, lifeClock()); put3(B.sun, g.sun, g.wind); put3(B.day, g.day, 0.0f);
    memcpy(B.tex, g.tex, sizeof(B.tex)); memcpy(B.shift, g.shift, sizeof(B.shift));
    const GLuint u = s_stUbo[s_ring * MAX_CELLS + s_cellNo];
    glBindBuffer(GL_UNIFORM_BUFFER, u);
    glBufferData(GL_UNIFORM_BUFFER, sizeof(B), &B, GL_STREAM_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, UBO_STATIC, u);
    bindTex(UNIT_TREES, GL_TEXTURE_2D, s_stTrees);
    glActiveTexture(GL_TEXTURE0);
}
