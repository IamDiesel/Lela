// Lola-Kart 3D · Lua-Aufrufe fuer Partikel, bewegtes Gras und Fell (nur mit Grafikeinheit), eingebunden von LuaR3dMeshBindings.h
#pragma once

// r3d.motes_reset(platz): alle Partikel weg, Vorrat neu anlegen (0 = keine)
inline int l_motes_reset(lua_State* L) { R3dGpu::motesReset((int)luaL_checkinteger(L, 1)); return 0; }

// r3d.motes_step(dt, windX, windZ): einmal je Rechenbild -> wie viele gerade leben
inline int l_motes_step(lua_State* L) {
    const float wind[3] = { (float)luaL_optnumber(L, 2, 0.0), 0.0f, (float)luaL_optnumber(L, 3, 0.0) };
    R3dGpu::motesStep((float)luaL_checknumber(L, 1), wind);
    lua_pushinteger(L, R3dGpu::motesAlive());
    return 1;
}

// r3d.motes(art, anzahl, x, y, z, bx, by, bz, vx, vy, vz, streuung, boden, groesse, dauer, deckung, farbe1 [, farbe2 .. farbe4])
// art: 0 Konfetti, 1 Feder, 2 Fell, 3 Blatt, 4 Schnee, 5 Sand, 6 Staub, 7 Tropfen, 8 Grashalm
inline int l_motes(lua_State* L) {
    R3dGpu::Burst b;
    b.kind = (int)luaL_checkinteger(L, 1);
    b.count = (int)luaL_checknumber(L, 2);
    float* to[] = { &b.pos[0], &b.pos[1], &b.pos[2], &b.box[0], &b.box[1], &b.box[2], &b.vel[0], &b.vel[1], &b.vel[2],
                    &b.spread, &b.floorY, &b.size, &b.life };
    for (int i = 0; i < 13; i++) *to[i] = (float)luaL_checknumber(L, 3 + i);
    b.alpha = (uint8_t)luaL_checknumber(L, 16);
    b.cols = 0;
    for (int i = 17; i <= 20 && lua_isnumber(L, i); i++) b.col[b.cols++] = (uint16_t)lua_tointeger(L, i);
    if (b.cols == 0) b.col[b.cols++] = 0xFFFF;
    if (b.count > 0) LuaRenderer3D::burstMotes(b);
    return 0;
}

// r3d.motes_draw([ab [, bis]]): nach r3d.render, zeichnet was so weit weg ist (Meter)
inline int l_motes_draw(lua_State* L) {
    R3dGpu::motesDraw((float)luaL_optnumber(L, 1, 0.0), (float)luaL_optnumber(L, 2, 1e6));
    return 0;
}

// r3d.fur(an)
inline int l_fur(lua_State* L) { R3dGpu::furSet(lua_toboolean(L, 1) != 0); return 0; }

// r3d.mesh_fur(mesh, laenge, gesicht [, farbe ...]): Fell auf ein Teil, siehe LuaRenderer3D::setMeshFur
inline int l_mesh_fur(lua_State* L) {
    uint16_t cols[12];
    int n = 0;
    for (int i = 4; i <= 15 && lua_isnumber(L, i); i++) cols[n++] = (uint16_t)lua_tointeger(L, i);
    LuaRenderer3D::setMeshFur((int)luaL_checkinteger(L, 1), (float)luaL_checknumber(L, 2), lua_toboolean(L, 3) != 0, cols, n);
    return 0;
}

// r3d.sway(stufe, halmhoehe): Baeume und Gras im Wind, 0 = aus
inline int l_sway(lua_State* L) { LuaRenderer3D::setSway((int)luaL_checkinteger(L, 1), (float)luaL_optnumber(L, 2, 0.3)); return 0; }

// r3d.mesh_sway(mesh, biegsam): dieses Modell biegt sich, wo es danach mit r3d.add_mesh aufgestellt wird
inline int l_mesh_sway(lua_State* L) { LuaRenderer3D::setMeshSway((int)luaL_checkinteger(L, 1), (float)luaL_checknumber(L, 2)); return 0; }

// r3d.tex_ground(platz, nummer): welcher Untergrund diese Textur ist, 1 = Wasser, 0 = keiner
inline int l_tex_ground(lua_State* L) { LuaRenderer3D::setTexGround((int)luaL_checkinteger(L, 1), (int)luaL_checkinteger(L, 2)); return 0; }

// nummer, wasserspiegel = r3d.ground_at(x, y, z): worauf ein Kart dort steht; wasserspiegel nil = trocken
inline int l_ground_at(lua_State* L) {
    float water;
    lua_pushinteger(L, LuaRenderer3D::groundAt((float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3), water));
    if (water < -1e8f) return 1;
    lua_pushnumber(L, water);
    return 2;
}

// r3d.brush(x, y, z, kraft) drueckt das Gras beiseite, r3d.brush() richtet es wieder auf
inline int l_brush(lua_State* L) {
    if (lua_gettop(L) < 4) { R3dGpu::grassBrush(nullptr, 0.0f); return 0; }
    const float at[3] = { (float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3) };
    R3dGpu::grassBrush(at, (float)luaL_checknumber(L, 4));
    return 0;
}
