// Lola-Kart 3D · Grafikeinheit: Belaege, Wasser, Edelsteine, Spiegelungen, Himmel und Tageslicht (eingebunden von LuaRenderer3DGpu.cpp)
//
// Vorbild ist Zeile fuer Zeile der Prozessor (LuaRenderer3DFx.h, LuaRenderer3DAtmo.h); wer dort eine Formel aendert, aendert sie
// auch hier. Ablauf je Fenster, wenn ein Effekt oder das Wetter an ist:
//   1. Szene in Farbe wie gemalt (s_sceneTex), daneben Glaette, Neigung und Material (s_infoTex) und die Tiefe
//   2. Umgebungsverdeckung in halber Aufloesung (s_aoTex), Lampen in halber Aufloesung (s_lampTex)
//   3. Ein Durchgang fuer Verdeckung, Licht und Dunst ins Bildziel: jeder Bildpunkt wird genau einmal beleuchtet
//   4. Sterne, Fenster, Laternen; dann Spiegelungen im nassen Boden; dann Figuren und Anzeigen
#pragma once

// ===== Gemeinsame Bausteine der Programme =====

static const char* GLSL_HEAD = R"(#version 300 es
precision highp float;
precision highp int;
precision mediump sampler2D;
precision mediump sampler2DArray;
layout(std140) uniform View {
    vec4 cPos, cRight, cUp, cFwd;        // w: halbe Breite, halbe Hoehe, 1 / Brennweite, Zeit
    ivec4 cCell;                         // Ecke und Groesse des Fensters
    vec4 cSize;                          // 1 / Groesse des Bildziels, Neigung und Richtung der Kamera
    vec4 surfP[16];
    vec4 cloudP;
    vec4 liqOff[16], liqDeep[16], liqLight[16], liqPar[16], swellPh[16], swellG[16], skyRow[16];
    vec4 sunWater;
    vec4 dayLight, haze, glow, hazeP;    // dayLight.w: Lampen an, haze.w: Richtung der Sonne
    vec4 sunAt, sunCol;                  // sunCol.w: kleinster Spiegelgrad
    vec4 domeA, domeB, domeC, domeD;     // siehe fillView
    ivec4 skyRange; vec4 skyU, skyTop, skyGround;
};
vec2 inCell() { return gl_FragCoord.xy - vec2(cCell.xy); }
vec3 rayAt(vec2 p) { vec2 s = vec2(p.x - cPos.w, cRight.w - p.y) * cUp.w; return cFwd.xyz + s.x * cRight.xyz + s.y * cUp.xyz; }
float izOf(float d) { return d * 65536.0; }
vec3 rgb565(int c) { return vec3(float((c >> 11) & 31) / 31.0, float((c >> 5) & 63) / 63.0, float(c & 31) / 31.0); }
)";

// Ecken der Welt fuer die Sonderprogramme
static const char* VS_LOOK = R"(#version 300 es
layout(location = 0) in highp vec3 aPos;
layout(location = 1) in highp vec2 aUv;
layout(location = 2) in highp uint aCol;
layout(location = 3) in highp uvec2 aLook;
layout(location = 4) in mediump ivec2 aSun;
layout(location = 5) in mediump uint aFlags;
layout(location = 6) in highp uvec2 aCoat;
uniform highp vec4 uView;
out highp vec2 vUv;
flat out highp ivec4 vInfo;          // Farbe, Texturplatz, Helligkeit, Zusatzbits
flat out mediump vec2 vSun;
flat out highp int vExtra;
void main() {
    highp float w = 54000.0 / aPos.z;
    gl_Position = vec4(aPos.xy * uView.xy + uView.zw, aPos.z * (2.0 / 65536.0) - 1.0, 1.0) * w;
    vUv = aUv;
    vInfo = ivec4(int(aCol), int(aLook.x), int(aLook.y), int(aFlags));
    vSun = vec2(aSun);
    vExtra = int(aCoat.x);
})";

// Belag, wie writeSpanHd
static const char* FS_SURFACE = R"(
uniform sampler2DArray uSurf, uSlope;
uniform sampler2D uMacro, uPool, uRipple, uCloud;
in vec2 vUv;
flat in ivec4 vInfo;
flat in mediump vec2 vSun;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
void main() {
    int slot = vInfo.y - 1;
    vec3 at = vec3(vUv, float(slot));
    vec3 c = texture(uSurf, at).rgb;
    vec2 n = texture(uSlope, at).rg * 127.0;
    float z = 54000.0 / max(izOf(gl_FragCoord.z), 1.0);
    vec3 w = cPos.xyz + z * rayAt(inCell());
    bool floorish = (vInfo.w & 1) != 0;
    float lift = floorish ? 0.0 : w.y;
    float a = dot(n, vSun) * (1.0 / 512.0);
    float mac = (texture(uMacro, (w.xz + vec2(lift, lift * 0.6)) * (1.0 / 90.0) + 0.5 / 128.0).r * 255.0 - 128.0) * (floorish ? 0.042 : 0.018);
    if (floorish && cloudP.x > 0.02) {
        float q = texture(uCloud, w.xz * (1.0 / 520.0) + cloudP.zw * 1.5 + 0.5 / 128.0).r;
        mac -= clamp((q - (1.0 - cloudP.y)) * 5.0, 0.0, 1.0) * cloudP.x * 9.0;
    }
    vec4 P = surfP[slot];
    float wet = 0.0;
    oInfo = vec4(0.0, 0.5, 0.5, float(slot + 1) / 255.0);
    if (floorish && (P.x > 0.0 || P.y > 0.0)) {
        wet = P.x;
        if (P.y > 0.0) {
            float edge = 215.0 - 170.0 * P.y, p = texture(uPool, w.xz * (1.0 / 90.0) + 0.5 / 128.0).r * 255.0;
            wet = max(wet, smoothstep(edge - 55.0, edge, p) * 11.0 + smoothstep(edge, edge + 14.0, p) * 18.0);
            wet = max(wet, P.z);
        }
        float pool = wet - P.x;
        if (pool > 10.0 && P.w > 0.0) n += texture(uRipple, vUv * 2.0).rg * 127.0;
        a = a * (32.0 - wet) / 32.0 - max(pool, 0.0) * 9.0 / 32.0;
        if (wet >= 1.0) oInfo.xyz = vec3(wet / 31.0, clamp(n * (36.0 - wet) / 256.0, -16.0, 15.0) / 32.0 + 0.5);
    }
    a = clamp((a + mac + 32.0) * float(vInfo.z) / 255.0 - 32.0, -28.0, 20.0) / 32.0;
    oCol = vec4(a > 0.0 ? mix(c, vec3(1.0), a) : c * (1.0 + a), 1.0);
})";

// Wasser und Lava, wie writeSpanLiquid mit liqBuildFineWater und liqWebColor; gerechnet statt nachgeschlagen
static const char* FS_LIQUID = R"(
uniform sampler2D uSlopes, uWeb, uBelow;
uniform highp sampler2D uBelowZ;
in vec2 vUv;
flat in ivec4 vInfo;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
vec3 lava(float d, vec3 deep, vec3 light) {
    if (d < 0.13) return mix(vec3(1.0, 0.95, 0.62), light, d / 0.13);
    if (d < 0.30) return mix(light, vec3(0.93, 0.30, 0.05), (d - 0.13) / 0.17);
    if (d < 0.55) return mix(vec3(0.93, 0.30, 0.05), vec3(0.52, 0.10, 0.05), (d - 0.30) / 0.25);
    return mix(vec3(0.52, 0.10, 0.05), deep, clamp((d - 0.55) / 0.45, 0.0, 1.0));
}
void main() {
    int slot = vInfo.y - 1;
    vec4 par = liqPar[slot];                                // Art, Hoehe der Duenung, Klarheit
    vec2 a = vUv + liqOff[slot].xy, b = vec2(vUv.x * 2.6016 + vUv.y * 0.6641, vUv.y * 2.6016 - vUv.x * 0.6641) + liqOff[slot].zw;
    vec2 dx = dFdx(vUv) * 256.0, dy = dFdy(vUv) * 256.0;
    float mip = clamp(0.25 * log2(max(dot(dx, dx) * dot(dy, dy), 1.0)), 0.0, 4.0);
    float iz = izOf(gl_FragCoord.z), z = 54000.0 / max(iz, 1.0);
    vec3 deep = liqDeep[slot].rgb, light = liqLight[slot].rgb;
    oInfo = vec4(0.0, 0.5, 0.5, float(slot + 1) / 255.0);
    if (par.x > 1.5 && par.x < 2.5) {
        float s = (texture(uWeb, a).r + texture(uWeb, b).r) * 255.0;
        vec3 c = lava(clamp(abs(s - 127.0) / 78.0, 0.0, 1.0), deep, light);
        oCol = vec4(mix(c, vec3(liqDeep[slot].w, liqLight[slot].w, liqPar[slot].w), mip / 4.6), 1.0);
        return;
    }
    vec2 dir = vec2(sin(cSize.w), cos(cSize.w)), p = inCell();
    vec2 s1 = texture(uSlopes, a).rg * 127.0, s2 = texture(uSlopes, b).rg * 127.0;
    float idx = clamp(64.0 + dot(s1, dir) * 0.707, 0.0, 127.0) + clamp(64.0 + dot(s2, dir) * 0.707, 0.0, 127.0);
    if (par.y > 0.0) {                                      // Duenung: dieselben vier Wellen wie swellHeight
        vec4 ph = 3.14159265 * (vec4(2.0, 4.0, 1.0, 6.0) * vUv.x + vec4(3.0, 3.0, 6.0, 5.0) * vUv.y) + swellPh[slot];
        float fade = mip < 1.0 ? 1.0 : mix(1.0, 0.19, (mip - 1.0) / 3.0);
        idx += clamp(dot(swellG[slot], cos(ph)), -60.0, 60.0) * fade;
    }
    float el = clamp(atan((p.y - cRight.w) * cUp.w) - cSize.z, 0.0, 1.25), t = sqrt(el / 1.25), s = (idx - 127.0) / 128.0;
    float tilt = s * 0.60 * (0.30 + 0.70 * t), graze = clamp(el + tilt, 0.015, 1.5), up = clamp(el + 2.0 * tilt, 0.0, 1.4);
    float one = 1.0 - sin(graze), fres = 0.03 + 0.80 * one * one * one * one;
    float sf = clamp(up / 0.9, 0.0, 1.0) * 15.0;
    int s0 = int(sf);
    vec3 sky = mix(skyRow[s0].rgb, skyRow[min(s0 + 1, 15)].rgb, sf - float(s0));
    float dEl = up - sunWater.y * 0.75;
    float glint = clamp(sunWater.x * exp(-dEl * dEl * 26.0) * 0.55 + clamp((s - 0.58) * 2.6, 0.0, 0.60), 0.0, 0.92);
    vec3 c = mix(deep, light, clamp(0.36 + s * 1.45, 0.0, 1.0)) * (1.0 - fres) * (1.0 - glint) + sky * fres * (1.0 - glint) + vec3(1.0, 0.97, 0.90) * glint;
    oInfo = vec4(24.0 / 31.0, clamp((idx - 128.0) / vec2(8.0, 4.0), -16.0, 15.0) / 32.0 + 0.5, float((slot + 1) | 128) / 255.0);
    float h = float(vInfo.x) / 128.0;                       // Hoehe der Kamera ueber dem Wasser
    if (par.z > 0.0 && h >= 0.2) {
        ivec2 at = ivec2(gl_FragCoord.xy);
        float crest = idx * 0.5, sc = h * 16.0 / (par.z * iz);
        float deepHere = (iz - izOf(texelFetch(uBelowZ, at, 0).r)) * sc;
        bool surf = par.y >= 0.1;
        float foam = surf ? (par.y >= 0.25 ? 40.0 : 88.0) : 1000.0, q = 1.0 - sqrt(clamp(h / z, 0.0, 1.0));
        vec3 below = texelFetch(uBelow, at, 0).rgb;
        if (deepHere < 63.0) {
            if (floor(deepHere) * 24.0 < crest - foam) { oCol = vec4(mix(below, vec3(1.0), 22.0 / 32.0), 1.0); return; }
            float al = (surf ? 3.0 : 14.0) + (surf ? 27.0 : 16.0) * q * q;
            al += (32.0 - al) * (1.0 - exp(-deepHere / 16.0));
            al = min(al + max(crest - 92.0, 0.0) * 0.5, 32.0);
            int o = deepHere > 3.0 ? int((idx - 128.0) / 16.0) : 0;
            ivec2 to = ivec2(clamp(at.x + o, cCell.x, cCell.x + cCell.z - 1), at.y);
            if (o != 0 && izOf(texelFetch(uBelowZ, to, 0).r) < iz) below = texelFetch(uBelow, to, 0).rgb;
            al /= 32.0;
            c = vec3(mix(below.r, c.r, al + (1.0 - al) * al * 0.5), mix(below.gb, c.gb, al));     // Rot verschwindet zuerst
        }
    }
    oCol = vec4(c, 1.0);
})";

// Edelstein, wie writeSpanGlass: Hintergrund * Faktor + Zugabe, versetzt gelesen
static const char* FS_GLASS = R"(
uniform sampler2D uBelow;
uniform highp sampler2D uBelowZ;
flat in ivec4 vInfo;
flat in mediump vec2 vSun;
flat in highp int vExtra;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
void main() {
    vec3 mul = rgb565(vInfo.x), add = rgb565(vExtra);
    oInfo = vec4(0.0);
    if ((vInfo.w & 8) != 0) { oCol = vec4(add, dot(mul, vec3(0.3333))); return; }      // Rueckseite: mischt sich selbst darunter
    ivec2 at = ivec2(gl_FragCoord.xy), to = ivec2(at.x + int(vSun.x), at.y);
    float below = to.x < cCell.x || to.x >= cCell.x + cCell.z ? 1.0 : texelFetch(uBelowZ, to, 0).r;
    if (below >= gl_FragCoord.z || below == 0.0) to = at;
    oCol = vec4(texelFetch(uBelow, to, 0).rgb * mul + add, 0.0);
})";

// Himmelskuppel mit Sonne oder Mond, wie domeSkyRow und discPixel
static const char* GLSL_SKY = R"(
uniform sampler2D uPano, uPanoOld;
vec4 domeTexel(vec2 p) {
    vec2 uv = vec2(skyU.x + p.x * skyU.y, (p.y - float(skyRange.x)) / float(skyRange.z));
    uv.y = clamp(uv.y, 0.5 / 384.0, 1.0 - 0.5 / 384.0);
    vec4 c = textureLod(uPano, uv, 0.0);
    return domeA.w < 1.0 ? mix(textureLod(uPanoOld, uv, 0.0), c, domeA.w) : c;
}
vec3 skyAt(vec2 p) {                     // ohne Sonne, fuer Spiegelungen
    if (skyRange.w == 0) return skyTop.rgb;
    if (skyRange.w == 2) return domeTexel(p).rgb;
    vec2 uv = vec2(fract(skyU.x + p.x * skyU.y), clamp((p.y - float(skyRange.x)) / float(skyRange.z), 0.001, 0.999));
    return textureLod(uPano, uv, 0.0).rgb;
}
vec3 disc(vec4 c, vec2 d) {
    float d2 = dot(d, d), H = domeB.x, R = domeA.z;
    if (d2 >= H * H) return c.rgb;
    float open = 1.0 - c.a * 0.90, l = sqrt(d2), f = (1.0 - l / H) * (1.0 - l / H);
    float add = clamp(domeB.y * f * (0.20 + 0.80 * f * f), 0.0, 1.0) * (0.30 + 0.70 * open), face = clamp(R - l + 0.5, 0.0, 1.0), dark = 0.0;
    float cover = domeB.z, corona = domeB.w;
    if (cover < 2.0) {
        vec2 e = vec2(d.x - cover * R, d.y + cover * R * 0.35);
        float o = clamp(R * 1.015 - length(e) + 0.5, 0.0, 1.0);
        face *= 1.0 - o;
        if (corona > 0.0) dark = o * min(corona * 2.5, 1.0);
    }
    if (corona > 0.0 && l > R * 0.9 && l < R * 4.0) {
        float q = (l / R - 1.0) / 3.0, ang = atan(d.y, d.x), ray = 0.70 + 0.18 * sin(ang * 7.0 + 0.6) + 0.12 * sin(ang * 17.0 + 2.0);
        add += corona * (1.0 - q) * (1.0 - q) * (1.0 - q) * ray * open;
    }
    vec3 col = corona > 0.05 ? mix(domeC.rgb, vec3(1.0), corona * 0.8) : domeC.rgb, v = c.rgb;
    v += (1.0 - v) * clamp(add * col, 0.0, 1.0);
    v += (vec3(0.02, 0.04, 0.06) - v) * dark * open;
    v += (min(col * 1.05, vec3(1.0)) - v) * face * open;
    return clamp(v, 0.0, 1.0);
}
)";

static const char* FS_SKYDOME = R"(
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
float noise(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5; }
void main() {
    vec2 p = inCell();
    oInfo = vec4(0.0);
    if (skyRange.w < 2) {
        int y = int(p.y);
        oCol = vec4(skyRange.w == 0 || y < skyRange.x ? skyTop.rgb : y >= skyRange.y ? skyGround.rgb : skyAt(p), 1.0);
        return;
    }
    vec4 c = domeTexel(p);
    vec3 v = domeC.w > 0.5 ? disc(c, p - domeA.xy) : c.rgb;
    oCol = vec4(v + noise(gl_FragCoord.xy) / 255.0, 1.0);
})";

// ===== Nachbearbeitung =====

// Umgebungsverdeckung, wie fxAoRows
// Tiefe in halber Aufloesung: Verdeckung und Spiegelung lesen sie oft und weit verstreut, das ginge in voller Groesse langsam
static const char* FS_HALFZ = R"(
uniform highp sampler2D uDepth;
out highp uint oZ;
void main() { oZ = uint(izOf(texelFetch(uDepth, ivec2(gl_FragCoord.xy) * 2, 0).r)); })";

static const char* FS_AO = R"(
uniform highp usampler2D uHalfZ;
out mediump vec4 oCol;
float at(ivec2 p) { return float(texelFetch(uHalfZ, p, 0).r); }
void main() {
    ivec2 h = ivec2(gl_FragCoord.xy), o = cCell.xy / 2, size = (cCell.zw + 1) / 2;
    float zc = at(h);
    oCol = vec4(0.0);
    if (zc < 720.0 || zc > 40000.0) return;
    const int ORDER[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
    int k = ((h.y & 3) << 2) | (h.x & 3);
    float ang = float(ORDER[k]) * 0.09817477, rs = 0.35 + 0.65 * float(ORDER[(k * 7 + 3) & 15]) / 15.0;
    float r = clamp(0.9 * rs / cUp.w * zc / 54000.0, 2.0, 60.0), inv = 1.0 / zc, rel = 27000.0 * inv * inv / (0.9 * rs), occ = 0.0;
    vec2 d = vec2(cos(ang), sin(ang)) * r * 0.5;
    for (int s = 0; s < 2; s++) {
        ivec2 e = ivec2(round(s == 0 ? d : vec2(-d.y, d.x))), q1 = h + e, q2 = h - e, lo = min(q1, q2) - o, hi = max(q1, q2) - o;
        if (lo.x < 0 || lo.y < 0 || hi.x >= size.x || hi.y >= size.y) continue;
        float z1 = at(q1), z2 = at(q2);
        if (z1 == 0.0 || z2 == 0.0) continue;
        float c = (z1 + z2 - 2.0 * zc - 2.0) * rel - 0.10;
        if (c > 0.0 && c < 1.6) occ += c * (1.6 - c);
    }
    float far = 720.0 * inv;
    oCol = vec4(clamp(occ * (1.0 - far * far), 0.0, 1.0));
})";

// Eine Lampe, wie lampAt. Je Lampe ein Rechteck, die Ergebnisse werden zusammengezaehlt.
static const char* VS_LAMP = R"(#version 300 es
layout(location = 0) in highp vec4 aRect;
layout(location = 1) in highp vec4 aPos;
layout(location = 2) in highp vec4 aDir;
layout(location = 3) in highp vec4 aCol;
flat out highp vec4 vPos, vDir, vCol;
void main() {
    gl_Position = vec4(mix(aRect.xy, aRect.zw, vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1))), 0.0, 1.0);
    vPos = aPos; vDir = aDir; vCol = aCol;
})";
static const char* FS_LAMP = R"(
uniform highp sampler2D uDepth;
flat in vec4 vPos, vDir, vCol;
out mediump vec4 oCol;
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy) * 2;
    float iz = izOf(texelFetch(uDepth, p, 0).r);
    if (iz < 1.0) discard;
    vec3 v = cPos.xyz + 54000.0 / iz * rayAt(vec2(p - cCell.xy) + 0.5) - vPos.xyz;
    if (vCol.w > 0.5) v.y *= 2.4;
    float fall = 1.0 - dot(v, v) / (vPos.w * vPos.w), q = fall;
    if (fall <= 0.0) discard;
    if (vDir.w > 0.0) {
        float along = dot(v, vDir.xyz);
        if (along <= 0.05) discard;
        float side = abs(v.x * vDir.z - v.z * vDir.x) - 0.62 - along * 0.10, up = v.y - along * vDir.y, rad = 0.55 + along * vDir.w;
        q = 1.0 - (side * side + up * up * 0.35) / (rad * rad);
        if (q <= 0.0) discard;
        q *= (2.0 - q) * min(along / 1.5, 1.0);
    }
    oCol = vec4(vCol.rgb * (q * fall) * 0.8, 0.0);
})";

// Verdeckung, Tageslicht, Lampen und Dunst: fxAoApplyRows und atmoRows in einem
static const char* FS_RESOLVE = R"(
uniform sampler2D uScene, uAo, uLamp;
uniform mediump sampler2D uInfo;
uniform highp sampler2D uDepth;
uniform int uUse;                        // 1 Verdeckung, 2 Tageslicht
out mediump vec4 oCol;
#ifdef HAS_LIGHT
LIGHT_CODE
#endif
float noise(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5; }
void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec3 c = texelFetch(uScene, at, 0).rgb;
    float iz = izOf(texelFetch(uDepth, at, 0).r);
    if (iz < 1.0) { oCol = vec4(c, 1.0); return; }
    vec2 p = inCell();
    if ((uUse & 1) != 0) {
        vec2 px = cSize.xy * 2.0, lo = (vec2(cCell.xy) + 1.0) * cSize.xy, hi = (vec2(cCell.xy + cCell.zw) - 1.0) * cSize.xy, uv = floor(gl_FragCoord.xy * 0.5 + 0.25) * px;     // Mitte von 4 x 4 Stellen, so mittelt sich das Muster heraus
        float ao = 0.0;
        for (int i = 0; i < 4; i++) ao += textureLod(uAo, clamp(uv + vec2(float(i & 1) * 2.0 - 1.0, float(i >> 1) * 2.0 - 1.0) * px, lo, hi), 0.0).r;
        ao *= 0.25 * 255.0;
        if (ao >= 6.0) c = mix(c, vec3(0.033), ao * 3.0 / 64.0 / 32.0);
    }
    vec3 day = (uUse & 2) != 0 ? dayLight.rgb : vec3(1.0);
    float z = 54000.0 / iz, a = 1.0;
#ifdef HAS_LIGHT
    vec4 lit = gfxLit(c, day, int(texelFetch(uInfo, at, 0).a * 255.0 + 0.5) & 127, p, z);
    c = lit.rgb; a = lit.a;
#else
    if (dayLight.w > 0.5 && (uUse & 2) != 0) {
        vec3 l = textureLod(uLamp, gl_FragCoord.xy * cSize.xy, 0.0).rgb * 1.25;
        c = c * max(day, min(day + l, vec3(1.25))) + l * 0.01;
    } else if (day != vec3(1.0) && int(texelFetch(uInfo, at, 0).a * 255.0 + 0.5) != 126) c *= day;      // 126: leuchtet selbst, siehe FS_KART
#endif
    if ((uUse & 2) != 0) {
        float h = z <= hazeP.x ? 0.0 : hazeP.z * (1.0 - exp(-(z - hazeP.x) / hazeP.y));
        vec2 v = normalize(rayAt(p).xz);
        float toSun = exp(-(1.0 - dot(v, vec2(sin(haze.w), cos(haze.w)))) * 2.6) * 0.8;
        c = mix(c, mix(haze.rgb, glow.rgb, toSun), h);
    }
    oCol = vec4(c + noise(gl_FragCoord.xy) / 255.0, a);
})";

// Spiegelung im nassen Boden, wie fxReflectRows. Gesucht wird nur an jedem zweiten Bildpunkt je Richtung (das Teuerste am ganzen Bild),
// FS_REFLECT_MIX legt das Ergebnis in voller Schaerfe darueber. Ergebnis: Farbe * Gewicht, Gewicht (halb = nur Himmel).
static const char* FS_REFLECT = R"(
uniform sampler2D uSoft;                 // verkleinertes Bild
uniform mediump sampler2D uInfo;
uniform highp usampler2D uHalfZ;
out mediump vec4 oCol;
float at(vec2 p) { return float(texelFetch(uHalfZ, (ivec2(p) + cCell.xy) / 2, 0).r); }
void main() {
    oCol = vec4(0.0);
    ivec2 px = ivec2(gl_FragCoord.xy) * 2;
    vec4 g = texelFetch(uInfo, px, 0);
    float smoothness = floor(g.r * 31.0 + 0.5);
    if (smoothness < 1.0) return;
    vec2 p = vec2(px - cCell.xy) + 0.5;
    float f = 1.0 / cUp.w, Y = (cRight.w - p.y) * cUp.w, dy = cFwd.y + Y * cUp.y;
    if (dy > -0.004) return;
    float kf = 1.0 - 2.0 * dy * cFwd.y;
    if (kf < 0.05) return;
    float one = 1.0 + dy / sqrt(1.0 + Y * Y), fres = sunCol.w + 0.80 * one * one * one;
    if (smoothness * fres < 1.2) return;
    bool hitsOnly = g.a > 0.5;
    vec2 tilt = floor((g.gb - 0.5) * 32.0 + 0.5) * (32.0 - smoothness) * f * 0.00042;
    vec2 v = vec2(cPos.w + (p.x - cPos.w) / kf, cRight.w - f * (Y - 2.0 * dy * cUp.y) / kf) + tilt;
    float iz = float(texelFetch(uHalfZ, px / 2, 0).r), hit = -1.0, prev = 0.0;
    vec2 d = v - p, size = vec2(cCell.zw);
    const float T[15] = float[15](0.0, 0.012, 0.03, 0.055, 0.085, 0.12, 0.165, 0.22, 0.285, 0.36, 0.445, 0.54, 0.65, 0.78, 0.92);
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * 0.5;
    bool left = false;
    for (int s = 1; s < 15; s++) {
        float t = T[s] - (T[s] - T[s - 1]) * jit;
        vec2 q = p + d * t;
        if (q.x < 0.0 || q.y < 0.0 || q.x >= size.x || q.y >= size.y) { left = true; break; }
        float ray = iz * (1.0 - t), z = at(q);
        if (z > ray * 1.004 + 2.0 && z < ray * 1.45 + 6.0) { hit = t; break; }
        prev = t;
    }
    if (hit > 0.0) for (int r = 0; r < 3; r++) {
        float t = (prev + hit) * 0.5;
        if (at(p + d * t) > iz * (1.0 - t) * 1.004 + 2.0) hit = t; else prev = t;
    }
    if (hit < 0.0 && hitsOnly) return;                     // Wasser kennt den Himmel schon
    vec3 c;
    if (hit < 0.0 && skyRange.w != 0) c = skyAt(v);
    else {
        float t = hit > 0.0 ? hit : (left && d.y < 0.0 ? clamp(-p.y / d.y, 0.0, 0.99) : 0.99);
        vec2 q = clamp(p + d * t, vec2(2.0), size - 2.0);
        c = textureLod(uSoft, (q + vec2(cCell.xy)) * cSize.xy, smoothness < 22.0 || hit < 0.0 ? 1.0 : 0.0).rgb;
    }
    oCol = vec4(c, hit < 0.0 ? 0.5 : 1.0);
    oCol.rgb *= oCol.a;
})";

static const char* FS_REFLECT_MIX = R"(
uniform sampler2D uHalf;
uniform mediump sampler2D uInfo;
out mediump vec4 oCol;
void main() {
    vec4 g = texelFetch(uInfo, ivec2(gl_FragCoord.xy), 0);
    float smoothness = floor(g.r * 31.0 + 0.5);
    if (smoothness < 1.0) discard;
    vec4 m = textureLod(uHalf, gl_FragCoord.xy * cSize.xy, 0.0);
    if (m.a < 0.02) discard;
    vec2 p = inCell();
    float f = 1.0 / cUp.w, Y = (cRight.w - p.y) * cUp.w, dy = cFwd.y + Y * cUp.y, kf = max(1.0 - 2.0 * dy * cFwd.y, 0.05);
    float one = 1.0 + dy / sqrt(1.0 + Y * Y), fres = sunCol.w + 0.80 * one * one * one;
    if (smoothness * fres < 1.2) discard;
    vec3 c = m.rgb / m.a;
    float a = min(smoothness * fres * 1.03, 30.0) / 32.0;
    if (g.a > 0.5) a *= min(m.a, 1.0);                      // Wasser kennt den Himmel schon, hier zaehlen nur Treffer
    else if (sunAt.z > 0.0 && m.a < 0.75) {
        vec2 tilt = floor((g.gb - 0.5) * 32.0 + 0.5) * (32.0 - smoothness) * f * 0.00042;
        vec2 v = vec2(cPos.w + (p.x - cPos.w) / kf, cRight.w - f * (Y - 2.0 * dy * cUp.y) / kf) + tilt;
        float w = f * (0.10 + 0.012 * (32.0 - smoothness)), e = 1.0 - dot((v - sunAt.xy) / vec2(w, w * 2.2), (v - sunAt.xy) / vec2(w, w * 2.2));
        if (e > 0.0) {                                      // erst Spiegelbild, dann Sonne darueber: zusammen ein Mischwert
            float b = min(e * e * smoothness * 0.62 * sunAt.z / 32.0, 1.0), all = 1.0 - (1.0 - a) * (1.0 - b);
            c = (c * a * (1.0 - b) + sunCol.rgb * b) / max(all, 0.001);
            a = all;
        }
    }
    oCol = vec4(c, a);
})";

static const char* FS_COPY = R"(#version 300 es
precision highp float;
uniform mediump sampler2D uImage;
uniform vec2 uPx;
out mediump vec4 oCol;
void main() { oCol = textureLod(uImage, gl_FragCoord.xy * uPx, 0.0); })";

// ===== Zustand =====

struct ViewBlock {                           // Abbild von "View" oben (std140)
    float cPos[4], cRight[4], cUp[4], cFwd[4];
    int32_t cCell[4];
    float cSize[4], surfP[SLOTS][4], cloudP[4];
    float liqOff[SLOTS][4], liqDeep[SLOTS][4], liqLight[SLOTS][4], liqPar[SLOTS][4], swellPh[SLOTS][4], swellG[SLOTS][4], skyRow[16][4];
    float sunWater[4], dayLight[4], haze[4], glow[4], hazeP[4], sunAt[4], sunCol[4], domeA[4], domeB[4], domeC[4], domeD[4];
    int32_t skyRange[4];
    float skyU[4], skyTop[4], skyGround[4];
};

static bool   s_lookReady = false, s_lookTried = false;
static GLuint s_halfZ = 0, s_halfZFbo = 0, s_pHalfZ;
static GLuint s_pSurface, s_pLiquid, s_pGlass, s_pSky, s_pAo, s_pLamp, s_pResolve, s_pResolveLit, s_pReflect, s_pReflectMix, s_pCopy;
static GLint  s_uSurfaceView, s_uLiquidView, s_uGlassView, s_uResolveUse, s_uResolveLitUse, s_uCopyPx;
static GLuint s_viewUbo[RING * MAX_CELLS];
static GLuint s_surfTex, s_slopeTex, s_macroTex, s_poolTex, s_rippleTex, s_cloudTex, s_coatTex, s_liqSlopeTex, s_webTex, s_domeTex[3];
static uint32_t s_surfHave[SLOTS] = {}, s_domeGen[3] = {};
static int    s_domeRows[3] = {};
static bool   s_mapsSent = false, s_cloudSent = false;
static GLuint s_lampVao, s_lampVbo;
// Bildziele in voller und halber Groesse
static GLuint s_sceneFbo, s_sceneTex, s_infoTex, s_copyFbo, s_copyTex, s_copyZ, s_aoFbo, s_aoTex, s_lampFbo, s_lampTex, s_softFbo[2], s_softTex, s_plainFbo;
static int    s_lookW = 0, s_lookH = 0;

static Look   s_look;                        // gilt fuer das laufende Fenster
static Camera s_cam;
static bool   s_lookOn = false, s_mirrorDue = false;

static GLuint lookProgram(const char* vs, const std::string& body) { return program(vs, (std::string(GLSL_HEAD) + body).c_str()); }

static void units(GLuint p, std::initializer_list<std::pair<const char*, int>> list) {
    glUseProgram(p);
    for (const auto& u : list) glUniform1i(glGetUniformLocation(p, u.first), u.second);
    const GLuint b = glGetUniformBlockIndex(p, "View");
    if (b != GL_INVALID_INDEX) glUniformBlockBinding(p, b, 0);
}

static void texMode(GLenum kind, GLenum min, GLenum mag, GLenum wrap) {
    glTexParameteri(kind, GL_TEXTURE_MIN_FILTER, (GLint)min); glTexParameteri(kind, GL_TEXTURE_MAG_FILTER, (GLint)mag);
    glTexParameteri(kind, GL_TEXTURE_WRAP_S, (GLint)wrap);    glTexParameteri(kind, GL_TEXTURE_WRAP_T, (GLint)wrap);
}
static GLuint map2D(GLenum fmt, int levels, int w, int h) {
    GLuint t;
    glGenTextures(1, &t);
    glBindTexture(GL_TEXTURE_2D, t);
    glTexStorage2D(GL_TEXTURE_2D, levels, fmt, w, h);
    texMode(GL_TEXTURE_2D, levels > 1 ? GL_LINEAR_MIPMAP_LINEAR : GL_LINEAR, GL_LINEAR, GL_REPEAT);
    return t;
}

static bool setupLook() {
    if (s_lookTried) return s_lookReady;
    s_lookTried = true;
    const std::string sky = GLSL_SKY;
    std::string resolve = FS_RESOLVE;
    const size_t mark = resolve.find("LIGHT_CODE");
    std::string plain = resolve, lit = resolve;
    plain.replace(mark, 10, "");
    s_pSurface = lookProgram(VS_LOOK, FS_SURFACE);
    s_pLiquid  = lookProgram(VS_LOOK, FS_LIQUID);
    s_pGlass   = lookProgram(VS_LOOK, FS_GLASS);
    s_pSky     = lookProgram(VS_FULL, sky + FS_SKYDOME);
    s_pHalfZ   = lookProgram(VS_FULL, FS_HALFZ);
    s_pAo      = lookProgram(VS_FULL, FS_AO);
    s_pLamp    = lookProgram(VS_LAMP, FS_LAMP);
    s_pResolve = lookProgram(VS_FULL, plain);
    s_pReflect = lookProgram(VS_FULL, sky + FS_REFLECT);
    s_pReflectMix = lookProgram(VS_FULL, FS_REFLECT_MIX);
    s_pCopy    = program(VS_FULL, FS_COPY);
    if (!s_pSurface || !s_pLiquid || !s_pGlass || !s_pSky || !s_pHalfZ || !s_pAo || !s_pLamp || !s_pResolve || !s_pReflect || !s_pReflectMix || !s_pCopy) return false;
#ifdef R3D_GPU_LIGHT
    lit.replace(mark, 10, LIGHT_GLSL);
    s_pResolveLit = lookProgram(VS_FULL, "#define HAS_LIGHT\n" + lit);
    if (s_pResolveLit) lightLinked(s_pResolveLit);
#endif
    units(s_pSurface, { { "uSurf", 0 }, { "uSlope", 1 }, { "uMacro", 2 }, { "uPool", 3 }, { "uRipple", 4 }, { "uCloud", 9 } });
    units(s_pLiquid,  { { "uSlopes", 0 }, { "uWeb", 1 }, { "uBelow", 2 }, { "uBelowZ", 3 } });
    units(s_pGlass,   { { "uBelow", 2 }, { "uBelowZ", 3 } });
    units(s_pSky,     { { "uPano", 0 }, { "uPanoOld", 1 } });
    units(s_pHalfZ,   { { "uDepth", 0 } });
    units(s_pAo,      { { "uHalfZ", 0 } });
    units(s_pLamp,    { { "uDepth", 0 } });
    for (GLuint p : { s_pResolve, s_pResolveLit }) if (p) units(p, { { "uScene", 0 }, { "uAo", 1 }, { "uLamp", 2 }, { "uDepth", 3 }, { "uInfo", 4 } });
    units(s_pReflect, { { "uPano", 0 }, { "uPanoOld", 1 }, { "uSoft", 2 }, { "uHalfZ", 3 }, { "uInfo", 4 } });
    units(s_pReflectMix, { { "uHalf", 0 }, { "uInfo", 4 } });
    s_uSurfaceView = glGetUniformLocation(s_pSurface, "uView");
    s_uLiquidView  = glGetUniformLocation(s_pLiquid, "uView");
    s_uGlassView   = glGetUniformLocation(s_pGlass, "uView");
    s_uResolveUse  = glGetUniformLocation(s_pResolve, "uUse");
    s_uResolveLitUse = s_pResolveLit ? glGetUniformLocation(s_pResolveLit, "uUse") : -1;
    s_uCopyPx      = glGetUniformLocation(s_pCopy, "uPx");
    glGenBuffers(RING * MAX_CELLS, s_viewUbo);
    glGenFramebuffers(1, &s_plainFbo);
    glGenVertexArrays(1, &s_lampVao);
    glGenBuffers(1, &s_lampVbo);
    glBindVertexArray(s_lampVao);
    glBindBuffer(GL_ARRAY_BUFFER, s_lampVbo);
    for (int a = 0; a < 4; a++) {
        glVertexAttribPointer((GLuint)a, 4, GL_FLOAT, GL_FALSE, 64, (const void*)(size_t)(a * 16));
        glVertexAttribDivisor((GLuint)a, 1);
        glEnableVertexAttribArray((GLuint)a);
    }
    return s_lookReady = glGetError() == GL_NO_ERROR;
}

static GLuint newFbo(std::initializer_list<GLuint> cols, GLuint depthTex) {
    GLuint f;
    glGenFramebuffers(1, &f);
    glBindFramebuffer(GL_FRAMEBUFFER, f);
    GLenum bufs[2]; int n = 0;
    for (GLuint c : cols) {
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0 + (GLenum)n, GL_TEXTURE_2D, c, 0);
        bufs[n] = GL_COLOR_ATTACHMENT0 + (GLenum)n; n++;
    }
    if (depthTex) glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, depthTex, 0);
    glDrawBuffers(n, bufs);
    return f;
}

static bool ensureLookTargets() {
    if (s_lookW == s_w && s_lookH == s_h) return true;
    if (s_lookW) {
        const GLuint f[] = { s_sceneFbo, s_copyFbo, s_aoFbo, s_lampFbo, s_softFbo[0], s_softFbo[1], s_halfZFbo }, t[] = { s_sceneTex, s_infoTex, s_copyTex, s_copyZ, s_aoTex, s_lampTex, s_softTex, s_halfZ };
        glDeleteFramebuffers(7, f);
        glDeleteTextures(8, t);
    }
    const int hw = (s_w + 1) / 2, hh = (s_h + 1) / 2;
    s_sceneTex = target2D(GL_RGBA8, s_w, s_h);
    s_infoTex  = target2D(GL_RGBA8, s_w, s_h);
    s_copyTex  = target2D(GL_RGBA8, s_w, s_h);
    s_copyZ    = target2D(GL_DEPTH_COMPONENT24, s_w, s_h);
    s_aoTex    = target2D(GL_R8, hw, hh);
    texMode(GL_TEXTURE_2D, GL_LINEAR, GL_LINEAR, GL_CLAMP_TO_EDGE);
    s_lampTex  = target2D(GL_RGBA8, hw, hh);
    texMode(GL_TEXTURE_2D, GL_LINEAR, GL_LINEAR, GL_CLAMP_TO_EDGE);
    glGenTextures(1, &s_softTex);
    glBindTexture(GL_TEXTURE_2D, s_softTex);
    glTexStorage2D(GL_TEXTURE_2D, 2, GL_RGBA8, hw, hh);
    texMode(GL_TEXTURE_2D, GL_LINEAR_MIPMAP_NEAREST, GL_LINEAR, GL_CLAMP_TO_EDGE);
    s_sceneFbo = newFbo({ s_sceneTex, s_infoTex }, s_depthTex);
    s_copyFbo  = newFbo({ s_copyTex }, s_copyZ);
    s_aoFbo    = newFbo({ s_aoTex }, 0);
    s_lampFbo  = newFbo({ s_lampTex }, 0);
    s_halfZ    = target2D(GL_R16UI, hw, hh);
    s_halfZFbo = newFbo({ s_halfZ }, 0);
    for (int i = 0; i < 2; i++) {
        glGenFramebuffers(1, &s_softFbo[i]);
        glBindFramebuffer(GL_FRAMEBUFFER, s_softFbo[i]);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, s_softTex, i);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, s_plainFbo);          // Bildziel ohne Tiefe: dann darf man die Tiefe lesen
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, s_colorTex, 0);
    s_lookW = s_w; s_lookH = s_h;
    return glGetError() == GL_NO_ERROR;
}

static void bindTex(int unit, GLenum kind, GLuint t) { glActiveTexture(GL_TEXTURE0 + (GLenum)unit); glBindTexture(kind, t); }

// Karten und Belaege, die sich geaendert haben, hochladen
static void uploadLook(const Look& L) {
    glActiveTexture(GL_TEXTURE0);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    static std::vector<uint8_t> buf;
    if (L.macro && L.pool && !s_mapsSent) {
        s_mapsSent = true;
        for (int i = 0; i < 2; i++) {
            (i ? s_poolTex : s_macroTex) = map2D(GL_R8, 8, 128, 128);
            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 128, 128, GL_RED, GL_UNSIGNED_BYTE, i ? L.pool : L.macro);
            glGenerateMipmap(GL_TEXTURE_2D);
        }
    }
    if (L.cloud && !s_cloudSent) {
        s_cloudSent = true;
        s_cloudTex = map2D(GL_R8, 1, 128, 128);
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 128, 128, GL_RED, GL_UNSIGNED_BYTE, L.cloud);
    }
    if (L.ripple) {
        if (!s_rippleTex) { s_rippleTex = map2D(GL_RG8_SNORM, 1, 64, 64); texMode(GL_TEXTURE_2D, GL_NEAREST, GL_NEAREST, GL_REPEAT); }
        glBindTexture(GL_TEXTURE_2D, s_rippleTex);
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 64, 64, GL_RG, GL_BYTE, L.ripple);
    }
    if (L.coat) {
        if (!s_coatTex) { s_coatTex = map2D(GL_RGBA8, 4, 64, 64); texMode(GL_TEXTURE_2D, GL_LINEAR_MIPMAP_LINEAR, GL_LINEAR, GL_CLAMP_TO_EDGE); }
        buf.resize(64 * 64 * 4);
        uint32_t* px = (uint32_t*)buf.data();
        for (int i = 0; i < 64 * 64; i++) {                 // (x * 1053) >> 7 und so weiter: dasselbe wie x * 255 / 31, 63 und 32
            const uint32_t c = L.coat[i];
            px[i] = (((c >> 11) & 31) * 1053u >> 7) | (((c >> 5) & 63) * 4145u >> 10) << 8 | ((c & 31) * 1053u >> 7) << 16 | ((c >> 16) * 510u >> 6) << 24;
        }
        glBindTexture(GL_TEXTURE_2D, s_coatTex);
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 64, 64, GL_RGBA, GL_UNSIGNED_BYTE, buf.data());
        for (int m = 1, h = 32; m < 4; m++, h >>= 1) {       // verwaschene Stufen fuer Gummi, Leder und rauhes Metall (GpuKartLook.h)
            for (int y = 0; y < h; y++) for (int x = 0; x < h; x++) {
                const uint32_t *r0 = px + (size_t)(y * 2) * (h * 2) + x * 2, *r1 = r0 + h * 2;
                uint32_t lo = 0, hi = 0;                     // zwei Kanaele auf einmal
                for (const uint32_t c : { r0[0], r0[1], r1[0], r1[1] }) { lo += c & 0xFF00FFu; hi += (c >> 8) & 0xFF00FFu; }
                px[y * h + x] = ((lo >> 2) & 0xFF00FFu) | (((hi >> 2) & 0xFF00FFu) << 8);
            }
            glTexSubImage2D(GL_TEXTURE_2D, m, 0, 0, h, h, GL_RGBA, GL_UNSIGNED_BYTE, px);
        }
    }
    if (L.liquids && L.slopeX && !s_liqSlopeTex) {
        buf.resize(256 * 256 * 2);
        for (int i = 0; i < 256 * 256; i++) { buf[i * 2] = (uint8_t)L.slopeX[i]; buf[i * 2 + 1] = (uint8_t)L.slopeZ[i]; }
        s_liqSlopeTex = map2D(GL_RG8_SNORM, 9, 256, 256);
        for (int m = 0, n = 256; m < 9; m++, n >>= 1) {     // mit Vorzeichen kann die Grafikeinheit die Stufen nicht selbst rechnen
            glTexSubImage2D(GL_TEXTURE_2D, m, 0, 0, n, n, GL_RG, GL_BYTE, buf.data());
            const int h = n >> 1;
            const int8_t* s = (const int8_t*)buf.data();
            for (int y = 0; y < h; y++) for (int x = 0; x < h; x++) for (int k = 0; k < 2; k++)
                buf[(y * h + x) * 2 + k] = (uint8_t)(int8_t)((s[(y * 2 * n + x * 2) * 2 + k] + s[(y * 2 * n + x * 2 + 1) * 2 + k] + s[((y * 2 + 1) * n + x * 2) * 2 + k] + s[((y * 2 + 1) * n + x * 2 + 1) * 2 + k]) / 4);
        }
        s_webTex = map2D(GL_R8, 9, 256, 256);
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 256, 256, GL_RED, GL_UNSIGNED_BYTE, L.web);
        glGenerateMipmap(GL_TEXTURE_2D);
    }
    for (int i = 0; i < SLOTS; i++) {
        if (!L.surf[i] || s_surfHave[i] == L.surfRev[i]) continue;
        if (!s_surfTex) {
            for (GLuint* t : { &s_surfTex, &s_slopeTex }) {
                glGenTextures(1, t);
                glBindTexture(GL_TEXTURE_2D_ARRAY, *t);
                glTexStorage3D(GL_TEXTURE_2D_ARRAY, 5, t == &s_surfTex ? GL_RGB565 : GL_RG8_SNORM, 256, 256, SLOTS);
                texMode(GL_TEXTURE_2D_ARRAY, GL_LINEAR_MIPMAP_LINEAR, GL_LINEAR, GL_REPEAT);
            }
            GLfloat most = 1.0f;                            // schraeg gesehene Strassen bleiben damit scharf
            const char* ext = (const char*)glGetString(GL_EXTENSIONS);
            if (ext && strstr(ext, "GL_EXT_texture_filter_anisotropic")) glGetFloatv(GL_MAX_TEXTURE_MAX_ANISOTROPY_EXT, &most);
            if (most > 1.0f) for (GLuint t : { s_surfTex, s_slopeTex }) { glBindTexture(GL_TEXTURE_2D_ARRAY, t); glTexParameterf(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MAX_ANISOTROPY_EXT, most < 4.0f ? most : 4.0f); }
        }
        static std::vector<uint16_t> col, slope;
        col.resize(256 * 256); slope.resize(256 * 256);
        const uint32_t* s = L.surf[i];
        glPixelStorei(GL_UNPACK_ALIGNMENT, 2);
        for (int m = 0, n = 256; m < 5; m++, n >>= 1) {
            for (int k = 0; k < n * n; k++) { col[k] = (uint16_t)s[k]; slope[k] = (uint16_t)(s[k] >> 16); }
            glBindTexture(GL_TEXTURE_2D_ARRAY, s_surfTex);
            glTexSubImage3D(GL_TEXTURE_2D_ARRAY, m, 0, 0, i, n, n, 1, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, col.data());
            glBindTexture(GL_TEXTURE_2D_ARRAY, s_slopeTex);
            glTexSubImage3D(GL_TEXTURE_2D_ARRAY, m, 0, 0, i, n, n, 1, GL_RG, GL_BYTE, slope.data());
            s += n * n;
        }
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        s_surfHave[i] = L.surfRev[i];
    }
    if (const DomeIn* D = L.dome) {
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
        for (int i = 0; i < 3; i++) {
            if (!s_domeTex[i]) { s_domeTex[i] = map2D(GL_RGBA8, 1, D->w, D->h); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE); }
            if (s_domeGen[i] != D->gen[i]) { s_domeGen[i] = D->gen[i]; s_domeRows[i] = 0; }
            if (D->rows[i] <= s_domeRows[i]) continue;
            glBindTexture(GL_TEXTURE_2D, s_domeTex[i]);
            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, s_domeRows[i], D->w, D->rows[i] - s_domeRows[i], GL_RGBA, GL_UNSIGNED_BYTE, D->px[i] + (size_t)s_domeRows[i] * D->w);
            s_domeRows[i] = D->rows[i];
        }
    }
}

static void put3(float* d, const float* s, float w) { d[0] = s[0]; d[1] = s[1]; d[2] = s[2]; d[3] = w; }
static void put565(float* d, uint16_t c) { d[0] = (float)(c >> 11) / 31.0f; d[1] = (float)((c >> 5) & 63) / 63.0f; d[2] = (float)(c & 31) / 31.0f; d[3] = 1.0f; }

static void fillView(const Frame& f, const Look& L, GLuint pano) {
    static ViewBlock V;
    memset(&V, 0, sizeof(V));
    const Camera& C = f.cam;
    put3(V.cPos, C.pos, C.halfW); put3(V.cRight, C.right, C.halfH); put3(V.cUp, C.up, 1.0f / C.fov); put3(V.cFwd, C.fwd, C.time);
    V.cCell[0] = s_cell.x; V.cCell[1] = s_cell.y; V.cCell[2] = s_cell.w; V.cCell[3] = s_cell.h;
    V.cSize[0] = 1.0f / (float)s_w; V.cSize[1] = 1.0f / (float)s_h; V.cSize[2] = C.pitch; V.cSize[3] = C.yaw;
    memcpy(V.surfP, L.surfP, sizeof(V.surfP));
    memcpy(V.cloudP, L.cloudP, sizeof(V.cloudP));
    memcpy(V.liqOff, L.liqOff, sizeof(V.liqOff)); memcpy(V.liqDeep, L.liqDeep, sizeof(V.liqDeep)); memcpy(V.liqLight, L.liqLight, sizeof(V.liqLight));
    memcpy(V.liqPar, L.liqPar, sizeof(V.liqPar)); memcpy(V.swellPh, L.swellPh, sizeof(V.swellPh)); memcpy(V.swellG, L.swellG, sizeof(V.swellG));
    memcpy(V.skyRow, L.sky, sizeof(V.skyRow));
    V.sunWater[0] = L.sunWater[0]; V.sunWater[1] = L.sunWater[1];
    put3(V.dayLight, L.light, L.lampCnt > 0 ? 1.0f : 0.0f);
    put3(V.haze, L.haze, L.discAz); put3(V.glow, L.glow, 0.0f); put3(V.hazeP, L.hazeP, 0.0f);
    memcpy(V.sunAt, L.sun, sizeof(V.sunAt)); put3(V.sunCol, L.sunCol, L.wetMin);
    V.skyRange[0] = f.panoTopY; V.skyRange[1] = f.panoBotY; V.skyRange[2] = f.panoH > 0 ? f.panoH : 1; V.skyRange[3] = L.dome ? 2 : pano ? 1 : 0;
    const float pw = L.dome ? (float)L.dome->w : f.pano ? (float)f.pano->w : 1.0f;
    V.skyU[0] = (float)f.uStart16 / 65536.0f / pw; V.skyU[1] = (float)f.uDu16 / 65536.0f / pw;
    put565(V.skyTop, pano || L.dome ? f.skyTopCol : f.bgCol); put565(V.skyGround, f.skyGroundCol);
    if (const DomeIn* D = L.dome) {
        V.domeA[0] = D->dx; V.domeA[1] = D->dy; V.domeA[2] = D->dr; V.domeA[3] = D->mixNew;
        V.domeB[0] = D->halo; V.domeB[1] = D->haloPower; V.domeB[2] = D->cover; V.domeB[3] = D->corona;
        put3(V.domeC, D->discCol, D->disc ? 1.0f : 0.0f);
    }
    const GLuint b = s_viewUbo[(int)(s_frameNo % RING) * MAX_CELLS + s_cellNo];
    glBindBuffer(GL_UNIFORM_BUFFER, b);
    glBufferData(GL_UNIFORM_BUFFER, sizeof(V), &V, GL_STREAM_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, 0, b);
}

// Was hinter Wasser und Edelsteinen steht, festhalten: Farbe und Tiefe der Zeilen y0 bis y1 dieses Fensters. Gelesen wird nur in
// der eigenen Zeile, mehr muss also nicht mit.
static void copyBelow(GLuint from, int y0, int y1) {
    glBindFramebuffer(GL_READ_FRAMEBUFFER, from);
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, s_copyFbo);
    glReadBuffer(GL_COLOR_ATTACHMENT0);
    const int x1 = s_cell.x + s_cell.w;
    y0 += s_cell.y; y1 += s_cell.y;
    glBlitFramebuffer(s_cell.x, y0, x1, y1, s_cell.x, y0, x1, y1, GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT, GL_NEAREST);
    glBindFramebuffer(GL_FRAMEBUFFER, from);
    bindTex(2, GL_TEXTURE_2D, s_copyTex);
    bindTex(3, GL_TEXTURE_2D, s_copyZ);
}

// Was in diesem Bildziel steht, wird gleich ganz uebermalt: Die Grafikeinheit muss es nicht erst aus dem Speicher holen
// own: gehoert nur dem Fenster, das gerade gemalt wird. Das gemeinsame Bildziel nicht, dort stehen auch die anderen.
static void forget(int colors, bool depth, bool own = false) {
    if ((!own && (s_cell.w != s_w || s_cell.h != s_h)) || SKIP(4)) return;
    GLenum a[3]; int n = 0;
    for (int i = 0; i < colors; i++) a[n++] = GL_COLOR_ATTACHMENT0 + (GLenum)i;
    if (depth) a[n++] = GL_DEPTH_ATTACHMENT;
    glInvalidateFramebuffer(GL_FRAMEBUFFER, n, a);
}

static void halfCell(bool quarter = false) {
    const int d = quarter ? 4 : 2, x = s_cell.x / d, y = s_cell.y / d, x1 = (s_cell.x + s_cell.w + d - 1) / d, y1 = (s_cell.y + s_cell.h + d - 1) / d;
    glViewport(0, 0, quarter ? std::max(1, (s_w + 1) / 2 / 2) : (s_w + 1) / 2, quarter ? std::max(1, (s_h + 1) / 2 / 2) : (s_h + 1) / 2);
    glScissor(x, y, x1 - x, y1 - y);
}
static void fullCell() { glViewport(0, 0, s_w, s_h); glScissor(s_cell.x, s_cell.y, s_cell.w, s_cell.h); }

static void drawLamps(const Look& L) {
    glBindFramebuffer(GL_FRAMEBUFFER, s_lampFbo);
    halfCell();
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    static float q[LAMPS][16];
    const float sx = 2.0f / (float)s_w, sy = 2.0f / (float)s_h;
    for (int i = 0; i < L.lampCnt; i++) {
        const LampIn& l = L.lamps[i];
        float* d = q[i];
        d[0] = (float)(s_cell.x + l.x0) * sx - 1.0f; d[1] = (float)(s_cell.y + l.y0) * sy - 1.0f;
        d[2] = (float)(s_cell.x + l.x1) * sx - 1.0f; d[3] = (float)(s_cell.y + l.y1) * sy - 1.0f;
        put3(d + 4, l.p, l.range); put3(d + 8, l.d, l.spread); put3(d + 12, l.col, l.tail);
    }
    glBindVertexArray(s_lampVao);
    glBindBuffer(GL_ARRAY_BUFFER, s_lampVbo);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(L.lampCnt * 64), q, GL_STREAM_DRAW);
    glUseProgram(s_pLamp);
    bindTex(0, GL_TEXTURE_2D, s_depthTex);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, L.lampCnt);
    glDisable(GL_BLEND);
    glBindVertexArray(s_emptyVao);
}

// Aus der gemalten Szene das beleuchtete Bild machen
static void resolveLook(const Look& L, bool lit) {
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_BLEND);
    glBindVertexArray(s_emptyVao);
    const bool ao = (L.fx & 2) != 0 && !SKIP(2);
    if (L.fx & 6) {
        glBindFramebuffer(GL_FRAMEBUFFER, s_halfZFbo);
        forget(1, false, true);
        halfCell();
        glUseProgram(s_pHalfZ);
        bindTex(0, GL_TEXTURE_2D, s_depthTex);
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }
    if (ao) {
        glBindFramebuffer(GL_FRAMEBUFFER, s_aoFbo);
        forget(1, false, true);
        halfCell();
        glUseProgram(s_pAo);
        bindTex(0, GL_TEXTURE_2D, s_halfZ);
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }
    if (L.lampCnt > 0 && !lit) drawLamps(L);
    glBindFramebuffer(GL_FRAMEBUFFER, s_plainFbo);
    forget(1, false, s_clearDue);
    fullCell();
    if (s_clearDue && (s_cell.w != s_w || s_cell.h != s_h)) {
        glDisable(GL_SCISSOR_TEST);
        glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
        glEnable(GL_SCISSOR_TEST);
    }
    s_clearDue = false;
    glUseProgram(lit ? s_pResolveLit : s_pResolve);
    glUniform1i(lit ? s_uResolveLitUse : s_uResolveUse, (ao ? 1 : 0) | (L.atmo && !SKIP(8) ? 2 : 0));
    bindTex(1, GL_TEXTURE_2D, s_aoTex);
    bindTex(2, GL_TEXTURE_2D, s_lampTex);
    bindTex(3, GL_TEXTURE_2D, s_depthTex);
    bindTex(4, GL_TEXTURE_2D, s_infoTex);
    bindTex(0, GL_TEXTURE_2D, s_sceneTex);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glActiveTexture(GL_TEXTURE0);
}

// Spiegelungen: das beleuchtete Bild verkleinern und nass daruebermischen
static void mirrorLook(GLuint pano) {
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_BLEND);
    glBindVertexArray(s_emptyVao);
    glActiveTexture(GL_TEXTURE0);
    glUseProgram(s_pCopy);
    for (int i = 0; i < 2; i++) {
        glBindFramebuffer(GL_FRAMEBUFFER, s_softFbo[i]);
        forget(1, false, true);
        halfCell(i == 1);
        const GLuint from = i ? s_softTex : s_colorTex;
        glBindTexture(GL_TEXTURE_2D, from);
        if (i) { glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_BASE_LEVEL, 0); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, 0); }
        else   { glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR); }
        const int w = i ? std::max(1, (s_w + 1) / 2 / 2) : (s_w + 1) / 2, h = i ? std::max(1, (s_h + 1) / 2 / 2) : (s_h + 1) / 2;
        glUniform2f(s_uCopyPx, 1.0f / (float)w, 1.0f / (float)h);
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, 1);
    glBindFramebuffer(GL_FRAMEBUFFER, s_lampFbo);           // das Lampenbild wird um diese Zeit nicht mehr gebraucht
    forget(1, false, true);
    halfCell();
    glUseProgram(s_pReflect);
    bindTex(1, GL_TEXTURE_2D, s_look.dome ? s_domeTex[s_look.dome->last] : pano);
    bindTex(2, GL_TEXTURE_2D, s_softTex);
    bindTex(3, GL_TEXTURE_2D, s_halfZ);
    bindTex(4, GL_TEXTURE_2D, s_infoTex);
    bindTex(0, GL_TEXTURE_2D, s_look.dome ? s_domeTex[s_look.dome->front] : pano);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);               // gleich das Ziel, in dem es weitergeht: spart einen Durchgang
    fullCell();
    glUseProgram(s_pReflectMix);
    bindTex(0, GL_TEXTURE_2D, s_lampTex);
    glEnable(GL_BLEND);
    glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glDisable(GL_BLEND);
}

//! Ein Fenster, wie es Partikel und andere eigene Durchgaenge brauchen
static SceneView sceneView() {
    SceneView v;
    v.fbo = s_fbo; v.color = s_colorTex; v.depth = s_depthTex;
    v.tw = s_w; v.th = s_h; v.x = s_cell.x; v.y = s_cell.y; v.w = s_cell.w; v.h = s_cell.h; v.cell = s_cellNo;
    v.cam = s_cam;
    return v;
}
#ifdef R3D_GPU_LIGHT
static LightView lightView() {
    LightView v;
    v.fbo = s_fbo; v.color = s_colorTex; v.depth = s_depthTex;
    v.tw = s_w; v.th = s_h; v.x = s_cell.x; v.y = s_cell.y; v.w = s_cell.w; v.h = s_cell.h; v.cell = s_cellNo;
    for (int i = 0; i < 3; i++) { v.cam[i] = s_cam.pos[i]; v.right[i] = s_cam.right[i]; v.up[i] = s_cam.up[i]; v.fwd[i] = s_cam.fwd[i]; }
    v.fov = s_cam.fov; v.halfW = s_cam.halfW; v.halfH = s_cam.halfH; v.time = s_cam.time;
    return v;
}
#endif
