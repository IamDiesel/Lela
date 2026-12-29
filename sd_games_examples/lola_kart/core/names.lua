-- Lola-Kart 3D · Spielernamen: jeder Fahrer an einem Geraet hat seinen eigenen
--
--   NAMES.mine               eigener Name, "" = keiner (dann steht ueberall der Name der Katze)
--   NAMES.save(text)         merken; NAMES.load() beim Start
--   NAMES.clean(text)        fremden Namen aus einem Paket entschaerfen und kuerzen
-- Eingetippt wird in render/name_editor.lua. Weitere Controller am selben Geraet speichern unter eigenem Schluessel,
-- darum kuemmert sich core/duo.lua.
return function(G)
  local NAMES = { mine = "", MAX = 12 }
  G.NAMES = NAMES

  -- Gespeichert werden nur Zahlen: je fuenf Zeichen in einer Zahl, 6 Bit je Zeichen, 0 = Ende
  local CHARS = { " ", "-", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "Ä", "Ö", "Ü", "ß" }
  for c = 65, 90 do CHARS[#CHARS + 1] = string.char(c) end
  local CODE = {}
  for i, c in ipairs(CHARS) do CODE[c] = i end
  local PER, PARTS = 5, 3
  local LOWER = { ["Ä"] = "ä", ["Ö"] = "ö", ["Ü"] = "ü" }
  local UPPER = { ["ä"] = "Ä", ["ö"] = "Ö", ["ü"] = "Ü" }

  --- Zerlegt in einzelne Zeichen (Umlaute zaehlen als eins).
  function NAMES.chars(text)
    local out = {}
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = c end
    return out
  end

  --- "DANIEL" wird "Daniel", "LOLA-MAUS" wird "Lola-Maus".
  function NAMES.pretty(text)
    local out, first = {}, true
    for i, c in ipairs(NAMES.chars(text)) do
      out[i] = first and (UPPER[c] or c:upper()) or (LOWER[c] or c:lower())
      first = c == " " or c == "-"
    end
    return table.concat(out)
  end

  function NAMES.clean(text)
    local list = NAMES.chars((tostring(text or ""):gsub("[|;:,#%c]", "")))
    local name = table.concat(list, "", 1, math.min(#list, NAMES.MAX)):gsub("^%s+", ""):gsub("%s+$", "")
    if name ~= "" then G.KIT.keepWords(name) end
    return name
  end

  --- Einen Namen unter key1, key2, ... merken; liefert ihn so, wie er danach heisst.
  function NAMES.store(key, text)
    local name = NAMES.clean(NAMES.pretty(text))
    local list = NAMES.chars(name)
    for p = 1, PARTS do
      local v = 0
      for i = PER, 1, -1 do
        local c = list[(p - 1) * PER + i]
        v = v * 64 + (c and CODE[UPPER[c] or c:upper()] or c and CODE[c] or 0)
      end
      game.save_kv(key .. p, v)
    end
    return name
  end

  function NAMES.fetch(key)
    local out = {}
    for p = 1, PARTS do
      local v = game.load_kv(key .. p, 0)
      for _ = 1, PER do out[#out + 1] = CHARS[v % 64] or ""; v = v // 64 end
    end
    return NAMES.clean(NAMES.pretty(table.concat(out)))
  end

  function NAMES.save(text) NAMES.mine = NAMES.store("name", text) end
  function NAMES.load() NAMES.mine = NAMES.fetch("name") end
end
