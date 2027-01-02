// Lola-Kart 3D · Zeichnen mit der Grafikeinheit, siehe LuaRenderer3DGpu.h
#ifdef R3D_GPU
#include "LuaRenderer3DGpu.h"

#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#ifdef __ANDROID__
#include <android/native_window.h>
#endif

#include <atomic>
#include <math.h>
#include <mutex>
#include <algorithm>
#include <string>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <initializer_list>
#include <unordered_map>
#include <vector>

namespace R3dGpu {

static constexpr uint32_t MAX_VERTS = 260000, MAX_PRIMS = 64000;
static constexpr int      TEX_SZ = 32, RING = 3;

static Vert* s_verts = nullptr;
static Prim* s_prims = nullptr;
static std::atomic<uint32_t> s_vertCnt{0}, s_primCnt{0};
static int   s_tris = 0;

enum class State { Untried, Ready, Broken };
static State      s_state = State::Untried;
static char       s_info[160] = "noch nicht benutzt";

static EGLDisplay s_dpy = EGL_NO_DISPLAY;
static EGLContext s_ctx = EGL_NO_CONTEXT;
static EGLConfig  s_cfg;
static EGLSurface s_surf = EGL_NO_SURFACE;      // winzig und unsichtbar, solange die App keine Flaeche hergibt
static EGLSurface s_window[2] = { EGL_NO_SURFACE, EGL_NO_SURFACE };    // Flaechen der App: Handy, Fernseher

// Zwei Programme fuer die Flaechen (Texturplaetze und einfarbig / eigenes Bild), eins fuer den Himmel, eins fuer die Tiefe
static GLuint s_progAtlas, s_progImage, s_progSky, s_progDepth;
static GLint  s_uAtlasView, s_uImageView, s_uSkyOrg, s_uSkyRange, s_uSkyU, s_uSkyTop, s_uSkyGround, s_uDepthStep, s_uDepthOrg, s_uDepthSize;
static GLuint s_vao[RING], s_vbo[RING], s_ibo[RING], s_emptyVao;
static int    s_ring = 0;
static GLuint s_atlas = 0;
static uint32_t s_atlasRev = 0;
static bool   s_atlasValid = false;

// Bildziel. Im geteilten Bild hat jedes Fenster darin seinen Platz.
static GLuint s_fbo = 0, s_colorTex = 0, s_depthTex = 0;
static GLuint s_fbo2 = 0, s_colorTex2 = 0, s_plainFbo2 = 0;     // zweites Bildziel, siehe otherPicture()
static int    s_w = 0, s_h = 0;
struct Cell { int x = 0, y = 0, w = 0, h = 0; };
static Cell   s_cell;                        // hier wird gerade gezeichnet
static int    s_cellNo = 0, s_wantW = 0, s_wantH = 0, s_wantX = 0, s_wantY = 0;
// Geteiltes Bild: Jedes Fenster rechnet in Bildzielen seiner eigenen Groesse (s_w, s_h, s_fbo und alle Zwischenbilder) und kommt
// fertig in das ganze Bild s_pic. Im grossen Bildziel muesste die Grafikeinheit bei jedem Durchgang auch die anderen Haelften
// anfassen. s_onPic: s_fbo und s_w meinen gerade das ganze Bild, die des Fensters liegen solange in s_win.
struct Target { GLuint fbo = 0, tex = 0; int w = 0, h = 0; };
static Target s_pic, s_win;
static bool   s_windowed = false, s_onPic = false, s_winOpen = false, s_picClear = false;
static Cell   s_winAt;                        // Platz des laufenden Fensters im ganzen Bild
static int    s_picW = 0, s_picH = 0;        // Masse des laufenden Bildes
static int    s_mixedFor = 0;                 // Bild mit so vielen Punkten hat ungleiche Fenster, dort lohnt es nicht
static bool   s_clearDue = false;             // das Bildziel muss vor dem ersten Malen noch geleert werden
static bool   s_open = false;                // in diesem Bild steht schon etwas im Bildziel
static bool   s_canvas = false;              // was jetzt gezeichnet wird, gehoert ins Bildziel

// Kleiner Tiefenpuffer fuer Fragen wie "ist das verdeckt?": kommt ein bis zwei Bilder spaeter an, ohne dass jemand wartet
struct Depth { GLuint tex = 0, fbo = 0, pbo = 0; int w = 0, h = 0, stepX = 1, stepY = 1; Cell cell; GLsync sent = nullptr; bool fresh = false; };
static Depth  s_depths[MAX_CELLS];

struct ImageTex { GLuint tex; int w, h; };
static std::unordered_map<const DecodedPng*, ImageTex> s_images;
static std::mutex s_changedMtx;
static std::vector<const DecodedPng*> s_changed;
static bool s_changedAll = false;

static std::vector<uint32_t> s_index;
static std::vector<int> s_glass;
static GLuint s_mirrorPano = 0;
static bool   s_lit = false, s_worldOpen = false;
static void   worldDone();

static GLuint s_query[RING];
static bool   s_hasQuery = false, s_queryUsed[RING] = {};
static int    s_queryAt = 0;
static uint32_t s_gpuUs = 0;
static PFNGLGETQUERYOBJECTUI64VEXTPROC s_getQuery64 = nullptr;

static uint32_t nowUs() {
    timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint32_t)((uint64_t)t.tv_sec * 1000000u + (uint64_t)t.tv_nsec / 1000u);
}

static bool fail(const char* what) {
    snprintf(s_info, sizeof(s_info), "geht nicht: %s (EGL %x, GL %x)", what, (unsigned)eglGetError(),
             s_ctx != EGL_NO_CONTEXT ? (unsigned)glGetError() : 0u);
    s_state = State::Broken;
    return false;
}

// ===== Programme =====

static const char* VS_FACE = R"(#version 300 es
layout(location = 0) in highp vec3 aPos;      // Bildpunkt x, y und iz
layout(location = 1) in highp vec2 aUv;
layout(location = 2) in highp uint aCol;
layout(location = 3) in highp uvec2 aLook;    // Texturplatz, Helligkeit
layout(location = 5) in mediump uint aFlags;
layout(location = 6) in highp uvec2 aCoat;    // Platz im Spiegelbild des Klarlacks
uniform highp vec4 uView;                     // 2 / Breite, 2 / Hoehe, Ecke des Fensters
out highp vec3 vCoat;
out highp vec2 vUv;
flat out mediump vec3 vCol;
flat out mediump float vLight;
flat out mediump int vTex;
void main() {
    // iz laeuft im Bild linear und ist die Tiefe (gross = nah); w sorgt fuer die richtige Verzerrung der Texturen
    highp float w = 54000.0 / aPos.z;
    gl_Position = vec4(aPos.xy * uView.xy + uView.zw, aPos.z * (2.0 / 65536.0) - 1.0, 1.0) * w;
    vUv = aUv;
    vCol = vec3(float(aCol >> 11), float((aCol >> 5) & 63u), float(aCol & 31u)) * vec3(1.0 / 31.0, 1.0 / 63.0, 1.0 / 31.0);
    vLight = float(aLook.y) * (1.0 / 255.0);
    vTex = int(aLook.x);
    vCoat = vec3(vec2(aCoat) * (1.0 / 65535.0), (aFlags & 2u) != 0u ? 1.0 : 0.0);
})";

// Dieselbe Wahl der Texturstufe wie pickMip: Dichte laengs und quer geometrisch gemittelt
static const char* FS_ATLAS = R"(#version 300 es
precision highp float;
precision mediump sampler2DArray;
uniform sampler2DArray uAtlas;
in vec2 vUv;
flat in mediump vec3 vCol;
flat in mediump float vLight;
flat in mediump int vTex;
in highp vec3 vCoat;
uniform mediump sampler2D uCoat;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
void main() {
    vec2 t = vUv * 32.0, dx = dFdx(t), dy = dFdy(t);
    vec3 c = vCol;
    if (vTex != 0) {
        float d = dot(dx, dx) * dot(dy, dy);
        int mip = d > 4.0 ? clamp(int(ceil((log2(d) - 2.0) * 0.25)), 0, 4) : 0;
        ivec2 p = (ivec2(floor(t)) & 31) >> mip;
        c = texelFetch(uAtlas, ivec3(p, vTex - 1), mip).rgb * vLight;
    }
    if (vCoat.z > 0.5) { mediump vec4 e = textureLod(uCoat, vCoat.xy, 0.0); c = mix(c, e.rgb, e.a); }
    oCol = vec4(c, 1.0);
    oInfo = vec4(0.0, 0.5, 0.5, float(vTex) / 255.0);
})";

static const char* FS_IMAGE = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage;
in vec2 vUv;
flat in mediump vec3 vCol;
flat in mediump float vLight;
flat in mediump int vTex;
in highp vec3 vCoat;
uniform mediump sampler2D uCoat;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
void main() {
    vec3 c = textureLod(uImage, vUv, 0.0).rgb * vLight;
    if (vCoat.z > 0.5) { mediump vec4 e = textureLod(uCoat, vCoat.xy, 0.0); c = mix(c, e.rgb, e.a); }
    oCol = vec4(c, 1.0);
    oInfo = vec4(0.0, 0.5, 0.5, 127.0 / 255.0);
})";

// Ein Dreieck ueber das ganze Bild, in der groessten Entfernung
static const char* VS_FULL = R"(#version 300 es
void main() {
    vec2 p = vec2(float((gl_VertexID & 1) << 2), float((gl_VertexID & 2) << 1)) - 1.0;
    gl_Position = vec4(p, -1.0, 1.0);
})";

static const char* FS_SKY = R"(#version 300 es
precision highp float;
precision highp int;
uniform mediump sampler2D uPano;
uniform ivec2 uOrg;
uniform ivec4 uRange;        // Oberkante, Unterkante, Hoehe im Bild, 1 = Panorama
uniform vec2 uU;             // Spalte am linken Rand, Spalten je Bildpunkt
uniform mediump vec3 uTop, uGround;
out mediump vec4 oCol;
void main() {
    ivec2 at = ivec2(gl_FragCoord.xy) - uOrg;
    int y = at.y;
    if (uRange.w == 0 || y < uRange.x) { oCol = vec4(uTop, 1.0); return; }
    if (y >= uRange.y) { oCol = vec4(uGround, 1.0); return; }
    ivec2 sz = textureSize(uPano, 0);
    int sx = int(floor(uU.x + float(at.x) * uU.y)) % sz.x;
    oCol = vec4(texelFetch(uPano, ivec2(sx, clamp((y - uRange.x) * sz.y / uRange.z, 0, sz.y - 1)), 0).rgb, 1.0);
})";

// Kleiner Tiefenpuffer: jeder uStep-te Bildpunkt, als zwei Bytes
static const char* FS_DEPTH = R"(#version 300 es
precision highp float;
uniform highp sampler2D uDepth;
uniform ivec2 uStep, uOrg, uSize;
out vec4 oCol;
void main() {
    float iz = min(floor(texelFetch(uDepth, uOrg + min(ivec2(gl_FragCoord.xy) * uStep, uSize - 1), 0).r * 65536.0), 65535.0);
    float hi = floor(iz / 256.0);
    oCol = vec4((iz - hi * 256.0) / 255.0, hi / 255.0, 0.0, 1.0);
})";

// Fertiges Bild auf die Flaeche der App: erste Zeile oben
static const char* VS_SHOW = R"(#version 300 es
uniform highp vec4 uRect;
out highp vec2 vUv;
void main() {
    vec2 p = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1));
    vUv = vec2(p.x, 1.0 - p.y);
    gl_Position = vec4(mix(uRect.xy, uRect.zw, p), 0.0, 1.0);
})";
static const char* FS_SHOW = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage;
in vec2 vUv;
out mediump vec4 oCol;
void main() { oCol = vec4(textureLod(uImage, vUv, 0.0).rgb, 1.0); })";
static GLuint s_progShow, s_cpuTex = 0;
static GLint  s_uShowRect;
static int    s_cpuW = 0, s_cpuH = 0;

static GLuint compile(GLenum kind, const char* src) {
    const GLuint s = glCreateShader(kind);
    glShaderSource(s, 1, &src, nullptr);
    glCompileShader(s);
    GLint ok = 0;
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[600] = "";
        glGetShaderInfoLog(s, sizeof(log), nullptr, log);
        fprintf(stderr, "R3dGpu shader: %s\n", log);
        glDeleteShader(s);
        return 0;
    }
    return s;
}

static GLuint program(const char* vs, const char* fs) {
    const GLuint a = compile(GL_VERTEX_SHADER, vs), b = compile(GL_FRAGMENT_SHADER, fs);
    if (!a || !b) return 0;
    const GLuint p = glCreateProgram();
    glAttachShader(p, a);
    glAttachShader(p, b);
    glLinkProgram(p);
    glDeleteShader(a);
    glDeleteShader(b);
    GLint ok = 0;
    glGetProgramiv(p, GL_LINK_STATUS, &ok);
    return ok ? p : 0;
}

// ===== Einrichten =====

#ifdef __ANDROID__
static constexpr EGLint WINDOW_BIT = EGL_WINDOW_BIT;
#else
static constexpr EGLint WINDOW_BIT = 0;
#endif
static GLuint target2D(GLenum fmt, int w, int h);
static GLuint noDepth();                              // das Bildziel ohne Tiefe, damit man die Tiefe lesen kann
static void   otherPicture();                         // ab jetzt ins zweite Bildziel malen, das erste darf gelesen werden
static void   dropChanged();
// Messprogramm: Teile im laufenden Bild abschalten und die Zeiten vergleichen (g_gpuSkip)
#ifdef R3D_GPU_AB
int g_gpuSkip = 0;
#define SKIP(bit) ((g_gpuSkip & (bit)) != 0)
#else
#define SKIP(bit) false
#endif
#include "LuaRenderer3DGpuCanvas.h"
static void shadowKarts(const float* rows);
#if __has_include("LuaRenderer3DGpuLight.h")
#define R3D_GPU_LIGHT
#include "LuaRenderer3DGpuLight.h"
#else
bool lightOn() { return false; }
#endif
#include "LuaRenderer3DGpuLook.h"

#include "LuaRenderer3DGpuParticles.h"
static GLuint imageTex(const DecodedPng* p);
#include "LuaRenderer3DGpuFur.h"
#include "LuaRenderer3DGpuGrass.h"
#include "LuaRenderer3DGpuStatic.h"
#include "LuaRenderer3DGpuKart.h"
#include "LuaRenderer3DGpuMeshes.h"
void worldView(const View& v) { s_view = v; }

static bool setup() {
    s_dpy = eglGetDisplay(EGL_DEFAULT_DISPLAY);
#ifndef __ANDROID__
    // Ohne Bildschirm (Simulator): die Anzeige ohne Fenstersystem nehmen
    if (s_dpy == EGL_NO_DISPLAY || !eglInitialize(s_dpy, nullptr, nullptr)) {
        auto get = (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
        if (get) s_dpy = get(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr);
    }
#endif
    if (s_dpy == EGL_NO_DISPLAY || !eglInitialize(s_dpy, nullptr, nullptr)) return fail("keine Anzeige");
    const EGLint want[] = { EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_PBUFFER_BIT | WINDOW_BIT,
                            EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_DEPTH_SIZE, 0, EGL_NONE };
    EGLint n = 0;
    if (!eglChooseConfig(s_dpy, want, &s_cfg, 1, &n) || n < 1) return fail("kein OpenGL ES 3");
    eglBindAPI(EGL_OPENGL_ES_API);
    const EGLint ctxAttr[] = { EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE };
    s_ctx = eglCreateContext(s_dpy, s_cfg, EGL_NO_CONTEXT, ctxAttr);
    const EGLint pb[] = { EGL_WIDTH, 16, EGL_HEIGHT, 16, EGL_NONE };
    s_surf = eglCreatePbufferSurface(s_dpy, s_cfg, pb);
    if (s_ctx == EGL_NO_CONTEXT || !eglMakeCurrent(s_dpy, s_surf, s_surf, s_ctx)) return fail("kein Kontext");

    s_progAtlas = program(VS_FACE, FS_ATLAS);
    s_progImage = program(VS_FACE, FS_IMAGE);
    s_progSky   = program(VS_FULL, FS_SKY);
    s_progDepth = program(VS_FULL, FS_DEPTH);
    s_progShow  = program(VS_SHOW, FS_SHOW);
    if (!s_progAtlas || !s_progImage || !s_progSky || !s_progDepth || !s_progShow || !setupCanvas()) return fail("Programme");
#ifdef R3D_GPU_LIGHT
    if (!setupLight()) return fail("Programme fuer Licht");
#endif
    s_uShowRect = glGetUniformLocation(s_progShow, "uRect");
    s_uSkyOrg    = glGetUniformLocation(s_progSky, "uOrg");
    s_uDepthOrg  = glGetUniformLocation(s_progDepth, "uOrg");
    s_uDepthSize = glGetUniformLocation(s_progDepth, "uSize");
    s_uAtlasView = glGetUniformLocation(s_progAtlas, "uView");
    s_uImageView = glGetUniformLocation(s_progImage, "uView");
    s_uSkyRange  = glGetUniformLocation(s_progSky, "uRange");
    s_uSkyU      = glGetUniformLocation(s_progSky, "uU");
    s_uSkyTop    = glGetUniformLocation(s_progSky, "uTop");
    s_uSkyGround = glGetUniformLocation(s_progSky, "uGround");
    s_uDepthStep = glGetUniformLocation(s_progDepth, "uStep");

    glGenVertexArrays(1, &s_emptyVao);
    glGenVertexArrays(RING, s_vao);
    glGenBuffers(RING, s_vbo);
    glGenBuffers(RING, s_ibo);
    for (int i = 0; i < RING; i++) {
        glBindVertexArray(s_vao[i]);
        glBindBuffer(GL_ARRAY_BUFFER, s_vbo[i]);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, s_ibo[i]);
        const auto at = [](size_t o) { return (const void*)o; };
        glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(Vert), at(offsetof(Vert, x)));
        glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(Vert), at(offsetof(Vert, u)));
        glVertexAttribIPointer(2, 1, GL_UNSIGNED_SHORT, sizeof(Vert), at(offsetof(Vert, col)));
        glVertexAttribIPointer(3, 2, GL_UNSIGNED_BYTE, sizeof(Vert), at(offsetof(Vert, tex)));
        glVertexAttribIPointer(4, 2, GL_BYTE, sizeof(Vert), at(offsetof(Vert, lu)));
        glVertexAttribIPointer(5, 1, GL_UNSIGNED_BYTE, sizeof(Vert), at(offsetof(Vert, flags)));
        glVertexAttribIPointer(6, 2, GL_UNSIGNED_SHORT, sizeof(Vert), at(offsetof(Vert, cu)));
        for (int a = 0; a < 7; a++) glEnableVertexAttribArray(a);
    }
    for (GLuint p : { s_progAtlas, s_progImage }) { glUseProgram(p); glUniform1i(glGetUniformLocation(p, "uCoat"), 4); }
    const char* ext = (const char*)glGetString(GL_EXTENSIONS);
    s_getQuery64 = (PFNGLGETQUERYOBJECTUI64VEXTPROC)eglGetProcAddress("glGetQueryObjectui64vEXT");
#ifdef R3D_GPU_AB
    // Nur im Messprogramm: Die Zeitmessung bremst das S21 stark (Freibad mit allem 42 statt 55 Bilder je Sekunde)
    s_hasQuery = ext && strstr(ext, "GL_EXT_disjoint_timer_query") && s_getQuery64;
#endif
    if (s_hasQuery) glGenQueries(RING, s_query);
    if (glGetError() != GL_NO_ERROR) return fail("Puffer");
    s_verts = (Vert*)malloc(sizeof(Vert) * MAX_VERTS);
    s_prims = (Prim*)malloc(sizeof(Prim) * MAX_PRIMS);
    if (!s_verts || !s_prims) return fail("Speicher");
    snprintf(s_info, sizeof(s_info), "%s", (const char*)glGetString(GL_RENDERER));
    s_state = State::Ready;
    return true;
}

static bool useSurface(EGLSurface to) {
    if (eglGetCurrentContext() == s_ctx && eglGetCurrentSurface(EGL_DRAW) == to) return true;
    return eglMakeCurrent(s_dpy, to, to, s_ctx);
}

bool ready() {
    if (s_state == State::Untried) setup();
    if (s_state != State::Ready) return false;
    // Die App startet ihren Zeichenthread nach einer Pause neu, dann muss der Kontext mit umziehen
    return eglGetCurrentContext() == s_ctx || useSurface(s_surf) || fail("Kontext haengt an anderem Thread");
}

static GLuint target2D(GLenum fmt, int w, int h) {
    GLuint t;
    glGenTextures(1, &t);
    glBindTexture(GL_TEXTURE_2D, t);
    if (fmt) glTexStorage2D(GL_TEXTURE_2D, 1, fmt, w, h);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    return t;
}

static void toWindow() {
    if (!s_onPic) return;
    s_onPic = false;
    s_fbo = s_win.fbo; s_colorTex = s_win.tex; s_w = s_win.w; s_h = s_win.h;
}
static void toPicture() {
    if (s_onPic || !s_windowed) return;
    s_onPic = true;
    s_win = { s_fbo, s_colorTex, s_w, s_h };
    s_fbo = s_pic.fbo; s_colorTex = s_pic.tex; s_w = s_pic.w; s_h = s_pic.h;
    glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
    glViewport(0, 0, s_w, s_h);
    glDisable(GL_SCISSOR_TEST);
    if (s_picClear) { glClearColor(0.0f, 0.0f, 0.0f, 1.0f); glClear(GL_COLOR_BUFFER_BIT); s_picClear = false; }
}
// Das fertige Fenster an seinen Platz im ganzen Bild
static void closeWindow() {
    if (!s_winOpen) return;
    s_winOpen = false;
    const GLuint from = s_colorTex;
    const Cell at = s_winAt;
    toPicture();
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_BLEND);
    glDisable(GL_CULL_FACE);
    glViewport(at.x, at.y, at.w, at.h);
    glUseProgram(s_progShow);
    glUniform4f(s_uShowRect, -1.0f, 1.0f, 1.0f, -1.0f);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, from);
    glBindVertexArray(s_emptyVao);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    glViewport(0, 0, s_w, s_h);
}
static bool ensurePicture(int w, int h) {
    if (s_pic.w == w && s_pic.h == h) return true;
    if (s_pic.fbo) { glDeleteFramebuffers(1, &s_pic.fbo); glDeleteTextures(1, &s_pic.tex); }
    s_pic.tex = target2D(GL_RGBA8, w, h);
    glGenFramebuffers(1, &s_pic.fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, s_pic.fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, s_pic.tex, 0);
    s_pic.w = w; s_pic.h = h;
    return glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
}

static bool ensureTarget(int w, int h) {
    if (s_w == w && s_h == h) return true;
    if (s_fbo) { glDeleteFramebuffers(1, &s_fbo); glDeleteTextures(1, &s_colorTex); glDeleteTextures(1, &s_depthTex); }
    if (s_fbo2) { glDeleteFramebuffers(1, &s_fbo2); glDeleteFramebuffers(1, &s_plainFbo2); glDeleteTextures(1, &s_colorTex2); s_fbo2 = 0; }
    s_colorTex = target2D(GL_RGBA8, w, h);
    s_depthTex = target2D(GL_DEPTH_COMPONENT24, w, h);
    glGenFramebuffers(1, &s_fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, s_colorTex, 0);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, s_depthTex, 0);
    s_w = w; s_h = h;
    return glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE && glGetError() == GL_NO_ERROR;
}

static GLuint noDepth() { return s_plainFbo; }

// Das fertige Bild noch einmal durch ein Programm schicken: Statt es wegzukopieren und die Tiefe ab- und wieder
// anzuhaengen (das S21 fiel damit am Strand von 60 auf 26 Bilder), tauschen zwei feste Bildziele die Rollen.
static void otherPicture() {
    if (!s_fbo2) {
        s_colorTex2 = target2D(GL_RGBA8, s_w, s_h);
        glGenFramebuffers(1, &s_fbo2);
        glBindFramebuffer(GL_FRAMEBUFFER, s_fbo2);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, s_colorTex2, 0);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, s_depthTex, 0);
        glGenFramebuffers(1, &s_plainFbo2);
        glBindFramebuffer(GL_FRAMEBUFFER, s_plainFbo2);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, s_colorTex2, 0);
    }
    std::swap(s_fbo, s_fbo2);
    std::swap(s_colorTex, s_colorTex2);
    std::swap(s_plainFbo, s_plainFbo2);
}

static bool ensureDepth(Depth& d, int w, int h) {
    if (d.w == w && d.h == h) return true;
    if (d.fbo) { glDeleteFramebuffers(1, &d.fbo); glDeleteTextures(1, &d.tex); }
    if (d.sent) { glDeleteSync(d.sent); d.sent = nullptr; }
    if (!d.pbo) glGenBuffers(1, &d.pbo);
    d.tex = target2D(GL_RGBA8, w, h);
    glGenFramebuffers(1, &d.fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, d.fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, d.tex, 0);
    glBindBuffer(GL_PIXEL_PACK_BUFFER, d.pbo);
    glBufferData(GL_PIXEL_PACK_BUFFER, (GLsizeiptr)w * h * 4, nullptr, GL_STREAM_READ);
    glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
    d.w = w; d.h = h;
    return glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
}

// ===== Texturen =====

static void uploadAtlas(const Frame& f) {
    if (s_atlasValid && s_atlasRev == f.texRev) return;
    if (!s_atlas) {
        glGenTextures(1, &s_atlas);
        glBindTexture(GL_TEXTURE_2D_ARRAY, s_atlas);
        glTexStorage3D(GL_TEXTURE_2D_ARRAY, f.texMips, GL_RGB565, TEX_SZ, TEX_SZ, f.texCount);
        glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MIN_FILTER, GL_NEAREST_MIPMAP_NEAREST);
        glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    }
    glBindTexture(GL_TEXTURE_2D_ARRAY, s_atlas);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 2);
    // Im Speicher ist jede Stufe 32 x 32 gross mit Bloecken gleicher Farbe: je Block genuegt ein Punkt
    uint16_t buf[TEX_SZ * TEX_SZ];
    for (int mip = 0; mip < f.texMips; mip++) {
        const int n = TEX_SZ >> mip;
        for (int slot = 0; slot < f.texCount; slot++) {
            const int page = mip * f.texCount + slot;
            const uint8_t*  idx = f.texIdx + page * TEX_SZ * TEX_SZ;
            const uint16_t* pal = f.texPal + (page * f.texShades + f.texShades - 1) * f.palColors;      // hellste Stufe
            for (int y = 0; y < n; y++) for (int x = 0; x < n; x++) buf[y * n + x] = pal[idx[((y << mip) * TEX_SZ) + (x << mip)]];
            glTexSubImage3D(GL_TEXTURE_2D_ARRAY, mip, 0, 0, slot, n, n, 1, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, buf);
        }
    }
    s_atlasRev = f.texRev;
    s_atlasValid = true;
}

static std::atomic<bool> s_anyChanged{false};

static void dropChanged() {
    if (!s_anyChanged.exchange(false)) return;
    std::lock_guard<std::mutex> lk(s_changedMtx);
    if (s_changedAll) {
        for (auto& it : s_images) glDeleteTextures(1, &it.second.tex);
        s_images.clear();
        dropPainted(nullptr);
        s_atlasValid = false;
    } else {
        for (const DecodedPng* p : s_changed) {
            dropPainted(p);
            auto it = s_images.find(p);
            if (it == s_images.end()) continue;
            glDeleteTextures(1, &it->second.tex);
            s_images.erase(it);
        }
    }
    s_changed.clear();
    s_changedAll = false;
}

static GLuint imageTex(const DecodedPng* p) {
    if (!p || !p->rgb || p->w <= 0 || p->h <= 0) return 0;
    auto it = s_images.find(p);
    if (it != s_images.end()) {
        if (it->second.w == p->w && it->second.h == p->h) return it->second.tex;
        glDeleteTextures(1, &it->second.tex);
        s_images.erase(it);
    }
    const GLuint t = target2D(GL_RGB565, p->w, p->h);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 2);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, p->w, p->h, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, p->rgb);
    s_images[p] = { t, p->w, p->h };
    return t;
}

void imageChanged(const DecodedPng* png) {
    std::lock_guard<std::mutex> lk(s_changedMtx);
    if (png) s_changed.push_back(png);
    else s_changedAll = true;
    s_anyChanged = true;
}

// ===== Ein Bild =====

void begin() {
    s_vertCnt.store(0, std::memory_order_relaxed);
    s_primCnt.store(0, std::memory_order_relaxed);
}

Vert* reserve(int n, uint8_t image) {
    const uint32_t p = s_primCnt.fetch_add(1, std::memory_order_relaxed);
    if (p >= MAX_PRIMS) return nullptr;
    const uint32_t v = s_vertCnt.fetch_add((uint32_t)n, std::memory_order_relaxed);
    if (v + (uint32_t)n > MAX_VERTS) { s_prims[p] = { 0, 0, 0 }; return nullptr; }
    s_prims[p] = { v, (uint8_t)n, image };
    return s_verts + v;
}

int triangles() { return s_tris; }

static void color3(GLint loc, uint16_t c) {
    glUniform3f(loc, (float)(c >> 11) / 31.0f, (float)((c >> 5) & 63) / 63.0f, (float)(c & 31) / 31.0f);
}

void target(int w, int h, int x, int y, int cell) {
    s_wantW = w; s_wantH = h;
    s_cellNo = cell < 0 ? 0 : cell >= MAX_CELLS ? MAX_CELLS - 1 : cell;
    s_wantX = x; s_wantY = y;
}

// Zieht das Bildziel dieses Bildes auf: erst aufraeumen, dann leeren
static bool openTarget(int w, int h) {
    if (s_open && (s_picW != s_wantW || s_picH != s_wantH)) abandon();
    if (s_open && s_windowed && (w != (s_onPic ? s_win : Target{ 0, 0, s_w, s_h }).w || h != (s_onPic ? s_win : Target{ 0, 0, s_w, s_h }).h)) { s_mixedFor = s_picW * s_picH; abandon(); }
    if (s_open) {
        flushQuads();
        if (s_windowed) { closeWindow(); toWindow(); s_clearDue = s_winOpen = true; }
        return true;
    }
    tidyCanvas();
    toWindow();
    s_picW = s_wantW; s_picH = s_wantH;
    s_windowed = (w < s_picW || h < s_picH) && s_mixedFor != s_picW * s_picH;
    s_winOpen = s_picClear = s_windowed;
    if (!ensureTarget(s_windowed ? w : s_picW, s_windowed ? h : s_picH) || (s_windowed && !ensurePicture(s_picW, s_picH))) return fail("Bildziel");
    for (Depth& d : s_depths) d.fresh = false;
    if (s_hasQuery) {
        s_queryAt = (s_queryAt + 1) % RING;
        if (s_queryUsed[s_queryAt]) {                         // Ergebnis von vor drei Bildern, liegt laengst bereit
            GLuint64 ns = 0;
            s_getQuery64(s_query[s_queryAt], GL_QUERY_RESULT_EXT, &ns);
            s_gpuUs = (uint32_t)(ns / 1000u);
        }
        glBeginQuery(GL_TIME_ELAPSED_EXT, s_query[s_queryAt]);
    }
    glDisable(GL_DITHER);
    glDisable(GL_CULL_FACE);
    s_open = s_clearDue = true;                               // geleert wird erst beim ersten Malen, das spart einen Durchgang
    return true;
}

static void sendDepths();
static bool ensureDepthLater(Depth& d, const Frame& f) {
    const bool resize = d.w != f.zw || d.h != f.zh;
    if (resize) {
        const bool ok = ensureDepth(d, f.zw, f.zh);
        glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
        if (!ok) return false;
    }
    d.stepX = f.zStepX; d.stepY = f.zStepY; d.cell = s_cell;
    return true;
}

bool scene(const Frame& f) {
    if (!ready()) return false;
    dropChanged();
    if (!openTarget(f.w, f.h)) return false;
    sendDepths();                                             // vom Fenster davor, seine Tiefe wird gleich geloescht
    s_winAt = { s_wantX, s_wantY, f.w, f.h };
    s_cell = s_windowed ? Cell{ 0, 0, f.w, f.h } : s_winAt;
    Depth& d = s_depths[s_cellNo];
    d.fresh = ensureDepthLater(d, f);
    if (f.texIdx && f.texPal) uploadAtlas(f);

    // Flaechen nach Bild sortieren, sonst muesste die Grafikeinheit staendig die Textur wechseln
    const int prims = (int)(s_primCnt.load() < MAX_PRIMS ? s_primCnt.load() : MAX_PRIMS);
    const uint32_t verts = s_vertCnt.load() < MAX_VERTS ? s_vertCnt.load() : MAX_VERTS;
    uint32_t start[257] = {};
    for (int i = 0; i < prims; i++) if (s_prims[i].n > 2) start[s_prims[i].image + 1] += (uint32_t)(s_prims[i].n - 2) * 3;
    for (int i = 0; i < 256; i++) start[i + 1] += start[i];
    const uint32_t indices = start[256];
    s_index.resize(indices);
    uint32_t at[256];
    memcpy(at, start, sizeof(at));
    const auto fan = [&](const Prim& p) {
        uint32_t* d = s_index.data() + at[p.image];
        for (int k = 1; k + 1 < p.n; k++) { *d++ = p.first; *d++ = p.first + k; *d++ = p.first + k + 1; }
        if (p.n > 2) at[p.image] += (uint32_t)(p.n - 2) * 3;
    };
    s_glass.clear();
    for (int i = 0; i < prims; i++) { if (s_prims[i].image == P_GLASS) s_glass.push_back(i); else fan(s_prims[i]); }
    // Edelsteine: erst alle Rueckseiten, dann die Vorderseiten, jeweils von hinten nach vorn
    uint32_t glassBack = 0;
    if (!s_glass.empty()) {
        std::sort(s_glass.begin(), s_glass.end(), [](int a, int b) {
            const Vert& p = s_verts[s_prims[a].first]; const Vert& q = s_verts[s_prims[b].first];
            if ((p.flags ^ q.flags) & VF_BACK) return (p.flags & VF_BACK) != 0;
            return p.iz != q.iz ? p.iz < q.iz : p.x < q.x;
        });
        for (int i : s_glass) { fan(s_prims[i]); if (s_verts[s_prims[i].first].flags & VF_BACK) glassBack = at[P_GLASS] - start[P_GLASS]; }
    }
    // Feste Flaechen dahinter: nur die Nummern der Ecken, die selbst liegen schon auf der Grafikeinheit
    uint32_t fixedAt[257] = {}, fixedOne[256] = {};              // fixedOne: so viele davon sind einseitig, sie kommen zuerst
    const StaticGeo* F = f.fixed;
    if (F) {
        for (int i = 0; i < F->runCount; i++) { const StaticRun& r = F->runs[i]; fixedAt[r.image + 1] += r.count; if (!r.both) fixedOne[r.image] += r.count; }
        fixedAt[0] = indices;
        for (int i = 0; i < 256; i++) fixedAt[i + 1] += fixedAt[i];
        s_index.resize(fixedAt[256]);
        uint32_t* d = s_index.data() + indices;
        for (int i = 0; i < F->runCount; i++) { memcpy(d, F->index + F->runs[i].first, F->runs[i].count * sizeof(uint32_t)); d += F->runs[i].count; }
    }
    s_tris = (int)(s_index.size() / 3);

    s_ring = (s_ring + 1) % RING;
    glBindVertexArray(s_vao[s_ring]);
    glBindBuffer(GL_ARRAY_BUFFER, s_vbo[s_ring]);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(verts * sizeof(Vert)), s_verts, GL_STREAM_DRAW);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, (GLsizeiptr)(s_index.size() * sizeof(uint32_t)), s_index.data(), GL_STREAM_DRAW);

    // Effekte, Wetter und Licht brauchen die Szene erst einmal wie gemalt, sonst geht es gleich ins Bildziel
    static Look NONE;
    const Look& L = f.look ? *f.look : NONE;
    const auto count = [&](int k) { return (GLsizei)(start[k + 1] - start[k]); };
    const auto draw = [&](int k) { glDrawElements(GL_TRIANGLES, count(k), GL_UNSIGNED_INT, (const void*)(size_t)(start[k] * sizeof(uint32_t))); };
    bool lit = false;
#ifdef R3D_GPU_LIGHT
    lit = lightOn() && !SKIP(64);
#endif
    s_lookOn = lit || L.fx || L.atmo || L.dome;
    const bool liquid = count(P_LAVA) > 0 || count(P_WATER) > 0;
    const GLuint pano = f.pano && !L.dome ? imageTex(f.pano) : 0;
    s_cam = f.cam;
    if (s_lookOn || liquid) {
        if (!setupLook()) return fail("Programme fuer Effekte");
        if (!ensureLookTargets()) return fail("Bildziele fuer Effekte");
        uploadLook(L);
        fillView(f, L, pano);
    }
    s_kaNow = nullptr;
    const float vx = 2.0f / (float)s_w, vy = 2.0f / (float)s_h, ox = (float)s_cell.x * vx - 1.0f, oy = (float)s_cell.y * vy - 1.0f;
    const float view[4] = { vx, vy, ox, oy };
    if (F && f.karts) kartUpload(*f.karts, f, view);
#ifdef R3D_GPU_LIGHT
    lit = lit && s_pResolveLit;
    lightShadow(lightView(), f.world ? *f.world : WorldGeo{});       // auch ohne Licht, es raeumt dann auf
#endif
    const GLuint into = s_lookOn ? s_sceneFbo : s_fbo;
    glBindFramebuffer(GL_FRAMEBUFFER, into);
    glViewport(0, 0, s_w, s_h);
    glBindVertexArray(s_vao[s_ring]);
    glEnable(GL_SCISSOR_TEST);
    glScissor(s_cell.x, s_cell.y, s_cell.w, s_cell.h);
    glDisable(GL_BLEND);
    glEnable(GL_DEPTH_TEST);
    glDepthMask(GL_TRUE);
    glDepthFunc(GL_GREATER);
    glClearDepthf(0.0f);
    glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
    if (s_lookOn || s_clearDue || (s_cell.w == s_w && s_cell.h == s_h)) {
        // Ganz loeschen ist auf dem Handy umsonst, ein Ausschnitt nicht. Die Szene darf das auch im geteilten Bild: Ein
        // Fenster ist schon fertig gerechnet, bevor das naechste anfaengt
        forget(s_lookOn ? 2 : 1, true, s_lookOn || s_clearDue);
        glDisable(GL_SCISSOR_TEST);
        glClear(GL_DEPTH_BUFFER_BIT | GL_COLOR_BUFFER_BIT);
        glEnable(GL_SCISSOR_TEST);
        if (!s_lookOn) s_clearDue = false;
    } else glClear(GL_DEPTH_BUFFER_BIT | GL_COLOR_BUFFER_BIT);

    if (L.coat && s_coatTex) bindTex(4, GL_TEXTURE_2D, s_coatTex);
    glActiveTexture(GL_TEXTURE0);
    const auto drawFixed = [&](int k, GLuint prog) {
        if (fixedAt[k + 1] == fixedAt[k]) return false;
        glUseProgram(prog);
        glBindVertexArray(s_stVao[s_ring]);
        const auto part = [](uint32_t from, uint32_t n) { if (n) glDrawElements(GL_TRIANGLES, (GLsizei)n, GL_UNSIGNED_INT, (const void*)(size_t)(from * sizeof(uint32_t))); };
        glEnable(GL_CULL_FACE);
        part(fixedAt[k], fixedOne[k]);
        glDisable(GL_CULL_FACE);
        part(fixedAt[k] + fixedOne[k], fixedAt[k + 1] - fixedAt[k] - fixedOne[k]);
        glBindVertexArray(s_vao[s_ring]);
        return true;
    };
    if (F) {
        staticUpload(*F, f, view);
        drawKarts(f);
        glBindTexture(GL_TEXTURE_2D_ARRAY, s_atlas);
        drawFixed(0, s_stAtlas);
        for (int i = 0; i < f.imageCount && i + 1 < P_SURFACE; i++) {
            const GLuint tex = fixedAt[i + 2] > fixedAt[i + 1] ? imageTex(f.images[i]) : 0;
            if (tex) { glBindTexture(GL_TEXTURE_2D, tex); drawFixed(i + 1, s_stImage); }
        }
    }
    if (count(0) > 0) {
        glUseProgram(s_progAtlas);
        glUniform4f(s_uAtlasView, vx, vy, ox, oy);
        glBindTexture(GL_TEXTURE_2D_ARRAY, s_atlas);
        draw(0);
    }
    bool bound = false;
    for (int i = 0; i < f.imageCount && i + 1 < P_SURFACE; i++) {
        if (count(i + 1) == 0) continue;
        const GLuint tex = imageTex(f.images[i]);
        if (!tex) continue;
        if (!bound) { glUseProgram(s_progImage); glUniform4f(s_uImageView, vx, vy, ox, oy); bound = true; }
        glBindTexture(GL_TEXTURE_2D, tex);
        draw(i + 1);
    }
    if (count(P_SURFACE) + (fixedAt[P_SURFACE + 1] - fixedAt[P_SURFACE]) > 0 && s_lookOn && s_surfTex) {
        bindTex(1, GL_TEXTURE_2D_ARRAY, s_slopeTex);
        bindTex(2, GL_TEXTURE_2D, s_macroTex);
        bindTex(3, GL_TEXTURE_2D, s_poolTex);
        bindTex(4, GL_TEXTURE_2D, s_rippleTex);
        bindTex(9, GL_TEXTURE_2D, s_cloudTex);
        bindTex(0, GL_TEXTURE_2D_ARRAY, s_surfTex);
        drawFixed(P_SURFACE, s_stSurface);
        if (count(P_SURFACE) > 0) {
            glUseProgram(s_pSurface);
            glUniform4f(s_uSurfaceView, vx, vy, ox, oy);
            draw(P_SURFACE);
        }
    }
    const auto liquids = [&](int k) {
        glUseProgram(s_pLiquid);
        glUniform4f(s_uLiquidView, vx, vy, ox, oy);
        bindTex(1, GL_TEXTURE_2D, s_webTex);
        bindTex(0, GL_TEXTURE_2D, s_liqSlopeTex);
        draw(k);
    };
    if (count(P_LAVA) > 0) liquids(P_LAVA);

    drawFur();
    drawGrass();
    glDepthMask(GL_TRUE);
    glBindVertexArray(s_vao[s_ring]);

    // Himmel nur dort, wo noch nichts steht
    glActiveTexture(GL_TEXTURE0);
    glBindVertexArray(s_emptyVao);
    glDepthFunc(GL_GEQUAL);
    glDepthMask(GL_FALSE);
    if (s_lookOn) {
        glUseProgram(s_pSky);
        if (L.dome) { bindTex(1, GL_TEXTURE_2D, s_domeTex[L.dome->last]); bindTex(0, GL_TEXTURE_2D, s_domeTex[L.dome->front]); }
        else        bindTex(0, GL_TEXTURE_2D, pano);
    } else {
        glUseProgram(s_progSky);
        glUniform2i(s_uSkyOrg, s_cell.x, s_cell.y);
        glUniform4i(s_uSkyRange, f.panoTopY, f.panoBotY, f.panoH > 0 ? f.panoH : 1, pano ? 1 : 0);
        glUniform2f(s_uSkyU, (float)f.uStart16 / 65536.0f, (float)f.uDu16 / 65536.0f);
        color3(s_uSkyTop, pano ? f.skyTopCol : f.bgCol);
        color3(s_uSkyGround, f.skyGroundCol);
        if (pano) glBindTexture(GL_TEXTURE_2D, pano);
    }
    glDrawArrays(GL_TRIANGLES, 0, 3);

    // Wasser und Edelsteine lesen, was hinter ihnen steht
    glDepthFunc(GL_GREATER);
    const auto below = [&](uint8_t image) {                   // nur die Zeilen, in denen davon etwas steht
        float y0 = 1e9f, y1 = -1e9f;
        for (int i = 0; i < prims; i++) {
            if (s_prims[i].image != image) continue;
            for (int k = 0; k < s_prims[i].n; k++) { const float y = s_verts[s_prims[i].first + k].y; y0 = std::min(y0, y); y1 = std::max(y1, y); }
        }
        const int a = (int)std::max(0.0f, std::min(y0 - 1.0f, (float)s_cell.h)), b = (int)std::min((float)s_cell.h, std::max(y1 + 2.0f, 0.0f));
        copyBelow(into, a, b > a ? b : a + 1);
    };
    if (count(P_WATER) > 0) {
        below(P_WATER);
        glBindVertexArray(s_vao[s_ring]);
        glDepthMask(GL_TRUE);
        liquids(P_WATER);
    }
    if (count(P_GLASS) > 0 && s_lookOn) {
        static const GLenum ONLY[2] = { GL_COLOR_ATTACHMENT0, GL_NONE }, BOTH[2] = { GL_COLOR_ATTACHMENT0, GL_COLOR_ATTACHMENT1 };
        glDrawBuffers(2, ONLY);
        glDepthMask(GL_FALSE);
        glBindVertexArray(s_vao[s_ring]);
        glUseProgram(s_pGlass);
        glUniform4f(s_uGlassView, vx, vy, ox, oy);
        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE, GL_SRC_ALPHA);
        if (glassBack > 0) glDrawElements(GL_TRIANGLES, (GLsizei)glassBack, GL_UNSIGNED_INT, (const void*)(size_t)(start[P_GLASS] * sizeof(uint32_t)));
        glDisable(GL_BLEND);
        below(P_GLASS);
        glDrawElements(GL_TRIANGLES, count(P_GLASS) - (GLsizei)glassBack, GL_UNSIGNED_INT, (const void*)(size_t)((start[P_GLASS] + glassBack) * sizeof(uint32_t)));
        glDrawBuffers(2, BOTH);
    }
    glDepthMask(GL_FALSE);
    if (s_lookOn) resolveLook(L, lit);
    s_mirrorDue = s_lookOn && (L.fx & 4) && !SKIP(1);
    s_mirrorPano = pano;
    s_look.dome = L.dome;
    glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
    fullCell();
    glActiveTexture(GL_TEXTURE0);
    s_lit = lit;
    s_canvas = s_worldOpen = true;
    return true;
}

// Was schon gesammelt ist (Sterne, Fenster, Laternen), spiegelt sich noch im nassen Boden
void worldLit() {
    if (!s_canvas) return;
    if (s_mirrorDue) {
        flushQuads();
        mirrorLook(s_mirrorPano);
        s_mirrorDue = false;
        glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
        fullCell();
        glActiveTexture(GL_TEXTURE0);
    }
}

// Ab hier kommen die Anzeigen: Die Welt dieses Fensters ist fertig
static void worldDone() {
    if (!s_worldOpen) return;
    s_worldOpen = false;
#ifdef R3D_GPU_LIGHT
    { flushQuads(); lightPost(lightView()); glBindFramebuffer(GL_FRAMEBUFFER, s_fbo); glEnable(GL_SCISSOR_TEST); fullCell(); glActiveTexture(GL_TEXTURE0); }
#endif
}

bool canvas() { return s_canvas; }
bool opened() { return s_open; }
int  canvasW() { return s_cell.w; }
int  canvasH() { return s_cell.h; }

void worldEnd() { if (s_canvas) worldDone(); }

void endCell() {
    if (s_canvas) { worldDone(); flushQuads(); }
    closeWindow();
    s_canvas = false;
}

void whole() {
    if (!s_open) return;
    if (s_windowed) { if (s_canvas) { worldDone(); flushQuads(); } closeWindow(); toPicture(); }
    s_cell = { 0, 0, s_w, s_h };
    glDisable(GL_SCISSOR_TEST);
    s_canvas = true;
}

void abandon() {
    s_q.clear();
    s_batches.clear();
    if (s_open && s_hasQuery) { glEndQuery(GL_TIME_ELAPSED_EXT); s_queryUsed[s_queryAt] = true; }
    s_open = s_canvas = s_winOpen = false;
}

// Der kleine Tiefenpuffer des vorletzten Bildes, falls er da ist
bool depth(int cell, int zw, int zh, uint16_t* out) {
    Depth& d = s_depths[cell < 0 || cell >= MAX_CELLS ? 0 : cell];
    if (!d.sent || d.w != zw || d.h != zh) return false;
    const GLenum r = glClientWaitSync(d.sent, 0, 0);
    if (r != GL_ALREADY_SIGNALED && r != GL_CONDITION_SATISFIED) return false;
    glDeleteSync(d.sent);
    d.sent = nullptr;
    glBindBuffer(GL_PIXEL_PACK_BUFFER, d.pbo);
    const uint32_t* p = (const uint32_t*)glMapBufferRange(GL_PIXEL_PACK_BUFFER, 0, (GLsizeiptr)zw * zh * 4, GL_MAP_READ_BIT);
    if (p) for (int i = 0, n = zw * zh; i < n; i++) out[i] = (uint16_t)p[i];            // Rot und Gruen, mehrere auf einmal
    glUnmapBuffer(GL_PIXEL_PACK_BUFFER);
    glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
    return p != nullptr;
}

static void sendDepths() {
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_DEPTH_TEST);
    for (Depth& d : s_depths) {
        const bool due = d.fresh && !d.sent;                  // sonst steht die letzte Antwort noch aus
        d.fresh = false;
        if (!due) continue;
        glBindFramebuffer(GL_FRAMEBUFFER, d.fbo);
        glViewport(0, 0, d.w, d.h);
        glBindVertexArray(s_emptyVao);
        glUseProgram(s_progDepth);
        glUniform2i(s_uDepthStep, d.stepX, d.stepY);
        glUniform2i(s_uDepthOrg, d.cell.x, d.cell.y);
        glUniform2i(s_uDepthSize, d.cell.w, d.cell.h);
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, s_depthTex);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        glBindBuffer(GL_PIXEL_PACK_BUFFER, d.pbo);
        glPixelStorei(GL_PACK_ALIGNMENT, 4);
        glReadPixels(0, 0, d.w, d.h, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
        glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
        d.sent = glFenceSync(GL_SYNC_GPU_COMMANDS_COMPLETE, 0);
    }
}

// Anschub: Das S21 laesst die Grafikeinheit nach einer ruhigen Strecke (Raum oder Minispiel vom Prozessor) auf 130 bis 221 MHz
// haengen. Sie ist dann zu 80 % beschaeftigt, das reicht ihm nicht zum Hochschalten, aber fuer 60 Bilder ist es zu langsam.
// Ein paar Bilder lang Zusatzarbeit ohne sichtbares Ergebnis fuellt die Luecken, danach haelt der hoehere Takt von selbst.
static const char* FS_KICK = R"(#version 300 es
precision highp float;
uniform highp float uSeed;
out mediump vec4 oCol;
void main() {
    vec4 v = vec4(gl_FragCoord.xy * 0.01, uSeed, 1.0);
    for (int i = 0; i < 64; i++) v = fract(v * 1.37 + v.yzwx * v.zwxy);
    oCol = v;
})";
static int s_kick = 0;
void kick(int passes) { s_kick = passes < 0 ? 0 : passes > 64 ? 64 : passes; }
static void runKick() {
    if (!s_kick) return;
    static GLuint prog = 0, tex = 0, fbo = 0;
    static GLint seed = -1;
    if (!prog) {
        prog = program(VS_FULL, FS_KICK);
        seed = glGetUniformLocation(prog, "uSeed");
        glActiveTexture(GL_TEXTURE0);
        tex = target2D(GL_RGBA8, 512, 512);
        glGenFramebuffers(1, &fbo);
        glBindFramebuffer(GL_FRAMEBUFFER, fbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    glViewport(0, 0, 512, 512);
    glDisable(GL_SCISSOR_TEST); glDisable(GL_DEPTH_TEST); glDisable(GL_CULL_FACE);
    glEnable(GL_BLEND); glBlendFunc(GL_ONE, GL_ONE);            // sonst duerfte sie alle Durchgaenge bis auf den letzten weglassen
    glUseProgram(prog);
    glBindVertexArray(s_emptyVao);
    for (int i = 0; i < s_kick; i++) { glUniform1f(seed, 0.1f + 0.013f * (float)i); glDrawArrays(GL_TRIANGLES, 0, 3); }
    glDisable(GL_BLEND);
    s_kick = 0;
}

bool finish(uint16_t* fb, Times& t) {
    const uint32_t t0 = nowUs();
    if (!s_open) return false;
    worldDone();
    flushQuads();
    closeWindow();
    toPicture();
    sendDepths();
    runKick();
    if (s_hasQuery) { glEndQuery(GL_TIME_ELAPSED_EXT); s_queryUsed[s_queryAt] = true; }
    s_open = s_canvas = false;
    const uint32_t t1 = nowUs();
    if (fb) {                                                // der Prozessor braucht das Bild (Foto, Fernseher, Simulator)
        static std::vector<uint8_t> px;
        px.resize((size_t)s_w * s_h * 4);
        glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
        glPixelStorei(GL_PACK_ALIGNMENT, 4);
        glReadPixels(0, 0, s_w, s_h, GL_RGBA, GL_UNSIGNED_BYTE, px.data());
        for (size_t i = 0, n = (size_t)s_w * s_h; i < n; i++)
            fb[i] = (uint16_t)(((px[i * 4] >> 3) << 11) | ((px[i * 4 + 1] >> 2) << 5) | (px[i * 4 + 2] >> 3));
    }
    glFlush();                                               // gleich losschicken: show() wartet erst auf einen freien Puffer
    const GLenum err = glGetError();
    if (err != GL_NO_ERROR) { snprintf(s_info, sizeof(s_info), "geht nicht: GL %x", (unsigned)err); s_state = State::Broken; return false; }
    t = { t1 - t0, 0, nowUs() - t1, s_gpuUs };
    return true;
}

// ===== Anzeigen =====

bool setWindow(int slot, void* window) {
    if (slot < 0 || slot > 1 || !ready()) return false;
    EGLSurface& own = s_window[slot];
    if (own != EGL_NO_SURFACE) {
        useSurface(s_surf);
        eglDestroySurface(s_dpy, own);
        own = EGL_NO_SURFACE;
    }
    if (!window) return true;
    own = eglCreateWindowSurface(s_dpy, s_cfg, (EGLNativeWindowType)window, nullptr);
    if (own == EGL_NO_SURFACE || !useSurface(own)) return fail("Anzeigeflaeche");
    eglSwapInterval(s_dpy, slot == 0 ? 1 : 0);               // nur das Handy gibt den Takt, sonst warten beide aufeinander
    return true;
}

bool show(int slot, const uint16_t* fb, int stride, int w, int h, const float rect[4], bool smooth) {
    if (slot < 0 || slot > 1 || s_window[slot] == EGL_NO_SURFACE || !ready() || !useSurface(s_window[slot])) return false;
    glActiveTexture(GL_TEXTURE0);
    if (fb) {
        if (!s_cpuTex || s_cpuW != w || s_cpuH != h) {
            if (s_cpuTex) glDeleteTextures(1, &s_cpuTex);
            s_cpuTex = target2D(GL_RGB565, w, h);
            s_cpuW = w; s_cpuH = h;
        }
        glBindTexture(GL_TEXTURE_2D, s_cpuTex);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 2);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, stride);
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, w, h, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, fb);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
    } else {
        glBindTexture(GL_TEXTURE_2D, s_colorTex);
    }
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, smooth ? GL_LINEAR : GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, smooth ? GL_LINEAR : GL_NEAREST);
    EGLint vw = 0, vh = 0;
    eglQuerySurface(s_dpy, s_window[slot], EGL_WIDTH, &vw);
    eglQuerySurface(s_dpy, s_window[slot], EGL_HEIGHT, &vh);
    if (vw <= 0 || vh <= 0) return false;
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glViewport(0, 0, vw, vh);
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_BLEND);
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    glUseProgram(s_progShow);
    const float kx = 2.0f / (float)vw, ky = 2.0f / (float)vh;
    glUniform4f(s_uShowRect, rect[0] * kx - 1.0f, 1.0f - rect[3] * ky, rect[2] * kx - 1.0f, 1.0f - rect[1] * ky);
    glBindVertexArray(s_emptyVao);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    return eglSwapBuffers(s_dpy, s_window[slot]) == EGL_TRUE;
}

bool broken() { return s_state == State::Broken; }
const char* info() { return s_info; }

} // namespace R3dGpu
#endif
