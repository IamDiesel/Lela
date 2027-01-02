// Lola-Kart 3D · Materialien, Schmutz und Ruecklichter der 3D-Karts, Teil von LuaRenderer3DGpuKart.h
//
// Jede Flaeche eines Kart-Teils hat ein Material (KartVert::mat, vergeben in render/kart3d_look.lua), jedes Kart ein Aussehen
// (Looks: Schmutz, Naesse, Bremslicht). Ohne Aussehen (Fahrer, Effekte nicht auf "Alles") gilt der alte Weg mit FS_ATLAS.
// Kein eigener Durchgang und keine eigenen Modelle: Der Himmel im Lack ist das Spiegelbild aus coatPrepare(), seine verwaschenen
// Stufen dienen den rauhen Materialien. Mit dem Prozessor bleibt es beim Klarlack.
#pragma once

// Nummern wie MAT in render/kart3d_look.lua, +32 = gehoert zu einem Rad
#define KART_LOOK_VS R"(
layout(std140) uniform Looks { highp vec4 looks[17 * 3]; };      // Staub, Schlamm, nass, Bremse | Staubfarbe, Lampen | Schlammfarbe, Versatz
out highp vec3 vAt;                                              // Ort im Teil, damit der Schmutz am Kart klebt
out mediump vec2 vDay;                                           // Helligkeit der gerundeten Flaeche, wie weit unten sie sitzt
flat out mediump ivec2 vMat;                                     // Material, Rad: 1 Laufflaeche, 2 Seite
flat out mediump vec4 vLook, vDust, vMud;
void kartLook(int look, vec3 round, float shade, float z) {
    int id = int(aMat) & 31;
    bool wheel = (int(aMat) & 32) != 0;
    vAt = aPos; vMat = ivec2(0); vDay = vec2(1.0); vLook = vDust = vMud = vec4(0.0);
    if (look == 0) return;
    vMat = ivec2(id, wheel ? (abs(aN.x) < 0.55 ? 1 : 2) : 0);
    vLook = looks[look * 3]; vDust = looks[look * 3 + 1]; vMud = looks[look * 3 + 2];
    float fog = z > tFog.x ? max(256.0 - (z - tFog.x) * tFog.y, tFog.z) / 256.0 : 1.0;
    vDay = vec2(clamp(1.0 - shade * 0.5 * (1.0 - dot(round, tDay.xyz)), 0.35, 1.0) * fog, wheel ? 1.0 : clamp(1.18 - aPos.y - 0.18 * aPos.z, 0.0, 1.0));
    if (id == 11) gl_Position = vec4(0.0, 0.0, 2.0, 1.0);        // die gemalte Umrisslinie entfaellt
}
)"

static const char* FS_KART_HEAD = R"(#version 300 es
precision highp float;
precision mediump sampler2D;
uniform sampler2D uImage, uCoat, uNoise;
in vec2 vUv;
in highp vec3 vCoat, vAt;
in mediump vec2 vDay;
flat in mediump vec3 vCol;
flat in mediump float vLight;
flat in mediump ivec2 vMat;
flat in mediump vec4 vLook, vDust, vMud;
layout(location = 0) out mediump vec4 oCol;
layout(location = 1) out mediump vec4 oInfo;
)";
static const char* FS_KART = R"(
// 1 auf dem Steg, 0 in der Rille; w = Breite der Rille. Wird von weitem glatt statt zu flimmern.
mediump float ridge(float t, float w) {
    float f = max(fwidth(t), 1e-4), d = abs(fract(t) - 0.5);
    return mix(1.0 - w * 2.0, smoothstep(w - f, w + f, d), clamp(1.5 - f * 4.0, 0.0, 1.0));
}
void main() {
#ifdef PAINTED
    mediump vec3 base = textureLod(uImage, vUv, 0.0).rgb;
    const int mat = 1;
#else
    mediump vec3 base = vCol;
    int mat = vMat.x;
#endif
    mediump float day = vDay.x, low = vDay.y;
    // Muster schraeg durch den Koerper gelegt: laeuft ohne Naht ueber alle Flaechen
    vec2 q = vec2(vAt.x + 0.37 * vAt.y, vAt.z * 0.93 - 0.61 * vAt.y) + vMud.w;
    mediump float a = texture(uNoise, q * 0.21).r, b = texture(uNoise, q.yx * 0.83 + 0.31).r;
    mediump float wet = vLook.z;
    mediump float veil = min(vLook.x * low * (0.30 + 1.1 * a), 0.92);
    mediump float t = 1.30 - vLook.y * 0.62, splat = vLook.y > 0.01 ? smoothstep(t, t + 0.07, a * 0.45 + b * 0.45 + low * 0.55) : 0.0;
    mediump float clean = (1.0 - veil) * (1.0 - splat);
    vec2 m = vCoat.xy + (vec2(b, a) - 0.5) * 0.10 * wet;
    mediump vec4 e = textureLod(uCoat, m, 0.0), s = textureLod(uCoat, m, 2.6);        // blank und verwaschen
    mediump float sky = dot(s.rgb, vec3(0.33)), glow = 0.0;
    base *= 1.0 - 0.14 * wet;
    mediump vec3 c = base * day;
    if (mat == 1) {                                     // Lack: Farbe in der Tiefe, Klarlack darueber
        c *= 0.86 + 0.24 * sky + (b - 0.5) * 0.05;
        c = mix(c, e.rgb, min(e.a * 1.15 * clean, 1.0));
    } else if (mat == 2) {                              // Chrom und Gold: fast nur Spiegelbild
        mediump vec3 env = max(e.rgb, vec3(0.46, 0.45, 0.44) * (0.75 + 0.5 * a));          // unten spiegelt sich heller Boden, kein schwarzes Loch
        c = mix(c, env * mix(vec3(1.0), base * 1.35, 0.8), 0.72 * clean) + e.a * e.a * 0.35 * clean;
    } else if (mat == 3) {                              // Stahl und Aluminium, gebuerstet
        c = c * (0.50 + 0.70 * sky + (b - 0.5) * 0.10) + s.rgb * s.a * 0.55 * clean;
    } else if (mat == 4) {                              // Gummi
        c *= 0.50;
        if (vMat.y == 1) {
            float ang = atan(vAt.z, vAt.y) * (1.0 / 6.2831853);
            mediump float g = ridge(vAt.x * 9.5, 0.09) * ridge(ang * 34.0 + abs(vAt.x) * 5.0, 0.13);
            c *= 0.45 + 0.75 * g;
        } else if (vMat.y == 2) {                       // Seitenwand: zwei Wuelste und ein heller Schriftzug
            float r = length(vAt.yz) * (1.0 / 0.42), ang = atan(vAt.z, vAt.y) * (1.0 / 6.2831853);
            c *= 0.80 + 0.30 * ridge(r * 7.0, 0.12);
            float arc = abs(fract(ang * 2.0) - 0.5);
            if (r > 0.76 && r < 0.86 && arc < 0.17) c = mix(c, vec3(0.62), 0.55 * (1.0 - ridge(ang * 44.0, 0.30)));
        }
        c += s.rgb * s.a * (0.16 + 0.30 * wet) * clean;
    } else if (mat == 5) c += s.rgb * s.a * 0.40 * clean;                             // Kunststoff
    else if (mat == 6) c = c * (0.86 + 0.28 * b) + s.rgb * s.a * 0.34 * clean;          // Leder
    else if (mat == 7) {                                // Holz, lasiert
        mediump float grain = texture(uNoise, vec2(vAt.z * 0.35, (vAt.x + vAt.y) * 3.1)).r;
        c = mix(c * (0.72 + 0.46 * grain), e.rgb, e.a * 0.40 * clean);
    } else if (mat == 8) c *= 0.90 + 0.18 * b;          // Pappe, Stoff
    else if (mat == 9 || mat == 10) {                   // Ruecklicht, Scheinwerfer: Glas mit feinen Prismen
        bool tail = mat == 9;
        glow = (tail ? max(vLook.w, vDust.w * 0.45) : vDust.w * 0.9) * (1.0 - 0.6 * veil) * (1.0 - 0.7 * splat);
        mediump float prism = 0.82 + 0.18 * ridge(vAt.x * 42.0, 0.2) * ridge(vAt.y * 42.0, 0.2);
        c = mix(c * prism * (tail ? vec3(0.95, 0.42, 0.42) : vec3(1.0)), e.rgb, e.a * 0.7 * clean);
        c = mix(c, (tail ? vec3(1.0, 0.16, 0.10) : vec3(1.0, 0.95, 0.80)) * (0.88 + 0.12 * prism), glow);
    } else if (mat == 13) c = mix(c * 0.8, e.rgb, min(e.a * 1.8, 0.9) * clean);        // Scheibe
    if (mat == 14) { oCol = vec4(mix(base, vec3(1.0), 0.45), 1.0); oInfo = vec4(0.0, 0.5, 0.5, 126.0 / 255.0); return; }      // Leuchtroehre
    c = mix(c, vDust.rgb * day, veil * 0.80);
    c = mix(c, vMud.rgb * day * (0.70 + 0.55 * b) + s.rgb * s.a * 0.35 * wet, splat * 0.95);
    oCol = vec4(c, 1.0);
    oInfo = vec4(0.0, 0.5, 0.5, glow > 0.35 ? 126.0 / 255.0 : 0.0);
})";
