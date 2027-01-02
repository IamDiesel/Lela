#pragma once
// Lua-Anbindung fuer Sonne und bewegliche 3D-Objekte (r3d.set_sun, r3d.mesh_def, r3d.mesh, r3d.mesh_clear).
// Gemeinsam genutzt vom Tab5 (ViewLuaGame.cpp) und von Android/Linux (LelaHostEngine.cpp).

#include <vector>

#include "LuaRenderer3D.h"

// Vor dem Einbinden muss die Lua-C-API (lua.h/lauxlib.h) bekannt sein.
namespace LuaR3dMesh {

// r3d.set_sun(dx, dy, dz, strength): Richtung ZUR Sonne, vor dem Aufbau der Strecke setzen
inline int l_set_sun(lua_State* L) {
    LuaRenderer3D::setSun((float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 2),
                          (float)luaL_checknumber(L, 3), (float)luaL_optnumber(L, 4, 0.3));
    return 0;
}

// Bild hinter einem gfx-Handle, setzt das Programm beim Start (Android/Linux). Ohne bleiben Meshes einfarbig (Tab5).
inline const DecodedPng* (*paintSource)(lua_State* L, int arg) = nullptr;

// Liest Eintrag i des Arrays an Stapelposition idx
inline lua_Number num_at(lua_State* L, int idx, int i) {
    lua_rawgeti(L, idx, i);
    const lua_Number n = lua_tonumber(L, -1);
    lua_pop(L, 1);
    return n;
}

// id = r3d.mesh_def(verts, faces [, uv [, kart]])
//   verts: flaches Array x,y,z,...   faces: flaches Array a,b,c,d,col,... (1-basiert, d = 0 bei Dreiecken)
//   uv: flaches Array u,v je Punkt (0..1, u < 0 = ohne Bild), Bild kommt bei r3d.mesh dazu
//   kart = true: eigenes Fach der 3D-Karts (nicht auf dem Tab5), siehe r3d.mesh_clear
//   Ergebnis 0, wenn der Vorrat voll oder ein Index ungueltig ist.
inline int l_mesh_def(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    luaL_checktype(L, 2, LUA_TTABLE);
    int id = 0;
    {
        const int nv = (int)lua_rawlen(L, 1) / 3, nf = (int)lua_rawlen(L, 2) / 5;
        std::vector<float> v((size_t)nv * 3);
        std::vector<LuaRenderer3D::MeshFace> f((size_t)nf);
        for (int i = 0; i < nv * 3; i++) v[i] = (float)num_at(L, 1, i + 1);
        for (int i = 0; i < nf; i++) {
            for (int k = 0; k < 4; k++) f[i].v[k] = (uint16_t)((int)num_at(L, 2, i * 5 + k + 1) - 1); // 0 -> 0xFFFF
            f[i].col = (uint16_t)(int)num_at(L, 2, i * 5 + 5);
        }
        std::vector<float> uv;
        if (paintSource && lua_istable(L, 3) && (int)lua_rawlen(L, 3) >= nv * 2) {
            uv.resize((size_t)nv * 2);
            for (int i = 0; i < nv * 2; i++) uv[i] = (float)num_at(L, 3, i + 1);
        }
        id = LuaRenderer3D::defineMesh(v.data(), nv, f.data(), nf, uv.empty() ? nullptr : uv.data(), lua_toboolean(L, 4) != 0);
    }
    lua_pushinteger(L, id);
    return 1;
}

// ok = r3d.mesh(id, x, y, z, yaw, scale [, pitch [, roll [, schatten [, bild]]]]): fuer das naechste r3d.render() vormerken
inline int l_mesh(lua_State* L) {
    lua_pushboolean(L, LuaRenderer3D::pushMesh(
        (int)luaL_checkinteger(L, 1),
        (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 4),
        (float)luaL_optnumber(L, 5, 0.0), (float)luaL_optnumber(L, 6, 1.0),
        (float)luaL_optnumber(L, 7, 0.0), (float)luaL_optnumber(L, 8, 0.0),
        (float)luaL_optnumber(L, 9, 0.0), (paintSource && lua_isnumber(L, 10)) ? paintSource(L, 10) : nullptr));
    return 1;
}

#ifndef ESP_PLATFORM
inline const float* lage(lua_State* L) {
    static float at[6];
    for (int i = 0; i < 6; i++) at[i] = (float)luaL_optnumber(L, i + 2, 0.0);
    return at;
}
// r3d.mesh_keep(platz, x, y, z, yaw, pitch, roll) ... r3d.mesh_keep(): die Kart-Teile dazwischen merken, platz = 0..15
inline int l_mesh_keep(lua_State* L) {
    LuaRenderer3D::keepMeshes((int)luaL_optinteger(L, 1, -1), lage(L));
    return 0;
}
// ok = r3d.mesh_again(platz, x, y, z, yaw, pitch, roll): das gemerkte Kart in dieser Lage noch einmal aufstellen
inline int l_mesh_again(lua_State* L) {
    lua_pushboolean(L, LuaRenderer3D::againMeshes((int)luaL_checkinteger(L, 1), lage(L)));
    return 1;
}

// Lagen aus render/kart3d_kit.lua: { 9 Werte zeilenweise, x, y, z }. Dieselbe Rechnung wie dort, nur schneller.
inline void getLage(lua_State* L, int t, double* f) {
    for (int i = 0; i < 12; i++) { lua_rawgeti(L, t, i + 1); f[i] = lua_tonumber(L, -1); lua_pop(L, 1); }
}
inline void setLage(lua_State* L, int t, const double* f) {
    for (int i = 0; i < 12; i++) { lua_pushnumber(L, f[i]); lua_rawseti(L, t, i + 1); }
}
inline void turnLage(double yaw, double pitch, double roll, double* f) {
    const double sy = sin(yaw), cy = cos(yaw), sp = sin(pitch), cp = cos(pitch), sr = sin(roll), cr = cos(roll);
    f[0] = cr * cy + sr * sp * sy; f[1] = cr * sp * sy - sr * cy; f[2] = cp * sy;
    f[3] = sr * cp;                f[4] = cr * cp;                f[5] = -sp;
    f[6] = sr * sp * cy - cr * sy; f[7] = sr * sy + cr * sp * cy; f[8] = cp * cy;
}
inline void mulLage(const double* a, const double* b, double* f) {
    for (int i = 0; i < 3; i++) {
        const double p = a[i * 3], q = a[i * 3 + 1], s = a[i * 3 + 2];
        for (int j = 0; j < 3; j++) f[i * 3 + j] = p * b[j] + q * b[3 + j] + s * b[6 + j];
        f[9 + i] = p * b[9] + q * b[10] + s * b[11] + a[9 + i];
    }
}
// r3d.pose_frame(f, x, y, z, yaw, pitch, roll): Lage f fuellen
inline int l_pose_frame(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    double f[12];
    turnLage(luaL_optnumber(L, 5, 0.0), luaL_optnumber(L, 6, 0.0), luaL_optnumber(L, 7, 0.0), f);
    for (int i = 0; i < 3; i++) f[9 + i] = luaL_checknumber(L, 2 + i);
    setLage(L, 1, f);
    return 0;
}
// r3d.pose_on(f, a, x, y, z, yaw, pitch, roll): f = Lage innerhalb von a
inline int l_pose_on(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE); luaL_checktype(L, 2, LUA_TTABLE);
    double a[12], b[12], f[12];
    getLage(L, 2, a);
    turnLage(luaL_optnumber(L, 6, 0.0), luaL_optnumber(L, 7, 0.0), luaL_optnumber(L, 8, 0.0), b);
    for (int i = 0; i < 3; i++) b[9 + i] = luaL_checknumber(L, 3 + i);
    mulLage(a, b, f);
    setLage(L, 1, f);
    return 0;
}
// r3d.pose_mul(f, a, b): f = Lage b innerhalb von a
inline int l_pose_mul(lua_State* L) {
    for (int i = 1; i <= 3; i++) luaL_checktype(L, i, LUA_TTABLE);
    double a[12], b[12], f[12];
    getLage(L, 2, a); getLage(L, 3, b);
    mulLage(a, b, f);
    setLage(L, 1, f);
    return 0;
}
// ok = r3d.mesh_at(id, f, scale, schatten [, bild]): wie r3d.mesh, die Drehung kommt aus der Lage f
inline int l_mesh_at(lua_State* L) {
    luaL_checktype(L, 2, LUA_TTABLE);
    double f[12];
    getLage(L, 2, f);
    lua_pushboolean(L, LuaRenderer3D::pushMesh((int)luaL_checkinteger(L, 1), (float)f[9], (float)f[10], (float)f[11],
        (float)atan2(f[2], f[8]), (float)luaL_checknumber(L, 3), (float)atan2(-f[5], sqrt(f[3] * f[3] + f[4] * f[4])), (float)atan2(f[3], f[4]),
        (float)luaL_optnumber(L, 4, 0.0), (paintSource && lua_isnumber(L, 5)) ? paintSource(L, 5) : nullptr));
    return 1;
}
#endif

// ok = r3d.add_mesh(id, x, y, z, yaw, scale [, maxDist]): fest in die Strecke einbauen
inline int l_add_mesh(lua_State* L) {
    lua_pushboolean(L, LuaRenderer3D::addMesh(
        (int)luaL_checkinteger(L, 1),
        (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 4),
        (float)luaL_optnumber(L, 5, 0.0), (float)luaL_optnumber(L, 6, 1.0), (float)luaL_optnumber(L, 7, 0.0)));
    return 1;
}

// r3d.interior(an): Feste Flaechen, die ab jetzt entstehen, gehoeren zu einem Innenraum (Hoehle)
inline int l_interior(lua_State* L) {
    LuaRenderer3D::setBuildInterior(lua_toboolean(L, 1) != 0);
    return 0;
}

// r3d.set_tex_liquid(platz, art, tief, hell [, kachel, tempo, wellen, klarheit]): 0 = aus, 1 = Wasser, 2 = Lava, 3 = flaches Wasser
// wellen = Hoehe der Duenung (0 = flach), klarheit = Wassertiefe, bis zu der man den Grund gut sieht (0 = undurchsichtig)
inline int l_set_tex_liquid(lua_State* L) {
    LuaRenderer3D::setTexLiquid((int)luaL_checkinteger(L, 1), (int)luaL_checkinteger(L, 2),
                                (uint16_t)luaL_optinteger(L, 3, 0), (uint16_t)luaL_optinteger(L, 4, 0xFFFF),
                                (float)luaL_optnumber(L, 5, 48.0), (float)luaL_optnumber(L, 6, 1.0),
                                (float)luaL_optnumber(L, 7, 0.0), (float)luaL_optnumber(L, 8, 0.0));
    return 0;
}

// r3d.liquid_fine(an): feines Wasser und feine Lava (auf dem Tab5 ohne Wirkung)
inline int l_liquid_fine(lua_State* L) {
    LuaRenderer3D::setLiquidFine(lua_toboolean(L, 1) != 0);
    return 0;
}

#ifndef ESP_PLATFORM
// r3d.set_tex_surface(platz, art [, relief, politur, naesse]): feiner Belag, siehe LuaRenderer3D::setTexSurface
inline int l_set_tex_surface(lua_State* L) {
    LuaRenderer3D::setTexSurface((int)luaL_checkinteger(L, 1), luaL_checkstring(L, 2), (float)luaL_optnumber(L, 3, 1.0),
                                 (int)luaL_optnumber(L, 4, 0), (float)luaL_optnumber(L, 5, 0.0));
    return 0;
}

// r3d.set_effects(summe): 1 = Belaege, 2 = Umgebungsverdeckung, 4 = Spiegelungen, 8 = Klarlack
inline int l_set_effects(lua_State* L) {
    LuaRenderer3D::setEffects((int)luaL_checkinteger(L, 1));
    return 0;
}

// Felder von r3d.atmo{}: Name und Zeiger. Farben sind Arrays { r, g, b } mit 0..1.
inline void atmo_num(lua_State* L, const char* name, float& out) {
    lua_getfield(L, 1, name);
    if (lua_isnumber(L, -1)) out = (float)lua_tonumber(L, -1);
    lua_pop(L, 1);
}
inline void atmo_rgb(lua_State* L, const char* name, float* out) {
    lua_getfield(L, 1, name);
    if (lua_istable(L, -1)) for (int i = 0; i < 3; i++) out[i] = (float)num_at(L, lua_gettop(L), i + 1);
    lua_pop(L, 1);
}

// r3d.atmo{ ... } oder r3d.atmo(nil) fuer aus: Licht, Himmel und Wetter ab dem naechsten Bild, Felder siehe LuaRenderer3D::AtmoParams
inline int l_atmo(lua_State* L) {
    if (lua_isnoneornil(L, 1)) { LuaRenderer3D::clearAtmo(); return 0; }
    luaL_checktype(L, 1, LUA_TTABLE);
    LuaRenderer3D::AtmoParams p;
    float level = 2.0f;
    atmo_num(L, "level", level); p.level = (int)level;
    atmo_rgb(L, "zenith", p.zenith); atmo_rgb(L, "horizon", p.horizon); atmo_rgb(L, "glow", p.glow);
    atmo_rgb(L, "light", p.light); atmo_rgb(L, "land", p.land); atmo_rgb(L, "haze", p.haze);
    atmo_num(L, "hazeStart", p.hazeStart); atmo_num(L, "hazeLen", p.hazeLen); atmo_num(L, "hazeMax", p.hazeMax);
    atmo_num(L, "cloud", p.cloud); atmo_rgb(L, "cloudLit", p.cloudLit); atmo_rgb(L, "cloudDark", p.cloudDark);
    atmo_num(L, "driftX", p.driftX); atmo_num(L, "driftZ", p.driftZ); atmo_num(L, "shadow", p.shadow);
    atmo_num(L, "discAz", p.discAz); atmo_num(L, "discEl", p.discEl); atmo_num(L, "discSize", p.discSize);
    atmo_rgb(L, "discCol", p.discCol); atmo_num(L, "discHalo", p.discHalo);
    atmo_num(L, "cover", p.cover); atmo_num(L, "corona", p.corona);
    atmo_num(L, "flare", p.flare); atmo_num(L, "stars", p.stars); atmo_num(L, "rainbow", p.rainbow); atmo_num(L, "lamps", p.lamps); atmo_num(L, "windows", p.windows);
    atmo_num(L, "wet", p.wet); atmo_num(L, "rain", p.rain); atmo_num(L, "snow", p.snow);
    LuaRenderer3D::setAtmo(p);
    return 0;
}

// r3d.lamp(art, x, y, z, dx, dy, dz, reichweite, oeffnung, staerke)
inline int l_lamp(lua_State* L) {
    float v[9];
    for (int i = 0; i < 9; i++) v[i] = (float)luaL_checknumber(L, i + 2);
    LuaRenderer3D::pushLamp((int)luaL_checkinteger(L, 1), v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8]);
    return 0;
}

// r3d.flare(x, y, z, radius, farbe, staerke [, spaet])
inline int l_flare(lua_State* L) {
    LuaRenderer3D::pushFlare((float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 4),
                            (uint16_t)luaL_checkinteger(L, 5), (float)luaL_checknumber(L, 6), lua_toboolean(L, 7) != 0);
    return 0;
}

// r3d.pane(x, y, z, nx, nz, halbe Breite, halbe Hoehe, farbe, art): leuchtendes Fenster, beim Streckenbau
inline int l_pane(lua_State* L) {
    float v[7];
    for (int i = 0; i < 7; i++) v[i] = (float)luaL_checknumber(L, i + 1);
    LuaRenderer3D::addPane(v[0], v[1], v[2], v[3], v[4], v[5], v[6], (uint16_t)luaL_checkinteger(L, 8), (int)luaL_checkinteger(L, 9));
    return 0;
}

// r3d.mesh_coat(id [, an]): Klarlack auf einem Mesh aus dem Fach der 3D-Karts
inline int l_mesh_coat(lua_State* L) {
    LuaRenderer3D::setMeshCoat((int)luaL_checkinteger(L, 1), lua_isnoneornil(L, 2) || lua_toboolean(L, 2));
    return 0;
}

// r3d.mesh_mats(id, bytes): Material je Flaeche eines Karts, ein Zeichen je Flaeche (Nummern in render/kart3d_look.lua)
inline int l_mesh_mats(lua_State* L) {
    size_t n = 0;
    const char* b = luaL_checklstring(L, 2, &n);
    LuaRenderer3D::setMeshMaterials((int)luaL_checkinteger(L, 1), (const uint8_t*)b, (int)n);
    return 0;
}

// r3d.kart_look(platz, staub, schlamm, nass, bremse, staubfarbe, schlammfarbe, lampen, muster): gilt fuer alle folgenden Kart-Teile
// bis zum naechsten Aufruf. platz = 1..16 je Kart, ohne Werte: wieder ohne Materialien
inline int l_kart_look(lua_State* L) {
    const int slot = (int)luaL_optinteger(L, 1, 0);
    float v[12] = {};
    for (int i = 0; i < 4; i++) v[i] = (float)luaL_optnumber(L, i + 2, 0.0);
    for (int i = 0; i < 2; i++) {
        const int c = (int)luaL_optinteger(L, i + 6, 0);
        v[4 + i * 4] = (float)(c >> 11) / 31.0f; v[5 + i * 4] = (float)((c >> 5) & 63) / 63.0f; v[6 + i * 4] = (float)(c & 31) / 31.0f;
    }
    v[7] = (float)luaL_optnumber(L, 8, 0.0); v[11] = (float)luaL_optnumber(L, 9, 0.0);
    LuaRenderer3D::setKartLook(slot, v);
    return 0;
}

// r3d.mesh_glass(id [, an]): Mesh ist ein Edelstein und durchsichtig, vor r3d.add_mesh aufrufen
inline int l_mesh_glass(lua_State* L) {
    LuaRenderer3D::setMeshGlass((int)luaL_checkinteger(L, 1), lua_isnoneornil(L, 2) || lua_toboolean(L, 2));
    return 0;
}

// Nach r3d.render(), alpha 0..255:
// r3d.decal(x0,y0,z0, ... x3,y3,z3, farbe, alpha): Reifenspur
inline int l_decal(lua_State* L) {
    float p[12];
    for (int i = 0; i < 12; i++) p[i] = (float)luaL_checknumber(L, i + 1);
    LuaRenderer3D::drawDecal(p, (uint16_t)luaL_checkinteger(L, 13), (uint8_t)luaL_checknumber(L, 14));
    return 0;
}

// r3d.spark(x0,y0,z0, x1,y1,z1, breite, farbe, alpha): Funke mit Kopf bei 0 und Schweif bis 1
inline int l_spark(lua_State* L) {
    float p[7];
    for (int i = 0; i < 7; i++) p[i] = (float)luaL_checknumber(L, i + 1);
    LuaRenderer3D::drawSpark(p[0], p[1], p[2], p[3], p[4], p[5], p[6], (uint16_t)luaL_checkinteger(L, 8), (uint8_t)luaL_checknumber(L, 9));
    return 0;
}

// r3d.glow(x,y,z, radius, farbe, alpha [, leuchtet])
inline int l_glow(lua_State* L) {
    float p[4];
    for (int i = 0; i < 4; i++) p[i] = (float)luaL_checknumber(L, i + 1);
    LuaRenderer3D::drawGlow(p[0], p[1], p[2], p[3], (uint16_t)luaL_checkinteger(L, 5), (uint8_t)luaL_checknumber(L, 6), lua_toboolean(L, 7));
    return 0;
}
#endif

#ifdef R3D_GPU
#include "LuaR3dGpuFxBindings.h"
// r3d.gpu(an): Bild von der Grafikeinheit fuellen lassen. Ohne Wert nur fragen. -> "" wenn sie das letzte Bild gezeichnet hat,
// sonst der Grund, dazu Auftrag, Warten, Zurueckholen und reine Rechenzeit in Millisekunden
inline int l_gpu(lua_State* L) {
    if (!lua_isnoneornil(L, 1)) LuaRenderer3D::setGpu(lua_toboolean(L, 1) != 0);
    uint32_t t[4];
    LuaRenderer3D::gpuTimes(t);
    lua_pushstring(L, LuaRenderer3D::gpuState());
    for (int i = 0; i < 4; i++) lua_pushnumber(L, t[i] * 1e-3);
    return 5;
}
// r3d.gpu_kick(n): siehe R3dGpu::kick
inline int l_gpu_kick(lua_State* L) { LuaRenderer3D::gpuKick((int)luaL_checkinteger(L, 1)); return 0; }
#endif

// r3d.mesh_tex(id, platz)
inline int l_mesh_tex(lua_State* L) {
    LuaRenderer3D::setMeshTex((int)luaL_checkinteger(L, 1), (int)luaL_checkinteger(L, 2));
    return 0;
}

// r3d.view_group(0|1|2): nur draussen, beides oder nur Innenraum zeichnen
inline int l_view_group(lua_State* L) {
    LuaRenderer3D::setViewGroup((int)luaL_checkinteger(L, 1));
    return 0;
}

// r3d.portal(x,y,z, nx,nz, halbeBreite,unten,oben, ox,oy,oz, drehung, seiteVorn, kartDurch, grenzeY): Tor in den anderen Raum, nur
// fuer das naechste Bild. (x,y,z) liegt im Raum der Karts, (ox,oy,oz) ist derselbe Punkt im anderen. Innenraum ist, was unter grenzeY
// liegt. seiteVorn: 0 = die Kamera steht draussen, 1 = drinnen. Ohne Werte: kein Tor.
inline int l_portal(lua_State* L) {
    if (lua_isnoneornil(L, 1)) { LuaRenderer3D::setPortal(nullptr, 0, false); return 0; }
    float p[13];
    for (int i = 0; i < 12; i++) p[i] = (float)luaL_checknumber(L, i + 1);
    p[12] = (float)luaL_checknumber(L, 15);
    LuaRenderer3D::setPortal(p, (int)luaL_checkinteger(L, 13), lua_toboolean(L, 14) != 0);
    return 0;
}

// r3d.mesh_clear([nurKarts]): alle Modelle oder nur das Fach der 3D-Karts leeren
inline int l_mesh_clear(lua_State* L) {
    LuaRenderer3D::clearMeshes(lua_toboolean(L, 1) != 0);
    return 0;
}

// Traegt die Funktionen in die Tabelle oben auf dem Stapel ein (die r3d-Bibliothek)
inline void registerInto(lua_State* L) {
    static const luaL_Reg fns[] = {
        { "set_sun", l_set_sun }, { "mesh_def", l_mesh_def }, { "mesh", l_mesh }, { "add_mesh", l_add_mesh },
        { "mesh_clear", l_mesh_clear }, { "interior", l_interior }, { "view_group", l_view_group }, { "portal", l_portal },
        { "set_tex_liquid", l_set_tex_liquid }, { "liquid_fine", l_liquid_fine }, { "mesh_tex", l_mesh_tex },
#ifndef ESP_PLATFORM
        { "mesh_keep", l_mesh_keep }, { "mesh_again", l_mesh_again }, { "mesh_at", l_mesh_at },
        { "pose_frame", l_pose_frame }, { "pose_on", l_pose_on }, { "pose_mul", l_pose_mul },
        { "set_tex_surface", l_set_tex_surface }, { "set_effects", l_set_effects }, { "mesh_coat", l_mesh_coat }, { "mesh_mats", l_mesh_mats }, { "kart_look", l_kart_look }, { "mesh_glass", l_mesh_glass },
        { "decal", l_decal }, { "spark", l_spark }, { "glow", l_glow },
#ifdef R3D_GPU
        { "gpu", l_gpu }, { "gpu_kick", l_gpu_kick }, { "motes", l_motes }, { "motes_reset", l_motes_reset }, { "motes_step", l_motes_step }, { "motes_draw", l_motes_draw },
        { "fur", l_fur }, { "mesh_fur", l_mesh_fur },
        { "sway", l_sway }, { "mesh_sway", l_mesh_sway }, { "brush", l_brush }, { "tex_ground", l_tex_ground }, { "ground_at", l_ground_at },
#endif
        { "atmo", l_atmo }, { "lamp", l_lamp }, { "flare", l_flare }, { "pane", l_pane },
#endif
        { nullptr, nullptr }
    };
    luaL_setfuncs(L, fns, 0);
}

} // namespace LuaR3dMesh
