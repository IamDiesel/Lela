-- Lola-Kart 3D · Persoenliche Angaben der Spieler an einem Geraet: Name, Figur, Kart, Kostuem, Mods
--
-- Jeder Spieler speichert sie unter eigenem Schluessel: der erste direkt ("name1"), die weiteren mit Vorsilbe ("p2_name1").
-- Steigt der erste aus, ruecken die anderen nach. Dann tauschen zwei Spieler ihre Schluessel, ohne dass etwas ueberschrieben
-- wird: Der Nachgerueckte behaelt alles, und wer ging, findet beim naechsten Beitritt seine Sachen wieder.
-- Nach dem Raum gilt wieder die gewohnte Ordnung.
--
--   PROFILES.key(no, k)    Schluessel im Spielstand; no = 0 fuer den ersten Spieler, 1 bis 5 fuer die weiteren
--   PROFILES.swap(a, b)    zwei Spieler tauschen
--   PROFILES.reset()       gewohnte Ordnung; true = es war etwas vertauscht
--   PROFILES.reload(G, figur)   Spiel G liest seine Angaben neu ein; figur = diese statt der gespeicherten
local PROFILES = {}

local OWN = { drv = true, prg_sk = true, prg_sk2 = true, prg_sk3 = true, prg_fx = true, prg_gl = true }
local PATTERN = { "^name%d$", "^gar%d+$", "^mod%d+$" }
local at = {}                      -- [Spieler] = wessen Angaben er benutzt, fehlt = seine eigenen

local function isOwn(k)
  if OWN[k] then return true end
  for _, p in ipairs(PATTERN) do if k:find(p) then return true end end
  return false
end

function PROFILES.key(no, k)
  local n = isOwn(k) and at[no] or no
  return n == 0 and k or "p" .. (n + 1) .. "_" .. k
end

function PROFILES.swap(a, b) at[a], at[b] = at[b] or b, at[a] or a end

function PROFILES.reset()
  local changed = false
  for no, n in pairs(at) do changed = changed or no ~= n end
  at = {}
  return changed
end

function PROFILES.reload(G, driver)
  G.selDriver = G.clamp(driver or game.load_kv("drv", G.selDriver), 1, #G.DRIVERS)
  G.PROG.load()                    -- samt Garage und Mods
  G.NAMES.load()
  G.GARAGE.take(G.selDriver)
end

return PROFILES
