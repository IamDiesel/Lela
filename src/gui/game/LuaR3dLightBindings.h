#pragma once
// Lua-Anbindung fuer Licht, Schatten, Nebel und Leuchten der Grafikeinheit (LuaRenderer3DGpuLight.h), nur mit R3D_GPU.
// Gebraucht von render/gpu_light.lua. Vor dem Einbinden muss die Lua-C-API bekannt sein.
#ifdef R3D_GPU
#include "LuaRenderer3DGpu.h"

namespace LuaR3dLight {

//! Feld einer Tabelle als Zahl; fehlt es, bleibt der alte Wert
inline void num(lua_State* L, const char* key, float& out) {
    lua_getfield(L, 1, key);
    if (lua_isnumber(L, -1)) out = (float)lua_tonumber(L, -1);
    lua_pop(L, 1);
}
inline void whole(lua_State* L, const char* key, int& out) {
    lua_getfield(L, 1, key);
    if (lua_isnumber(L, -1)) out = (int)lua_tonumber(L, -1);
    lua_pop(L, 1);
}
inline void three(lua_State* L, const char* key, float* out) {
    lua_getfield(L, 1, key);
    if (lua_istable(L, -1)) for (int i = 0; i < 3; i++) { lua_rawgeti(L, -1, i + 1); out[i] = (float)lua_tonumber(L, -1); lua_pop(L, 1); }
    lua_pop(L, 1);
}

//! r3d.gl_light{ bloom=, shadow=, ... }: Felder wie in LightSetup; was fehlt, bleibt
inline int l_light(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    R3dGpu::LightSetup& s = R3dGpu::lightSetup();
    whole(L, "bloom", s.bloom); whole(L, "shadow", s.shadow); whole(L, "lights", s.lights);
    whole(L, "fog", s.fog); whole(L, "heat", s.heat); whole(L, "blur", s.blur);
    three(L, "sun", s.sun); num(L, "top", s.top); num(L, "shade", s.shade); three(L, "shadeCol", s.shadeCol);
    three(L, "fogCol", s.fogCol); three(L, "fogSun", s.fogSun);
    num(L, "fogDense", s.fogDense); num(L, "fogBase", s.fogBase); num(L, "fogFall", s.fogFall); num(L, "fogMax", s.fogMax);
    num(L, "shaft", s.shaft); three(L, "shaftCol", s.shaftCol);
    num(L, "glow", s.glow); num(L, "glowFrom", s.glowFrom);
    num(L, "turbo", s.turbo); num(L, "kartZ", s.kartZ);
    return 0;
}

//! r3d.gl_lamp(x, y, z, reichweite, r, g, b [, dx, dy, dz, oeffnung]): Lampe fuer das naechste Bild, r g b samt Staerke
inline int l_lamp(lua_State* L) {
    R3dGpu::LightLamp l = {};
    for (int i = 0; i < 3; i++) l.pos[i] = (float)luaL_checknumber(L, 1 + i);
    l.range = (float)luaL_checknumber(L, 4);
    for (int i = 0; i < 3; i++) l.col[i] = (float)luaL_checknumber(L, 5 + i);
    float d[3], n = 0.0f;
    for (int i = 0; i < 3; i++) { d[i] = (float)luaL_optnumber(L, 8 + i, 0.0); n += d[i] * d[i]; }
    l.spread = (float)luaL_optnumber(L, 11, 0.0);
    if (n > 0.0f) for (int i = 0; i < 3; i++) l.dir[i] = d[i] / sqrtf(n); else l.spread = 0.0f;
    R3dGpu::lightLamp(l);
    return 0;
}

//! r3d.gl_glow_tex(platz, glut): Texturplatz leuchtet von selbst, 0..1. Ohne Platz: alle loeschen
inline int l_glow_tex(lua_State* L) {
    if (lua_isnoneornil(L, 1)) R3dGpu::lightSlotsClear();
    else R3dGpu::lightSlot((int)luaL_checkinteger(L, 1), (float)luaL_checknumber(L, 2));
    return 0;
}

static const luaL_Reg LIGHT_FUNCS[] = {
    { "gl_light", l_light }, { "gl_lamp", l_lamp }, { "gl_glow_tex", l_glow_tex },
    { nullptr, nullptr }
};

} // namespace LuaR3dLight
#endif
