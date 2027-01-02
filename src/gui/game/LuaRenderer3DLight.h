#pragma once
// Lola-Kart 3D · Was die Engine und Lua vom Licht der Grafikeinheit wissen muessen (Umsetzung: LuaRenderer3DGpuLight.h)
#include <stdint.h>

namespace R3dGpu {

//! Ein Fenster mit seiner Kamera. fbo, color, depth sind OpenGL-Nummern des Bildziels
struct LightView { unsigned fbo, color, depth; int tw, th, x, y, w, h, cell; float cam[3], right[3], up[3], fwd[3], fov, halfW, halfH, time; };
//! Dreiecke in Weltkoordinaten, je drei Ecken zu xyz. rev aendert sich mit der Strecke, dyn gilt nur fuer dieses Bild.
struct WorldGeo { const float* xyz; int verts; uint32_t rev; const float* dyn; int dynVerts; };

struct LightLamp { float pos[3], range, col[3], dir[3], spread; };

// Was render/gpu_light.lua einstellt. Gilt, bis es neu gesetzt wird.
struct LightSetup {
    int   bloom = 0, shadow = 0, lights = 0, fog = 0, heat = 0, blur = 0;     // Stufen der Schalter
    float sun[3] = { 0.4f, 0.8f, -0.4f };          // Richtung zum Licht
    float top = 1000.0f;                           // Innenraum: Flaechen so weit ueber der Kamera werfen keinen Schatten (Decke)
    float shade = 0.0f;                            // Staerke der Schatten, 0..1
    float shadeCol[3] = { 0.50f, 0.54f, 0.70f };   // Farbe im Schatten
    float fogCol[3] = {}, fogSun[3] = {};          // Nebel, und zur Sonne hin
    float fogDense = 0.0f, fogBase = 0.0f, fogFall = 0.1f, fogMax = 0.6f;
    float shaft = 0.0f, shaftCol[3] = { 1.0f, 0.9f, 0.7f };
    float glow = 0.0f;                             // Staerke des Leuchtens
    float glowFrom = 0.8f;                         // ab welcher Helligkeit es beginnt
    float turbo = 0.0f, kartZ = 10.0f;             // Bewegungsunschaerfe und Abstand des eigenen Karts
};
LightSetup& lightSetup();
void lightLamp(const LightLamp& l);
void lightSlot(int slot, float glow);
void lightSlotsClear();

} // namespace R3dGpu
