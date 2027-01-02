// Lola-Kart 3D · Grafikeinheit: Licht, Schatten, Nebel und Leuchten (eingebunden von LuaRenderer3DGpu.cpp, nach der Canvas)
//
// Alles hier ist reine Anzeige und einzeln abschaltbar (render/gpu_light.lua). Ist nichts davon an, liefert lightOn() false, und
// der Lichtdurchgang laeuft ohne diesen Teil.
//
// Ablauf je Fenster:
//   lightShadow()  vor der Szene: Schattenkarten aus Sicht der Sonne. Die Strecke (grosse Karte) wird nur neu gezeichnet, wenn die
//                  Kamera ein Stueck weiter ist oder die Sonne gewandert ist, Karts und Figuren (kleine Karte) in jedem Bild.
//   LIGHT_GLSL     im Lichtdurchgang nach der Szene: gfxLit() rechnet Schatten, Lampen und Bodennebel auf jeden Bildpunkt.
//   lightPost()    nach Welt, Rauch und Figuren, vor den Anzeigen: Sonnenstrahlen, Leuchten, Hitzeflimmern, Bewegungsunschaerfe.
//
// Im Alphakanal des Bildes steht 1 - Glut. Was deckend darueber gemalt wird, loescht die Glut von selbst.
#pragma once

static constexpr int MAX_LIGHTS = 32, TILES_X = 32, TILES_Y = 16, MAX_SHADOW_SPRITES = 160;
static constexpr int UNIT_STATIC = 5, UNIT_DYN = 6, UNIT_TILES = 7, UNIT_DEPTH = 8, UBO_LIGHT = 3;

static LightSetup s_ls, s_lsNow;                    // eingestellt; gilt fuer das Fenster, das gerade gezeichnet wird
static float      s_slotGlow[17] = {};
static std::vector<LightLamp> s_lamps;

static constexpr int SHADOW_CELLS = 4;
struct ShadowCell {
    GLuint texS = 0, texD = 0, fboS = 0, fboD = 0;
    int    sizeS = 0, sizeD = 0;
    bool   valid = false;
    uint32_t rev = 0;
    float  sun[3] = {}, at[3] = {};
    float  rowsS[12] = {}, rowsD[12] = {};
    bool   on = false;
};
static ShadowCell s_shadow[SHADOW_CELLS];

struct ShadowSprite { GLuint tex; float base[3], w, h; bool flip; };
static std::vector<ShadowSprite> s_spritesNow[SHADOW_CELLS], s_spritesLast[SHADOW_CELLS];
static LightView s_lv = {};
static bool      s_lvOn = false;                   // s_lv gehoert zum Fenster, das gerade gezeichnet wird

static GLuint s_progShadow, s_progShadowSprite, s_progGather, s_progHalo, s_progFinal, s_progBlur, s_progOver, s_progAdd;
static GLint  s_uShRows, s_uShTop, s_uSsRows;
static GLuint s_smooth, s_lightUbo, s_tileTex, s_geoVao, s_geoVbo, s_dynVao, s_dynVbo, s_sprVao, s_sprVbo;
static int    s_geoVerts = 0;
// Die Strecke in Stuecken: in die Schattenkarte kommt nur, was sie trifft
static constexpr int CHUNK = 3 * 256;
struct Chunk { float lo[3], hi[3]; };
static std::vector<Chunk> s_chunks;
static uint32_t s_geoRev = 0;
static bool   s_lightReady = false;

// Zwischenbilder je Fenstergroesse. Jeder eigene Durchgang kostet auf dem Handy rund 0,7 ms, deshalb nur wenige und kleine.
enum { POST_BRIGHT, POST_SHAFT, POST_GLOW, POST_COPY, POST_BLUR, POST_TEX };      // dreimal 1/8, dann volle Groesse
struct PostSet { int w = 0, h = 0; GLuint tex[POST_TEX] = {}, fbo[POST_TEX] = {}; int sw[POST_TEX] = {}, sh[POST_TEX] = {}; };
static PostSet s_post[2];                          // zwei Groessen: im geteilten Bild sind die Fenster manchmal verschieden gross
static int     s_postNext = 0;

// Reihenfolge wie im Block "Light" der Programme (std140)
struct LightBlock {
    float cam[4], right[4], up[4], fwd[4];         // cam.w = Zeit, right.w = halbe Breite, up.w = halbe Hoehe, fwd.w = 1 / Brennweite
    float sun[4], shade[4];                        // sun.w = Schatten an, shade.w = weich
    float rowsS[12], rowsD[12];
    float fogCol[4], fogSun[4], fogPar[4];         // fogCol.w = Dichte, fogSun.w = Obergrenze, fogPar = Hoehe, Abnahme, Ecke des Fensters
    float misc[4];                                 // Lampen da, Texelgroesse grosse und kleine Karte
    float slots[5][4];                             // Glut je Texturplatz
    float lampPos[MAX_LIGHTS][4], lampCol[MAX_LIGHTS][4], lampDir[MAX_LIGHTS][4];
};

static const char* LIGHT_GLSL = R"(
layout(std140) uniform Light {
    highp vec4 lCam, lRight, lUp, lFwd, lSun, lShade;
    highp vec4 lRowsS[3], lRowsD[3];
    highp vec4 lFogCol, lFogSun, lFogPar, lMisc;
    highp vec4 lSlots[5];
    highp vec4 lLampPos[32], lLampCol[32], lLampDir[32];
};
uniform highp sampler2DShadow uShadowS, uShadowD;
uniform highp usampler2D uTiles;
uniform highp sampler2D uLightDepth;

highp vec3 gfxRay(highp vec2 frag) {
    return lFwd.xyz + ((frag.x - lRight.w) * lRight.xyz + (lUp.w - frag.y) * lUp.xyz) * lFwd.w;
}

// Anteil Sonnenlicht, 0 = Schatten
mediump float gfxTap(highp sampler2DShadow map, highp vec3 q, highp float texel, bool soft) {
    if (!soft) return texture(map, q);
    mediump float s = texture(map, q + vec3(-0.94, -0.40, 0.0) * texel) + texture(map, q + vec3(0.40, -0.94, 0.0) * texel)
                    + texture(map, q + vec3(0.94, 0.40, 0.0) * texel) + texture(map, q + vec3(-0.40, 0.94, 0.0) * texel);
    return s * 0.25;
}
mediump float gfxSun(highp vec3 p, highp vec3 n, mediump float ndl, highp float z) {
    bool soft = lShade.w > 0.5 && z < 40.0;                              // weiter weg sieht man den Unterschied nicht
    highp vec3 a = p + n * (0.10 + 0.35 * (1.0 - ndl)) + lSun.xyz * 0.06;
    highp vec4 w = vec4(a, 1.0);
    highp vec3 s = vec3(dot(lRowsS[0], w), dot(lRowsS[1], w), dot(lRowsS[2], w));
    highp vec3 d = vec3(dot(lRowsD[0], w), dot(lRowsD[1], w), dot(lRowsD[2], w));
    mediump float lit = 1.0;
    highp vec2 e = abs(s.xy - 0.5);
    highp float edge = max(e.x, e.y);
    if (edge < 0.495 && s.z < 1.0) lit = mix(gfxTap(uShadowS, s, lMisc.y, soft), 1.0, smoothstep(0.40, 0.495, edge));
    e = abs(d.xy - 0.5);
    if (lit > 0.01 && max(e.x, e.y) < 0.495 && d.z < 1.0) lit = min(lit, gfxTap(uShadowD, d, lMisc.z, soft));
    return lit;
}

mediump vec3 gfxFog(mediump vec3 col, highp float iz, highp vec2 frag) {
    if (lFogCol.w <= 0.0) return col;
    highp vec3 ray = gfxRay(frag);
    highp float z = 54000.0 / max(iz, 8.0), len = length(ray);
    // Dichte nimmt mit der Hoehe ab, laengs des Blickstrahls zusammengezaehlt
    highp float k = lFogPar.y, top = clamp(k * (lCam.y - lFogPar.x), -4.0, 30.0), run = clamp(k * ray.y * z, -30.0, 30.0);
    highp float sum = lFogCol.w * z * len * exp(-top) * (abs(run) < 0.01 ? 1.0 : (1.0 - exp(-run)) / run);
    sum = min(sum, lFogCol.w * z * len);                                  // im Tal darunter nicht dichter als am Boden
    highp vec3 p = lCam.xyz + ray * z;
    sum *= 1.0 + 0.35 * sin(p.x * 0.09 + lCam.w * 0.35 + sin(p.z * 0.05)) * sin(p.z * 0.07 - lCam.w * 0.22);
    mediump float a = lFogSun.w * (1.0 - exp(-max(sum, 0.0)));
    mediump float s = max(dot(ray, lSun.xyz) / len, 0.0), toSun = s * s * s * s * s * s;
    return mix(col, mix(lFogCol.rgb, lFogSun.rgb, toSun), a);
}

// Nachbarpunkt als Kehrwert der Tiefe: laeuft auf einer ebenen Flaeche linear, Kanten verraten sich durch einen Sprung
highp float gfxIz(ivec2 at) { return texelFetch(uLightDepth, at, 0).r * 65536.0; }

// Neigung der Flaeche aus den vier Nachbarn. An Kanten gilt die Seite mit dem kleineren Sprung, sie gehoert zur selben Flaeche.
highp vec3 gfxNormal(highp vec2 frag, highp vec3 ray, highp float z) {
    ivec2 at = ivec2(frag + lFogPar.zw);
    highp float c = 54000.0 / z, l = c - gfxIz(at - ivec2(1, 0)), r = gfxIz(at + ivec2(1, 0)) - c, u = c - gfxIz(at - ivec2(0, 1)), d = gfxIz(at + ivec2(0, 1)) - c;
    highp float gx = abs(l) < abs(r) ? l : r, gy = abs(u) < abs(d) ? u : d;
    // Ebene im Kameraraum: 1/z = a x + b y + k
    highp float f = 1.0 / lFwd.w, k = c - gx * (frag.x - lRight.w) + gy * (lUp.w - frag.y);
    highp vec3 n = lRight.xyz * (gx * f) - lUp.xyz * (gy * f) + lFwd.xyz * k;
    highp float q = dot(n, n);
    n = q > 0.0 ? n * inversesqrt(q) : vec3(0.0, 1.0, 0.0);
    return dot(n, ray) > 0.0 ? -n : n;
}

// raw = Farbe wie gemalt, day = Tageslicht, mat = 1..16 Texturplatz, sonst einfarbig oder Bild, frag = Bildpunkt im Fenster,
// z = Sichttiefe. Ergebnis: Farbe, 1 - Glut
mediump vec4 gfxLit(mediump vec3 raw, mediump vec3 day, mediump int mat, highp vec2 frag, highp float z) {
    highp vec3 ray = gfxRay(frag), p = lCam.xyz + ray * z;
    mediump int slot = mat <= 16 ? mat : 0;
    mediump float ember = mat == 126 ? 1.0 : lSlots[slot >> 2][slot & 3];     // 126: Lampe am Kart, siehe FS_KART
    highp uint bits = lMisc.x > 0.0 ? texelFetch(uTiles, ivec2(clamp(frag / vec2(2.0 * lRight.w, 2.0 * lUp.w), 0.0, 0.9999) * vec2(32.0, 16.0)), 0).r : 0u;
    bool sunny = lSun.w > 0.0 && ember < 0.9;
    highp vec3 n = sunny || bits != 0u ? gfxNormal(frag, ray, z) : vec3(0.0, 1.0, 0.0);
    mediump vec3 m = day;
    if (sunny) {
        mediump float ndl = clamp(dot(n, lSun.xyz), 0.0, 1.0);
        mediump float side = smoothstep(0.02, 0.22, ndl);                // abgewandte Seiten liegen im eigenen Schatten
        mediump float lit = side > 0.0 ? side * gfxSun(p, n, ndl, z) : 0.0;
        m *= mix(lShade.rgb, vec3(1.0), 1.0 - (1.0 - lit) * (ndl > 0.02 ? 1.0 : 0.75));
    }
    if (bits != 0u) {
        mediump vec3 add = vec3(0.0), neon = vec3(0.0);
        for (int i = 0; bits != 0u && i < 32; i++, bits >>= 1) {
            if ((bits & 1u) == 0u) continue;
            highp vec3 v = p - lLampPos[i].xyz;
            highp float q = dot(v, v) * lLampPos[i].w;                   // w = 1 / Reichweite im Quadrat
            if (q >= 1.0) continue;
            if (lLampCol[i].w < 0.0) {                                   // Unterbodenlicht: Rechteck auf der Strasse, aussen weich
                highp vec2 d = lLampDir[i].xz;
                highp vec2 b = max(abs(vec2(v.x * d.y - v.z * d.x, dot(v.xz, d))) - vec2(0.72, 1.12), 0.0);
                mediump float g = max(1.0 - length(b) / 1.25, 0.0) * (1.0 - smoothstep(0.12, 0.40, abs(v.y))) * smoothstep(0.5, 0.8, n.y);
                neon += lLampCol[i].rgb * (g * g);
                continue;
            }
            mediump float f = 1.0 - q;
            if (lLampCol[i].w > 0.0) {                                   // zwei Scheinwerfer nebeneinander, wie lampAt in LuaRenderer3DAtmo.h
                highp vec3 d = lLampDir[i].xyz;
                highp float along = dot(v, d);
                if (along <= 0.05) continue;
                highp float side = abs(v.x * d.z - v.z * d.x) - 0.62 - along * 0.10, up = v.y - along * d.y, r = 0.55 + along * lLampCol[i].w;
                mediump float k = 1.0 - (side * side + up * up * 0.35) / (r * r);
                if (k <= 0.0) continue;
                f *= k * (2.0 - k) * min(along * 0.667, 1.0);
            } else {
                highp float l = sqrt(dot(v, v)) + 0.001;
                f *= f * (0.45 + 0.55 * max(dot(n, -v) / l, 0.0));
            }
            add += lLampCol[i].rgb * lLampCol[i].rgb * (f * f);
        }
        add = sqrt(add);                                                 // wie Betraege: eine Lampe zaehlt voll, viele uebereinander werden nicht weiss
        mediump vec3 s = m + add;
        m = max(m, s * min(1.08 / max(max(s.r, s.g), max(s.b, 0.1)), 1.0));   // hoechstens knapp ueber Tageslicht, der Farbton bleibt
        raw += add * 0.02 + neon * (0.48 + 0.9 * dot(raw, vec3(0.33)));      // auch dunkler Asphalt leuchtet
    }
    mediump vec3 c = raw * mix(m, vec3(1.0), ember);
    return vec4(gfxFog(c, 54000.0 / z, frag), 1.0 - ember);
}
)";

static const char* VS_SHADOW = R"(#version 300 es
layout(location = 0) in highp vec3 aPos;
uniform highp vec4 uRows[3];
out highp float vY;
void main() {
    vec4 w = vec4(aPos, 1.0);
    vec3 p = vec3(dot(uRows[0], w), dot(uRows[1], w), dot(uRows[2], w)) * 2.0 - 1.0;
    vY = aPos.y;
    gl_Position = vec4(p.xy, max(p.z, -1.0), 1.0);        // was vor der Karte liegt, wirft trotzdem Schatten
})";
static const char* FS_SHADOW = R"(#version 300 es
precision highp float;
in float vY;
uniform float uTop;
void main() { if (vY > uTop) discard; }               // Decken in Innenraeumen
)";
static const char* VS_SHADOW_SPRITE = R"(#version 300 es
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in highp vec2 aUv;
uniform highp vec4 uRows[3];
out highp vec2 vUv;
void main() {
    vec4 w = vec4(aPos, 1.0);
    vec3 p = vec3(dot(uRows[0], w), dot(uRows[1], w), dot(uRows[2], w)) * 2.0 - 1.0;
    gl_Position = vec4(p.xy, max(p.z, -1.0), 1.0);
    vUv = aUv;
})";
static const char* FS_SHADOW_SPRITE = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage;
in vec2 vUv;
void main() { if (textureLod(uImage, vUv, 0.0).a < 0.5) discard; })";

// ----- Nachbearbeitung. uSrc = Fensterausschnitt in der Quelle (Ecke, Groesse in 0..1) -----
static const char* VS_POST = R"(#version 300 es
uniform highp vec4 uSrc;
out highp vec2 vUv;
out highp vec2 vAt;
void main() {
    vec2 p = vec2(float((gl_VertexID & 1) << 1), float(gl_VertexID & 2));
    vAt = p;
    vUv = uSrc.xy + p * uSrc.zw;
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
})";
// In einem Durchgang auf ein Achtel: helle und gluehende Stellen (Alpha = Glut), und daneben die Sonnenstrahlen.
// Dafuer geht es den Blickstrahl entlang und zaehlt, wie viel davon in der Sonne liegt (grosse Schattenkarte).
static const char* FS_GATHER = R"(
precision highp float;
precision highp int;
uniform mediump sampler2D uImage;
uniform highp sampler2D uDepth;
uniform highp vec4 uSrc;
uniform highp vec2 uTexel;
uniform mediump vec2 uFrom;      // Schwelle (0 = kein Leuchten), Staerke der Strahlen (0 = keine)
uniform highp float uKartZ;      // Abstand des eigenen Karts; Gruen = was dahinter liegt und verwischen darf
in vec2 vUv;
in vec2 vAt;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oShaft;
mediump vec4 take(vec2 o) {
    mediump vec4 c = textureLod(uImage, clamp(vUv + o * uTexel, uSrc.xy + uTexel, uSrc.xy + uSrc.zw - uTexel), 0.0);
    mediump float e = 1.0 - c.a, hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
    mediump float sat = hi - lo;
    mediump float k = smoothstep(uFrom.x, 1.0, hi) * smoothstep(0.30, 0.75, sat) + smoothstep(uFrom.x, 1.0, lo + 0.25 * sat);
    return vec4(c.rgb * min(k + e, 1.0), e);
}
void main() {
    mediump vec4 s = vec4(0.0);
    if (uFrom.x > 0.0) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) s += take(vec2(float(x), float(y)) * 2.7);
    oCol = s / 9.0;
    float iz = textureLod(uDepth, vUv, 0.0).r * 65536.0;
    oShaft = vec4(0.0, smoothstep(uKartZ + 2.0, uKartZ + 9.0, 54000.0 / max(iz, 20.0)), 0.0, 0.0);
    if (uFrom.y <= 0.0) return;
    vec3 ray = gfxRay(vAt * vec2(2.0 * lRight.w, 2.0 * lUp.w));
    float far = min(54000.0 / max(iz, 100.0), 62.0);
    const int N = 10;
    float jit = fract(52.9829189 * fract(dot(floor(gl_FragCoord.xy), vec2(0.06711056, 0.00583715))));
    float sum = 0.0, step = far / float(N);
    vec4 w0 = vec4(lCam.xyz, 1.0), dw = vec4(ray, 0.0);
    vec3 s0 = vec3(dot(lRowsS[0], w0), dot(lRowsS[1], w0), dot(lRowsS[2], w0)), ds = vec3(dot(lRowsS[0], dw), dot(lRowsS[1], dw), dot(lRowsS[2], dw));
    for (int i = 0; i < N; i++) {
        float z = (float(i) + jit) * step;
        vec3 q = s0 + ds * z;
        sum += (all(lessThan(abs(q.xy - 0.5), vec2(0.495))) ? textureLod(uShadowS, q, 0.0) : 1.0) * (1.0 - 0.5 * z / 62.0);
    }
    float c = max(dot(normalize(ray), lSun.xyz), 0.0);
    oShaft.r = sum * step / 62.0 * (0.16 + 0.84 * c * c * c * c) * uFrom.y;
})";
// Enger und weiter Schein und die geglaetteten Sonnenstrahlen in einem Bild; Alpha = Glut fuer das Hitzeflimmern
static const char* FS_HALO = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage, uShaft;
uniform highp vec2 uTexel;
uniform mediump vec4 uShaftCol;
uniform mediump vec2 uGlow;      // Staerke eng und weit
in vec2 vUv;
out mediump vec4 oCol;
void main() {
    mediump vec4 near = vec4(0.0), wide = vec4(0.0);
    mediump float shaft = 0.0;
    if (uGlow.x > 0.0) {
        near = textureLod(uImage, vUv, 0.0) * 0.28;
        for (int i = 0; i < 8; i++) {
            float a = float(i) * 0.7853982 + 0.39;
            vec2 d = vec2(cos(a), sin(a));
            near += textureLod(uImage, vUv + d * uTexel * 1.5, 0.0) * 0.09;
            wide += textureLod(uImage, vUv + d * uTexel * 3.6, 0.0) * 0.07 + textureLod(uImage, vUv + vec2(d.x * 0.924 - d.y * 0.383, d.x * 0.383 + d.y * 0.924) * uTexel * 6.5, 0.0) * 0.045;
        }
    }
    if (uShaftCol.a > 0.0)
        shaft = 0.25 * (textureLod(uShaft, vUv + vec2(-0.6, -1.4) * uTexel, 0.0).r + textureLod(uShaft, vUv + vec2(1.4, -0.6) * uTexel, 0.0).r
                      + textureLod(uShaft, vUv + vec2(0.6, 1.4) * uTexel, 0.0).r + textureLod(uShaft, vUv + vec2(-1.4, 0.6) * uTexel, 0.0).r);
    oCol = vec4(near.rgb * uGlow.x + wide.rgb * uGlow.y + uShaftCol.rgb * shaft, max(near.a, wide.a));
})";
// Ohne Kopie des Bildes: Leuchten und Strahlen werden nur dazugelegt
static const char* FS_ADD = R"(#version 300 es
precision mediump float;
uniform mediump sampler2D uBloom;
in highp vec2 vAt;
out mediump vec4 oCol;
void main() { oCol = vec4(textureLod(uBloom, vAt, 0.0).rgb, 0.0); })";
// Bewegungsunschaerfe in halber Aufloesung, zur Mitte hin gezogen; Alpha = wie stark. In voller kostete sie das S21 im Turbo 12 Bilder.
static const char* FS_BLUR = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage, uShaft;
uniform highp sampler2D uDepth;
uniform highp vec4 uSrc;
uniform mediump float uTurbo;
uniform highp float uKartZ;
in vec2 vUv;
in vec2 vAt;
out mediump vec4 oCol;
void main() {
    vec2 d = vAt - vec2(0.5, 0.42);
    mediump float k = smoothstep(0.10, 0.62, length(d * vec2(1.0, 0.75))) * uTurbo;
    oCol = vec4(0.0);
    if (k <= 0.01) return;
    k *= smoothstep(uKartZ + 2.0, uKartZ + 9.0, 54000.0 / max(textureLod(uDepth, vUv, 0.0).r * 65536.0, 20.0));
    if (k <= 0.01) return;
    float jit = fract(52.9829189 * fract(dot(floor(gl_FragCoord.xy), vec2(0.06711056, 0.00583715))));
    mediump vec3 sum = textureLod(uImage, vUv, 0.0).rgb;
    mediump float n = 1.0;
    for (int i = 0; i < 7; i++) {
        vec2 q = vAt - d * k * 0.07 * (float(i) + jit) * (1.0 / 7.0);
        mediump float w = textureLod(uShaft, q, 0.0).g;      // das eigene Kart verwischt nicht mit
        sum += textureLod(uImage, uSrc.xy + q * uSrc.zw, 0.0).rgb * w;
        n += w;
    }
    oCol = vec4(sum / n, k);
})";
// Unschaerfe ueber das Bild legen. Ohne Flimmern genuegt das: Das Bild muss dafuer weder kopiert noch gewechselt werden, was
// das S21 allein im Turbo von 60 auf 40 Bilder gedrueckt hat.
static const char* FS_OVER = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uBlur;
in vec2 vUv;
in vec2 vAt;
out mediump vec4 oCol;
void main() {
    mediump vec4 b = textureLod(uBlur, vAt, 0.0);
    oCol = vec4(b.rgb, smoothstep(0.02, 0.14, b.a));
})";
static const char* FS_FINAL = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage, uBloom, uBlur;
uniform highp vec4 uMove;        // Flimmern, Unschaerfe, frei, Zeit
in vec2 vUv;
in vec2 vAt;
out mediump vec4 oCol;
void main() {
    vec2 at = vAt;
    if (uMove.x > 0.0) {
        mediump float e = max(textureLod(uBloom, at + vec2(0.0, 0.03), 0.0).a, textureLod(uBloom, at + vec2(0.0, 0.09), 0.0).a);
        e = smoothstep(0.06, 0.5, e) * uMove.x;
        at += e * vec2(0.0016 * sin(at.y * 150.0 + uMove.w * 11.0) + 0.0011 * sin(at.y * 67.0 - uMove.w * 7.0 + at.x * 40.0), 0.0016 * sin(at.x * 90.0 + uMove.w * 8.0));
        at = clamp(at, 0.001, 0.999);
    }
    mediump vec3 c = textureLod(uImage, at, 0.0).rgb;
    if (uMove.y > 0.0) {
        mediump vec4 b = textureLod(uBlur, at, 0.0);
        c = mix(c, b.rgb, smoothstep(0.02, 0.14, b.a));
    }
    mediump vec3 add = textureLod(uBloom, vAt, 0.0).rgb;
    oCol = vec4(c + add * (1.0 - c), 1.0);
})";

static GLint uni(GLuint p, const char* n) { return glGetUniformLocation(p, n); }

//! Nach dem Linken jedes Programms rufen, das LIGHT_GLSL enthaelt
static void lightLinked(GLuint p) {
    const GLuint b = glGetUniformBlockIndex(p, "Light");
    if (b != GL_INVALID_INDEX) glUniformBlockBinding(p, b, UBO_LIGHT);
    glUseProgram(p);
    glUniform1i(uni(p, "uShadowS"), UNIT_STATIC);
    glUniform1i(uni(p, "uShadowD"), UNIT_DYN);
    glUniform1i(uni(p, "uTiles"), UNIT_TILES);
    glUniform1i(uni(p, "uLightDepth"), UNIT_DEPTH);
}

static GLuint shadowTex(int size) {
    GLuint t = target2D(GL_DEPTH_COMPONENT16, size, size);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_MODE, GL_COMPARE_REF_TO_TEXTURE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_FUNC, GL_LEQUAL);
    return t;
}

static GLuint depthOnlyFbo(GLuint tex) {
    GLuint f;
    glGenFramebuffers(1, &f);
    glBindFramebuffer(GL_FRAMEBUFFER, f);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, tex, 0);
    const GLenum none = GL_NONE;
    glDrawBuffers(1, &none);
    glReadBuffer(GL_NONE);
    return f;
}

static bool setupLight() {
    static_assert(sizeof(LightBlock) == (6 + 6 + 4 + 5 + 3 * MAX_LIGHTS) * 16, "std140");
    s_progShadow       = program(VS_SHADOW, FS_SHADOW);
    s_progShadowSprite = program(VS_SHADOW_SPRITE, FS_SHADOW_SPRITE);
    s_progGather       = program(VS_POST, (std::string("#version 300 es\nprecision highp float;\n") + LIGHT_GLSL + FS_GATHER).c_str());
    s_progHalo         = program(VS_POST, FS_HALO);
    s_progAdd          = program(VS_POST, FS_ADD);
    s_progFinal        = program(VS_POST, FS_FINAL);
    s_progOver         = program(VS_POST, FS_OVER);
    s_progBlur         = program(VS_POST, FS_BLUR);
    if (!s_progShadow || !s_progShadowSprite || !s_progGather || !s_progHalo || !s_progAdd || !s_progFinal || !s_progOver || !s_progBlur) return false;
    lightLinked(s_progGather);
    for (GLuint p : { s_progAdd, s_progFinal, s_progGather }) {
        glUseProgram(p);
        glUniform1i(uni(p, "uImage"), 0);
        glUniform1i(uni(p, "uBloom"), 1);
        glUniform1i(uni(p, "uShaft"), 2);
        glUniform1i(uni(p, "uDepth"), 3);
    }
    for (GLuint p : { s_progHalo, s_progBlur }) {
        glUseProgram(p);
        glUniform1i(uni(p, "uImage"), 0);
        glUniform1i(uni(p, "uShaft"), 2);
    }
    glUniform1i(uni(s_progBlur, "uDepth"), 3);
    glUseProgram(s_progFinal);
    glUniform1i(uni(s_progFinal, "uBlur"), 2);
    glUseProgram(s_progOver);
    glUniform1i(uni(s_progOver, "uBlur"), 2);
    s_uShRows = uni(s_progShadow, "uRows");
    s_uShTop  = uni(s_progShadow, "uTop");
    s_uSsRows = uni(s_progShadowSprite, "uRows");
    glGenSamplers(1, &s_smooth);
    glSamplerParameteri(s_smooth, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glSamplerParameteri(s_smooth, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glSamplerParameteri(s_smooth, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glSamplerParameteri(s_smooth, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glGenBuffers(1, &s_lightUbo);
    glBindBuffer(GL_UNIFORM_BUFFER, s_lightUbo);
    glBufferData(GL_UNIFORM_BUFFER, sizeof(LightBlock), nullptr, GL_DYNAMIC_DRAW);
    s_tileTex = target2D(GL_R32UI, TILES_X, TILES_Y);
    GLuint vao[3], vbo[3];
    glGenVertexArrays(3, vao);
    glGenBuffers(3, vbo);
    for (int i = 0; i < 3; i++) {
        glBindVertexArray(vao[i]);
        glBindBuffer(GL_ARRAY_BUFFER, vbo[i]);
        glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, i == 2 ? 20 : 12, nullptr);
        glEnableVertexAttribArray(0);
        if (i == 2) { glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 20, (const void*)(size_t)12); glEnableVertexAttribArray(1); }
    }
    s_geoVao = vao[0]; s_dynVao = vao[1]; s_sprVao = vao[2];
    s_geoVbo = vbo[0]; s_dynVbo = vbo[1]; s_sprVbo = vbo[2];
    glBindVertexArray(0);
    s_lightReady = true;
    return true;
}

LightSetup& lightSetup() { return s_ls; }
void lightSlot(int slot, float glow) { if (slot >= 0 && slot < 17) s_slotGlow[slot] = glow; }
void lightSlotsClear() { memset(s_slotGlow, 0, sizeof(s_slotGlow)); }
//! Lampe fuer das naechste Bild. spread > 0: Scheinwerferpaar in Richtung dir, sonst rundum
void lightLamp(const LightLamp& l) { if (s_lamps.size() < 96 && l.range > 0.1f) s_lamps.push_back(l); }

static bool wantShadow() { return s_ls.shadow > 0 && s_ls.shade > 0.01f; }
static bool wantShaft()  { return s_ls.fog > 1 && s_ls.shaft > 0.01f; }
static bool embers() {
    for (float g : s_slotGlow) if (g > 0.0f) return true;
    return false;
}
//! Braucht dieses Bild nur lightPost()? Dafuer genuegt das Bild ohne Lichtdurchgang.
static bool postOn() { return s_lightReady && (s_ls.bloom > 0 || (s_ls.blur > 0 && s_ls.turbo > 0.01f)); }
//! Braucht dieses Bild den Lichtdurchgang mit LIGHT_GLSL?
bool lightOn() {
    return s_lightReady && (wantShadow() || ((s_ls.bloom > 0 || s_ls.heat > 0) && embers()) || !s_lamps.empty() || (s_ls.fog > 0 && (s_ls.fogDense > 0.0f || wantShaft())));
}

// Zeilen der Abbildung Welt -> Schattenkarte (0..1). Auf ganze Texel gerundet, sonst flimmern die Kanten beim Fahren.
static void shadowRows(float* rows, const float* sun, const float* at, float half, float deep, int size) {
    float r[3] = { sun[2], 0.0f, -sun[0] };
    const float rl = sqrtf(r[0] * r[0] + r[2] * r[2]);
    if (rl < 1e-3f) { r[0] = 1.0f; r[2] = 0.0f; } else { r[0] /= rl; r[2] /= rl; }
    const float u[3] = { sun[1] * r[2] - sun[2] * r[1], sun[2] * r[0] - sun[0] * r[2], sun[0] * r[1] - sun[1] * r[0] };
    const float k = 0.5f / half, texel = 2.0f * half / (float)size;
    const float* axis[2] = { r, u };
    for (int i = 0; i < 2; i++) {
        const float* a = axis[i];
        const float c = floorf((a[0] * at[0] + a[1] * at[1] + a[2] * at[2]) / texel) * texel;
        for (int j = 0; j < 3; j++) rows[i * 4 + j] = a[j] * k;
        rows[i * 4 + 3] = 0.5f - c * k;
    }
    const float d = 0.5f / deep, c = sun[0] * at[0] + sun[1] * at[1] + sun[2] * at[2];
    for (int j = 0; j < 3; j++) rows[8 + j] = -sun[j] * d;
    rows[11] = 0.5f + c * d;
}

static void uploadTiles(const LightView& v, LightBlock& b) {
    // Die wichtigsten Lampen zuerst: Scheinwerfer, dann was nah ist
    struct Pick { float key; int i; };
    std::vector<Pick> pick;
    for (int i = 0; i < (int)s_lamps.size(); i++) {
        const LightLamp& L = s_lamps[i];
        const float d[3] = { L.pos[0] - v.cam[0], L.pos[1] - v.cam[1], L.pos[2] - v.cam[2] };
        const float z = d[0] * v.fwd[0] + d[1] * v.fwd[1] + d[2] * v.fwd[2];
        if (z + L.range < 0.8f) continue;
        pick.push_back({ sqrtf(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]) - L.range * (L.spread > 0.0f ? 2.0f : 0.5f), i });
    }
    std::sort(pick.begin(), pick.end(), [](const Pick& p, const Pick& q) { return p.key < q.key; });
    const int n = pick.size() < (size_t)MAX_LIGHTS ? (int)pick.size() : MAX_LIGHTS;
    static uint32_t tiles[TILES_X * TILES_Y];
    memset(tiles, 0, sizeof(tiles));
    for (int i = 0; i < n; i++) {
        const LightLamp& L = s_lamps[pick[i].i];
        for (int k = 0; k < 3; k++) { b.lampPos[i][k] = L.pos[k]; b.lampCol[i][k] = L.col[k]; b.lampDir[i][k] = L.dir[k]; }
        b.lampPos[i][3] = 1.0f / (L.range * L.range);
        b.lampCol[i][3] = L.spread;
        // Kugel um die Reichweite, beim Scheinwerfer nur um den Kegel
        const float R = L.spread > 0.0f ? L.range * 0.62f : L.range, at = L.spread > 0.0f ? L.range * 0.5f : 0.0f;
        float d[3];
        for (int k = 0; k < 3; k++) d[k] = L.pos[k] + L.dir[k] * at - v.cam[k];
        const float z = d[0] * v.fwd[0] + d[1] * v.fwd[1] + d[2] * v.fwd[2];
        const float x = d[0] * v.right[0] + d[1] * v.right[1] + d[2] * v.right[2], y = d[0] * v.up[0] + d[1] * v.up[1] + d[2] * v.up[2];
        int x0 = 0, x1 = TILES_X - 1, y0 = 0, y1 = TILES_Y - 1;
        if (z > R * 1.15f) {
            const float s = v.fov / sqrtf(z * z - R * R) * R * 1.12f, cx = v.halfW + v.fov * x / z, cy = v.halfH - v.fov * y / z;
            const float tx = (float)TILES_X / (2.0f * v.halfW), ty = (float)TILES_Y / (2.0f * v.halfH);
            x0 = std::max(x0, (int)floorf((cx - s) * tx)); x1 = std::min(x1, (int)floorf((cx + s) * tx));
            y0 = std::max(y0, (int)floorf((cy - s) * ty)); y1 = std::min(y1, (int)floorf((cy + s) * ty));
        }
        for (int ty = y0; ty <= y1; ty++) for (int tx = x0; tx <= x1; tx++) tiles[ty * TILES_X + tx] |= 1u << i;
    }
    b.misc[0] = (float)n;
    glActiveTexture(GL_TEXTURE0 + UNIT_TILES);
    glBindTexture(GL_TEXTURE_2D, s_tileTex);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, TILES_X, TILES_Y, GL_RED_INTEGER, GL_UNSIGNED_INT, tiles);
}

static void drawShadowSprites(const ShadowCell& S, const std::vector<ShadowSprite>& list) {
    if (list.empty()) return;
    // Quer zur Sonne aufgestellt, damit auch von der Seite ein voller Umriss faellt
    const float l = sqrtf(S.sun[0] * S.sun[0] + S.sun[2] * S.sun[2]);
    const float ax = l > 0.05f ? S.sun[2] / l : 1.0f, az = l > 0.05f ? -S.sun[0] / l : 0.0f;
    std::vector<float> v;
    v.reserve(list.size() * 30);
    for (const ShadowSprite& s : list)
        for (int k : { 0, 1, 2, 0, 2, 3 }) {
            const float side = (k == 0 || k == 3) ? -0.5f : 0.5f, top = k < 2 ? 1.0f : 0.0f;
            const float p[5] = { s.base[0] + ax * s.w * side, s.base[1] + s.h * top, s.base[2] + az * s.w * side, (side < 0.0f) != s.flip ? 0.0f : 1.0f, 1.0f - top };
            v.insert(v.end(), p, p + 5);
        }
    glBindVertexArray(s_sprVao);
    glBindBuffer(GL_ARRAY_BUFFER, s_sprVbo);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(v.size() * 4), v.data(), GL_STREAM_DRAW);
    glUseProgram(s_progShadowSprite);
    glUniform4fv(s_uSsRows, 3, S.rowsD);
    glActiveTexture(GL_TEXTURE0);
    for (size_t i = 0; i < list.size(); i++) {
        if (!glIsTexture(list[i].tex)) continue;            // seit dem letzten Bild freigegeben
        glBindTexture(GL_TEXTURE_2D, list[i].tex);
        glDrawArrays(GL_TRIANGLES, (GLint)i * 6, 6);
    }
}

static void buildChunks(const WorldGeo& g) {
    s_chunks.clear();
    for (int from = 0; from < g.verts; from += CHUNK) {
        Chunk c = { { 1e9f, 1e9f, 1e9f }, { -1e9f, -1e9f, -1e9f } };
        for (int i = from, to = std::min(from + CHUNK, g.verts); i < to; i++)
            for (int k = 0; k < 3; k++) { c.lo[k] = std::min(c.lo[k], g.xyz[i * 3 + k]); c.hi[k] = std::max(c.hi[k], g.xyz[i * 3 + k]); }
        s_chunks.push_back(c);
    }
}

// Nur die Stuecke der Strecke zeichnen, die in der Karte liegen; Nachbarn in einem Zug
static void drawChunks(const float* rows) {
    int first = -1;
    const int n = (int)s_chunks.size();
    for (int i = 0; i <= n; i++) {
        bool in = i < n;
        for (int a = 0; in && a < 2; a++) {
            const float* r = rows + a * 4;
            float mid = r[3], ext = 0.0f;
            for (int k = 0; k < 3; k++) { mid += r[k] * (s_chunks[i].lo[k] + s_chunks[i].hi[k]) * 0.5f; ext += fabsf(r[k]) * (s_chunks[i].hi[k] - s_chunks[i].lo[k]) * 0.5f; }
            in = mid + ext > 0.0f && mid - ext < 1.0f;
        }
        if (in && first < 0) first = i;
        if (!in && first >= 0) { glDrawArrays(GL_TRIANGLES, first * CHUNK, std::min(i * CHUNK, s_geoVerts) - first * CHUNK); first = -1; }
    }
}

// Dreiecke der Karts und Figuren, die in die kleine Karte fallen
static const std::vector<float>& nearTris(const WorldGeo& g, const float* rows) {
    static std::vector<float> out;
    out.clear();
    for (int i = 0; i + 2 < g.dynVerts; i += 3) {
        const float* p = g.dyn + i * 3;
        const float u = rows[0] * p[0] + rows[1] * p[1] + rows[2] * p[2] + rows[3], v = rows[4] * p[0] + rows[5] * p[1] + rows[6] * p[2] + rows[7];
        if (u > -0.05f && u < 1.05f && v > -0.05f && v < 1.05f) out.insert(out.end(), p, p + 9);
    }
    return out;
}

static void renderShadows(const LightView& v, const WorldGeo& g, ShadowCell& S) {
    const int big = v.cell == 0 && v.w >= v.tw && !s_windowed ? 2048 : 1024, small = big / 2;
    if (S.sizeS != big) {
        if (S.texS) { glDeleteTextures(1, &S.texS); glDeleteTextures(1, &S.texD); glDeleteFramebuffers(1, &S.fboS); glDeleteFramebuffers(1, &S.fboD); }
        glActiveTexture(GL_TEXTURE0);
        S.texS = shadowTex(big); S.texD = shadowTex(small);
        S.fboS = depthOnlyFbo(S.texS); S.fboD = depthOnlyFbo(S.texD);
        S.sizeS = big; S.sizeD = small; S.valid = false;
    }
    if (g.rev != s_geoRev || s_geoVerts != g.verts) {
        glBindBuffer(GL_ARRAY_BUFFER, s_geoVbo);
        glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)g.verts * 12, g.xyz, GL_STATIC_DRAW);
        s_geoRev = g.rev; s_geoVerts = g.verts;
        buildChunks(g);
        for (ShadowCell& c : s_shadow) c.valid = false;
    }
    // Mitte ein Stueck vor der Kamera, dort wird geschaut
    const float halfS = 78.0f, halfD = 22.0f, fl = sqrtf(v.fwd[0] * v.fwd[0] + v.fwd[2] * v.fwd[2]) + 1e-4f;
    const float fx = v.fwd[0] / fl, fz = v.fwd[2] / fl;
    const float at[3] = { v.cam[0] + fx * 50.0f, v.cam[1] - 4.0f, v.cam[2] + fz * 50.0f };
    const float* sun = s_ls.sun;
    const float moved = fabsf(at[0] - S.at[0]) + fabsf(at[1] - S.at[1]) + fabsf(at[2] - S.at[2]);
    const float turned = S.sun[0] * sun[0] + S.sun[1] * sun[1] + S.sun[2] * sun[2];

    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_BLEND);
    glEnable(GL_DEPTH_TEST);
    glDepthMask(GL_TRUE);
    glDepthFunc(GL_LESS);
    glClearDepthf(1.0f);
    glEnable(GL_POLYGON_OFFSET_FILL);
    glPolygonOffset(1.5f, 2.0f);
    if (!S.valid || S.rev != g.rev || moved > 14.0f || turned < 0.99998f) {
        memcpy(S.sun, sun, 12);
        memcpy(S.at, at, 12);
        S.rev = g.rev; S.valid = true;
        shadowRows(S.rowsS, S.sun, S.at, halfS, 160.0f, big);
        glBindFramebuffer(GL_FRAMEBUFFER, S.fboS);
        glViewport(0, 0, big, big);
        glClear(GL_DEPTH_BUFFER_BIT);
        glUseProgram(s_progShadow);
        glUniform4fv(s_uShRows, 3, S.rowsS);
        glUniform1f(s_uShTop, v.cam[1] + s_ls.top);
        glBindVertexArray(s_geoVao);
        drawChunks(S.rowsS);
    }
    const float near3[3] = { v.cam[0] + fx * 19.0f, v.cam[1] - 4.0f, v.cam[2] + fz * 19.0f };
    shadowRows(S.rowsD, S.sun, near3, halfD, 60.0f, small);
    glBindFramebuffer(GL_FRAMEBUFFER, S.fboD);
    glViewport(0, 0, small, small);
    glClear(GL_DEPTH_BUFFER_BIT);
    const std::vector<float>& dyn = nearTris(g, S.rowsD);
    if (!dyn.empty()) {
        glBindVertexArray(s_dynVao);
        glBindBuffer(GL_ARRAY_BUFFER, s_dynVbo);
        glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(dyn.size() * 4), dyn.data(), GL_STREAM_DRAW);
        glUseProgram(s_progShadow);
        glUniform4fv(s_uShRows, 3, S.rowsD);
        glUniform1f(s_uShTop, 1e6f);
        glDrawArrays(GL_TRIANGLES, 0, (GLsizei)(dyn.size() / 3));
    }
    shadowKarts(S.rowsD);
    drawShadowSprites(S, s_spritesLast[v.cell]);
    glDisable(GL_POLYGON_OFFSET_FILL);
    glPolygonOffset(0.0f, 0.0f);
    glClearDepthf(0.0f);
}

//! Vor der Szene eines Fensters. Auch rufen, wenn lightOn() false ist (raeumt auf).
static void lightShadow(const LightView& v0, const WorldGeo& g) {
    s_lvOn = false;
    s_lsNow = s_ls;                                 // lightPost() laeuft erst, wenn die Lua-Seite schon wieder abgeschaltet hat
    if (!lightOn()) { s_lamps.clear(); s_lvOn = postOn(); s_shadow[v0.cell < 0 ? 0 : v0.cell % SHADOW_CELLS].on = false; return; }
    LightView v = v0;
    v.cell = v.cell < 0 ? 0 : v.cell % SHADOW_CELLS;
    s_lv = v;
    s_lvOn = true;
    ShadowCell& S = s_shadow[v.cell];
    s_spritesLast[v.cell].swap(s_spritesNow[v.cell]);
    s_spritesNow[v.cell].clear();
    S.on = (wantShadow() || wantShaft()) && g.verts > 0;
    if (S.on) renderShadows(v, g, S); else S.valid = false;

    static LightBlock b;
    const LightSetup& L = s_ls;
    for (int i = 0; i < 3; i++) { b.cam[i] = v.cam[i]; b.right[i] = v.right[i]; b.up[i] = v.up[i]; b.fwd[i] = v.fwd[i]; b.sun[i] = L.sun[i]; }
    b.cam[3] = fmodf(v.time, 600.0f); b.right[3] = v.halfW; b.up[3] = v.halfH; b.fwd[3] = 1.0f / v.fov;
    b.sun[3] = S.on && wantShadow() ? 1.0f : 0.0f;
    for (int i = 0; i < 3; i++) b.shade[i] = 1.0f + (L.shadeCol[i] - 1.0f) * L.shade;
    b.shade[3] = L.shadow > 1 ? 1.0f : 0.0f;
    memcpy(b.rowsS, S.rowsS, sizeof(b.rowsS));
    memcpy(b.rowsD, S.rowsD, sizeof(b.rowsD));
    for (int i = 0; i < 3; i++) { b.fogCol[i] = L.fogCol[i]; b.fogSun[i] = L.fogSun[i]; }
    b.fogCol[3] = L.fog > 0 ? L.fogDense : 0.0f; b.fogSun[3] = L.fogMax;
    b.fogPar[0] = L.fogBase; b.fogPar[1] = L.fogFall; b.fogPar[2] = (float)v.x; b.fogPar[3] = (float)v.y;
    b.misc[1] = S.sizeS ? 1.4f / (float)S.sizeS : 0.0f; b.misc[2] = S.sizeD ? 1.6f / (float)S.sizeD : 0.0f;
    for (int i = 0; i < 17; i++) b.slots[i >> 2][i & 3] = s_slotGlow[i];
    uploadTiles(v, b);
    s_lamps.clear();
    glBindBuffer(GL_UNIFORM_BUFFER, s_lightUbo);
    glBufferData(GL_UNIFORM_BUFFER, sizeof(b), &b, GL_DYNAMIC_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, UBO_LIGHT, s_lightUbo);
    // Ohne Schatten trotzdem etwas Gueltiges anbinden
    if (!s_shadow[0].texS && !S.texS) { glActiveTexture(GL_TEXTURE0); s_shadow[v.cell].texS = shadowTex(16); s_shadow[v.cell].texD = shadowTex(16); S.fboS = depthOnlyFbo(S.texS); S.fboD = depthOnlyFbo(S.texD); S.sizeS = 16; }
    glActiveTexture(GL_TEXTURE0 + UNIT_STATIC);
    glBindTexture(GL_TEXTURE_2D, S.texS ? S.texS : s_shadow[0].texS);
    glActiveTexture(GL_TEXTURE0 + UNIT_DYN);
    glBindTexture(GL_TEXTURE_2D, S.texD ? S.texD : s_shadow[0].texD);
    glActiveTexture(GL_TEXTURE0 + UNIT_DEPTH);
    glBindTexture(GL_TEXTURE_2D, v.depth);
    glActiveTexture(GL_TEXTURE0);
    glBindFramebuffer(GL_FRAMEBUFFER, v.fbo);
    glViewport(0, 0, v.tw, v.th);
}

//! Gemaltes Bild in der Welt merken: Es wirft im naechsten Bild einen Schatten. Ecken wie bei image().
static void lightSprite(const DecodedPng& p, const float x[4], const float y[4], float iz) {
    if (!s_lvOn || !wantShadow() || iz >= NEAR || iz < 54000.0f / 60.0f) return;
    std::vector<ShadowSprite>& list = s_spritesNow[s_lv.cell];
    if (list.size() >= (size_t)MAX_SHADOW_SPRITES) return;
    const float z = 54000.0f / iz, k = z / s_lv.fov;
    const float mx = ((x[2] + x[3]) * 0.5f - s_lv.halfW) * k, my = (s_lv.halfH - (y[2] + y[3]) * 0.5f) * k;
    ShadowSprite s;
    s.w = fabsf(x[2] - x[3]) * k;
    s.h = fabsf(y[3] - y[0]) * k;
    if (s.h < 0.3f) return;
    for (int i = 0; i < 3; i++) s.base[i] = s_lv.cam[i] + s_lv.fwd[i] * z + s_lv.right[i] * mx + s_lv.up[i] * my;
    s.flip = false;
    s.tex = paintedTex((uint64_t)(uintptr_t)&p, p.rgb, p.alpha, p.w, p.h);
    list.push_back(s);
}

//! Nebel fuer ein gemaltes Bild: Farbe * mul + add. Dieselbe Formel wie gfxFog(), einmal fuer den Fusspunkt.
static void lightTint(const float x[4], const float y[4], float iz, float mul[3], float add[3]) {
    for (int i = 0; i < 3; i++) { mul[i] = 1.0f; add[i] = 0.0f; }
    const LightSetup& L = s_lsNow;
    if (!s_lvOn || L.fog <= 0 || L.fogDense <= 0.0f || iz >= NEAR) return;
    const float z = 54000.0f / std::max(iz, 8.0f), sx = ((x[2] + x[3]) * 0.5f - s_lv.halfW) / s_lv.fov, sy = (s_lv.halfH - (y[0] + y[2]) * 0.5f) / s_lv.fov;
    float ray[3], n = 0.0f, toSun = 0.0f;
    for (int i = 0; i < 3; i++) { ray[i] = s_lv.fwd[i] + sx * s_lv.right[i] + sy * s_lv.up[i]; n += ray[i] * ray[i]; toSun += ray[i] * L.sun[i]; }
    n = sqrtf(n);
    const float top = std::min(std::max(L.fogFall * (s_lv.cam[1] - L.fogBase), -4.0f), 30.0f), run = std::min(std::max(L.fogFall * ray[1] * z, -30.0f), 30.0f);
    const float flat = L.fogDense * z * n, sum = std::min(flat, flat * expf(-top) * (fabsf(run) < 0.01f ? 1.0f : (1.0f - expf(-run)) / run));
    const float a = L.fogMax * (1.0f - expf(-sum)), s = std::max(toSun / n, 0.0f), t = s * s * s * s * s * s;
    for (int i = 0; i < 3; i++) { mul[i] = 1.0f - a; add[i] = a * (L.fogCol[i] + (L.fogSun[i] - L.fogCol[i]) * t); }
}

// ===== Nachbearbeitung =====

static GLuint colorFbo(GLuint tex) {
    GLuint f;
    glGenFramebuffers(1, &f);
    glBindFramebuffer(GL_FRAMEBUFFER, f);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
    return f;
}
static GLuint smoothTex(GLenum fmt, int w, int h) {
    const GLuint t = target2D(fmt, w, h);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    return t;
}

static PostSet& postSet(int w, int h) {
    for (PostSet& p : s_post) if (p.w == w && p.h == h) return p;
    PostSet& p = s_post[s_postNext];
    s_postNext ^= 1;
    if (p.w) { glDeleteTextures(POST_TEX, p.tex); glDeleteFramebuffers(POST_TEX, p.fbo); }
    glActiveTexture(GL_TEXTURE0);
    static const int PART[POST_TEX] = { 8, 8, 8, 1, 2 };
    for (int i = 0; i < POST_TEX; i++) {
        p.sw[i] = std::max(4, w / PART[i]); p.sh[i] = std::max(4, h / PART[i]);
        p.tex[i] = smoothTex(GL_RGBA8, p.sw[i], p.sh[i]);
        p.fbo[i] = colorFbo(p.tex[i]);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, p.fbo[POST_BRIGHT]);              // FS_GATHER schreibt beide zugleich
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT1, GL_TEXTURE_2D, p.tex[POST_SHAFT], 0);
    static const GLenum BOTH[2] = { GL_COLOR_ATTACHMENT0, GL_COLOR_ATTACHMENT1 };
    glDrawBuffers(2, BOTH);
    p.w = w; p.h = h;
    return p;
}

// Der alte Inhalt wird ganz uebermalt: nicht erst in den Kachelspeicher laden
static void dropOld(GLenum target = GL_FRAMEBUFFER) { const GLenum a[2] = { GL_COLOR_ATTACHMENT0, GL_COLOR_ATTACHMENT1 }; glInvalidateFramebuffer(target, 2, a); }

static void postPass(GLuint prog, PostSet& P, int to, GLuint src, float texelX, float texelY, const float* rect = nullptr) {
    static const float whole[4] = { 0.0f, 0.0f, 1.0f, 1.0f };
    glBindFramebuffer(GL_FRAMEBUFFER, P.fbo[to]);
    glViewport(0, 0, P.sw[to], P.sh[to]);
    dropOld();
    glUseProgram(prog);
    glUniform4fv(uni(prog, "uSrc"), 1, rect ? rect : whole);
    glUniform2f(uni(prog, "uTexel"), texelX, texelY);
    if (src) { glActiveTexture(GL_TEXTURE0); glBindTexture(GL_TEXTURE_2D, src); }
    glDrawArrays(GL_TRIANGLES, 0, 3);
}

static void toPicture();
static GLuint noGlow() {                            // schwarz, wenn nur die Unschaerfe an ist
    static GLuint t = 0;
    if (!t) { glActiveTexture(GL_TEXTURE0); t = target2D(GL_RGBA8, 1, 1); const uint8_t zero[4] = {}; glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, zero); }
    return t;
}
//! Nach Welt, Rauch und Figuren eines Fensters, vor den Anzeigen
static void lightPost(const LightView& v) {
    if (!s_lvOn) return;
    s_lvOn = false;
    const LightSetup& L = s_lsNow;
    const ShadowCell& S = s_shadow[v.cell < 0 ? 0 : v.cell % SHADOW_CELLS];
    const bool shaft = L.fog > 1 && L.shaft > 0.01f && S.on, heat = L.heat > 0, blur = L.blur > 0 && L.turbo > 0.01f, bloom = L.bloom > 0 && L.glow > 0.0f;
    bool embers = false;
    for (float g : s_slotGlow) embers |= g > 0.9f;
    if (!shaft && !blur && !bloom && !(heat && embers)) return;
    PostSet& P = postSet(v.w, v.h);
    const float rect[4] = { (float)v.x / (float)v.tw, (float)v.y / (float)v.th, (float)v.w / (float)v.tw, (float)v.h / (float)v.th };
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_BLEND);
    glDepthMask(GL_FALSE);
    glBindVertexArray(s_emptyVao);

    const bool needBloom = bloom || (heat && embers);
    if (needBloom || shaft || blur) {
        glUseProgram(s_progGather);
        glUniform2f(uni(s_progGather, "uFrom"), needBloom ? L.glowFrom : 0.0f, shaft ? L.shaft : 0.0f);
        glUniform1f(uni(s_progGather, "uKartZ"), L.kartZ);
        glActiveTexture(GL_TEXTURE0 + 3);
        glBindTexture(GL_TEXTURE_2D, v.depth);
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, v.color);
        glBindSampler(0, s_smooth);                            // das Bildziel selbst bleibt auf "naechster Punkt"
        postPass(s_progGather, P, POST_BRIGHT, v.color, 1.0f / (float)v.tw, 1.0f / (float)v.th, rect);
        glBindSampler(0, 0);
    }
    if (needBloom || shaft) {
        const float k = bloom ? L.glow : 0.0f;
        glUseProgram(s_progHalo);
        glUniform2f(uni(s_progHalo, "uGlow"), needBloom ? std::max(k, 0.001f) : 0.0f, k * (L.bloom > 1 ? 1.5f : 1.1f));
        glUniform4f(uni(s_progHalo, "uShaftCol"), L.shaftCol[0], L.shaftCol[1], L.shaftCol[2], shaft ? 1.0f : 0.0f);
        glActiveTexture(GL_TEXTURE0 + 2); glBindTexture(GL_TEXTURE_2D, P.tex[POST_SHAFT]);
        postPass(s_progHalo, P, POST_GLOW, P.tex[POST_BRIGHT], 1.0f / (float)P.sw[POST_BRIGHT], 1.0f / (float)P.sh[POST_BRIGHT]);
    }

    if (blur) {
        glUseProgram(s_progBlur);
        glUniform1f(uni(s_progBlur, "uTurbo"), L.turbo);
        glUniform1f(uni(s_progBlur, "uKartZ"), L.kartZ);
        glActiveTexture(GL_TEXTURE0 + 3); glBindTexture(GL_TEXTURE_2D, v.depth);
        glActiveTexture(GL_TEXTURE0 + 2); glBindTexture(GL_TEXTURE_2D, P.tex[POST_SHAFT]);
        glActiveTexture(GL_TEXTURE0);
        glBindSampler(0, s_smooth);
        postPass(s_progBlur, P, POST_BLUR, v.color, 1.0f / (float)v.tw, 1.0f / (float)v.th, rect);
        glBindSampler(0, 0);
    }

    const bool copy = heat && embers;
    if (s_windowed) {                                // geteiltes Bild: beim Umzug ins ganze Bild gleich alles zusammen, das spart zwei Durchgaenge
        const Cell at = s_winAt;
        s_winOpen = false;
        toPicture();
        s_cell = at;                                 // die Anzeigen malt dieses Fenster schon dort
        glDisable(GL_SCISSOR_TEST);
        glDisable(GL_BLEND);
        glViewport(at.x, at.y, at.w, at.h);
        glUseProgram(s_progFinal);
        glUniform4fv(uni(s_progFinal, "uSrc"), 1, rect);
        glUniform4f(uni(s_progFinal, "uMove"), copy ? 1.0f : 0.0f, blur ? L.turbo : 0.0f, L.kartZ, fmodf(v.time, 600.0f));
        const GLuint tex[3] = { v.color, needBloom || shaft ? P.tex[POST_GLOW] : noGlow(), blur ? P.tex[POST_BLUR] : 0 };
        for (int i = 2; i >= 0; i--) { glActiveTexture(GL_TEXTURE0 + i); glBindTexture(GL_TEXTURE_2D, tex[i]); }
        glBindSampler(0, s_smooth);
        glBindVertexArray(s_emptyVao);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        glBindSampler(0, 0);
        for (int i = 3; i >= 0; i--) { glActiveTexture(GL_TEXTURE0 + i); glBindTexture(GL_TEXTURE_2D, 0); }
        glViewport(0, 0, s_w, s_h);
        return;
    }
    const bool whole = copy && v.w == v.tw && v.h == v.th && !s_windowed;       // geteiltes Bild: die anderen Fenster muessen stehen bleiben
    if (copy && !whole) {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, v.fbo);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, P.fbo[POST_COPY]);
        dropOld(GL_DRAW_FRAMEBUFFER);
        glBlitFramebuffer(v.x, v.y, v.x + v.w, v.y + v.h, 0, 0, v.w, v.h, GL_COLOR_BUFFER_BIT, GL_NEAREST);
    }
    const GLuint prog = copy ? s_progFinal : s_progAdd;
    if (whole) otherPicture();
    glBindFramebuffer(GL_FRAMEBUFFER, copy ? noDepth() : v.fbo);     // die Tiefe wird gleich gelesen
    if (whole) { dropOld(); glBindSampler(0, s_smooth); }
    glViewport(v.x, v.y, v.w, v.h);
    if (blur && !copy) {
        glUseProgram(s_progOver);
        glActiveTexture(GL_TEXTURE0 + 2); glBindTexture(GL_TEXTURE_2D, P.tex[POST_BLUR]);
        glEnable(GL_BLEND); glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        if (!needBloom && !shaft) { glDisable(GL_BLEND); glBindTexture(GL_TEXTURE_2D, 0); glActiveTexture(GL_TEXTURE0); glViewport(0, 0, v.tw, v.th); return; }
    }
    glUseProgram(prog);
    glUniform4fv(uni(prog, "uSrc"), 1, rect);
    if (copy) glUniform4f(uni(prog, "uMove"), heat && embers ? 1.0f : 0.0f, blur ? L.turbo : 0.0f, L.kartZ, fmodf(v.time, 600.0f));
    glActiveTexture(GL_TEXTURE0);     glBindTexture(GL_TEXTURE_2D, whole ? v.color : P.tex[POST_COPY]);
    glActiveTexture(GL_TEXTURE0 + 1); glBindTexture(GL_TEXTURE_2D, needBloom || shaft ? P.tex[POST_GLOW] : 0);
    glActiveTexture(GL_TEXTURE0 + 2); glBindTexture(GL_TEXTURE_2D, blur ? P.tex[POST_BLUR] : 0);
    glActiveTexture(GL_TEXTURE0 + 3); glBindTexture(GL_TEXTURE_2D, 0);
    if (!copy) { glEnable(GL_BLEND); glBlendFunc(GL_ONE_MINUS_DST_COLOR, GL_ONE); }
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glDisable(GL_BLEND);
    glBindSampler(0, 0);
    for (int i = 3; i >= 0; i--) { glActiveTexture(GL_TEXTURE0 + i); glBindTexture(GL_TEXTURE_2D, 0); }
    glViewport(0, 0, v.tw, v.th);
}
