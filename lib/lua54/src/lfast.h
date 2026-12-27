/*
** lfast.h (Lela): heisse Teile der VM in schnellen Speicher umziehen
*/
#ifndef lfast_h
#define lfast_h

#include "lua.h"

/*
** Zieht einen Block um und gibt seine neue Adresse zurueck (oder die alte, wenn er bleiben soll).
** Die Groesse aendert sich nicht, deshalb bleibt die Buchfuehrung der VM gueltig.
*/
typedef void *(*lua_MoveBlock) (void *block, size_t size);

/*
** Wert am Index 'idx': Bei einer Tabelle ziehen Felder und Liste um, bei einer Lua-Funktion der
** Bytecode samt Konstanten, auch der darin definierten Funktionen. Waechst die Tabelle spaeter,
** holt sich Lua den neuen Platz wieder auf dem normalen Weg. Die Funktion darf gerade nicht laufen.
*/
LUA_API void lua_movefast (lua_State *L, int idx, lua_MoveBlock move);

/*
** Funktion am Index 'idx' (samt der darin definierten): Namen der lokalen Variablen wegwerfen. Sie stehen nur
** in Fehlermeldungen ("local 'x'") und kosten bei grossen Spielen rund 300 KB. Dateiname und Zeile bleiben.
** Direkt nach dem Laden aufrufen.
*/
LUA_API void lua_droplocalnames (lua_State *L, int idx);

#endif
