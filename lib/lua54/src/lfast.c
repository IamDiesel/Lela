/*
** lfast.c (Lela): heisse Teile der VM in schnellen Speicher umziehen, siehe lfast.h
*/
#define lfast_c
#define LUA_CORE

#include "lprefix.h"

#include "lua.h"
#include "lfast.h"
#include "lmem.h"
#include "lobject.h"
#include "lstate.h"
#include "ltable.h"


static void movetable (Table *t, lua_MoveBlock move) {
  unsigned int asize = luaH_realasize(t);
  if (asize > 0)
    t->array = (TValue *)move(t->array, asize * sizeof(TValue));
  if (t->lastfree != NULL) {  /* sonst zeigt 'node' auf den gemeinsamen leeren Knoten */
    ptrdiff_t lastfree = t->lastfree - t->node;
    t->node = (Node *)move(t->node, (size_t)sizenode(t) * sizeof(Node));
    t->lastfree = t->node + lastfree;
  }
}


static void moveproto (Proto *p, lua_MoveBlock move) {
  int i;
  p->code = (Instruction *)move(p->code, p->sizecode * sizeof(Instruction));
  if (p->sizek > 0)
    p->k = (TValue *)move(p->k, p->sizek * sizeof(TValue));
  for (i = 0; i < p->sizep; i++)
    moveproto(p->p[i], move);
}


LUA_API void lua_movefast (lua_State *L, int idx, lua_MoveBlock move) {
  const void *obj = lua_topointer(L, idx);
  if (lua_istable(L, idx))
    movetable((Table *)obj, move);
  else if (lua_isfunction(L, idx) && !lua_iscfunction(L, idx))
    moveproto(((LClosure *)obj)->p, move);
}


static void droplocalnames (lua_State *L, Proto *p) {
  int i;
  luaM_freearray(L, p->locvars, p->sizelocvars);
  p->locvars = NULL;
  p->sizelocvars = 0;
  for (i = 0; i < p->sizep; i++)
    droplocalnames(L, p->p[i]);
}


LUA_API void lua_droplocalnames (lua_State *L, int idx) {
  if (lua_isfunction(L, idx) && !lua_iscfunction(L, idx))
    droplocalnames(L, ((LClosure *)lua_topointer(L, idx))->p);
}
