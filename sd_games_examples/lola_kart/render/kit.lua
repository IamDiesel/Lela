-- Lola-Kart 3D · Baukasten fuer Menues und HUD: Schriften, runde Flaechen, Symbole, Spielerfarben
--
-- Setzt auf gfx.font / gfx.ftext / gfx.round / gfx.sprite_smooth auf (src/gui/game/GameUiKit.h). Eine aeltere
-- Engine kennt sie nicht; dann bleibt KIT.on falsch, und KIT zeichnet mit der alten Pixelschrift und Rechtecken.
--
--   KIT.load()                                    Schriften, Item-Symbole und Koepfe laden (einmal beim Start)
--   KIT.title(x, y, text, h, farbe, kontur, a)    kraeftige Schrift; h = Hoehe der Grossbuchstaben,
--   KIT.text(x, y, text, h, farbe, a)             a = 0 links, 0.5 mittig, 1 rechtsbuendig zu x
--   KIT.panel / KIT.button                        runde Flaeche, Knopf mit Unterkante
--   KIT.icon(item, x, y, g) / KIT.head(d, x, y, g)
--   KIT.choice(r, name, wert, focus)              Zeile "Name  ‹ Wert ›"
--   KIT.mark(x, y, g, an)                         runder Haken
--   KIT.tabs(namen, aktiv, focus, breite)         Schritt-Leiste oben; KIT.tabAt(x, y, anzahl, breite) = Treffer
--   KIT.backdrop(datei, abdunkeln)                unscharfes Hintergrundbild; KIT.freeBackdrop() gibt es frei
--   KIT.de(text)                                  ae/oe/ue/ss aus den Spieldaten als Umlaut
return function(G)
  local KIT = { on = false }
  G.KIT = KIT
  -- gfx hier nicht als lokale Variable merken: Bei weiteren Spielern (core/duo.lua) malt damit mal ihr Spiel, mal das des Geraets.
  local titleFont, textFont

  -- Je Startplatz eine Farbe: { Flaeche, dunkler Ton }
  local SLOT = { { 240, 74, 155, 168, 31, 102 }, { 248, 181, 24, 168, 106, 0 }, { 47, 180, 87, 20, 105, 47 },
                 { 63, 134, 251, 28, 71, 156 }, { 164, 92, 240, 92, 38, 158 }, { 20, 184, 176, 8, 98, 100 } }
  KIT.SLOT = {}

  -- Anzeigename und Farbe je Item; das Symbol liegt in sprites/item_<name>.png (tools/build_item_symbols.py)
  KIT.ITEMS = {
    boost = "Rakete", star = "Stern", yarn = "Wollknäuel", napf = "Futternapf", horn = "Hupe", shield = "Schild",
    chi_wave = "Chi-Stoß", book_turbo = "Zauberbuch", brick_trap = "Bausteine", soccer_shot = "Fußball",
    paci_wave = "Schnuller", bottle_boost = "Brei-Turbo", catnip_rush = "Katzenminze", fluff_shield = "Flausch-Schild",
    fake_box = "Köderbox", storm_cloud = "Gewitter", lasagna_turbo = "Lasagne", suck_vortex = "Saugwirbel",
    ice_trail = "Eisspur", snow_burst = "Schneeball",
    crab_trap = "Kneif-Krabbe", beach_ball = "Wasserball", tidal_wave = "Monsterwelle", swim_ring = "Flamingo-Reifen",
    lasso = "Woll-Lasso",
  }

  -- Die Daten schreiben ae/oe/ue/ss, weil die alte Pixelschrift nichts anderes kann. Namen von Mitspielern
  -- gehoeren nicht hier durch ("Samuel").
  local PAIR = { ae = "ä", oe = "ö", ue = "ü", Ae = "Ä", Oe = "Ö", Ue = "Ü", AE = "Ä", OE = "Ö", UE = "Ü" }
  local SHARP = { weiss = "weiß", Weiss = "Weiß", gross = "groß", Gross = "Groß", heiss = "heiß", Heiss = "Heiß",
    Spass = "Spaß", Strasse = "Straße", Fuss = "Fuß", Stoss = "Stoß", stoss = "stoß", schliess = "schließ",
    schiess = "schieß", suess = "süß", draussen = "draußen", ausser = "außer" }
  local KEEP = { zuerst = true, zuende = true, aktuell = true, manuell = true, Duell = true }
  local known = {}

  --- Woerter, die so bleiben, wie sie sind: Namen von Mitspielern.
  function KIT.keepWords(s)
    for word in s:gmatch("[%a\128-\255]+") do KEEP[word] = true end
  end

  function KIT.de(s)
    if not s then return "" end
    if not KIT.on then return s end
    local out = known[s]
    if out then return out end
    out = s:gsub("[%a\128-\255]+", function(word)
      if KEEP[word] then return word end
      for from, to in pairs(SHARP) do word = word:gsub(from, to) end
      -- "neue", "Quelle", "Knäuel": nach Vokal, Umlaut und q ist "ue" kein ü
      return (word:gsub("()([aouAOU][eE])", function(at, pair)
        local before = word:sub(at - 1, at - 1)
        if at > 1 and pair:find("[uU]") and before:find("[aeqAEQ\128-\255]") then return pair end
        return PAIR[pair]
      end))
    end)
    known[s] = out
    return out
  end
  KIT.name = KIT.de

  -- Ersatz fuer eine Engine ohne Schriften: alte Pixelschrift, eckige Flaechen, ungeglaettete Bilder
  local function useOldDrawing()
    local function scale(h) return h >= 12 and 2 or 1 end
    titleFont, textFont = 0, 0
    gfx.ftext = function(_, x, y, str, h, col) gfx.text(math.floor(x), math.floor(y), str, col, scale(h)) end
    gfx.ftext_width = function(_, str, h) return gfx.text_width(str, scale(h)) end
    gfx.round = function(x, y, w, h, _, col, alpha) gfx.rect_alpha(math.floor(x), math.floor(y), math.floor(w), math.floor(h), col, alpha or 255) end
    gfx.sprite_smooth = function(id, x, y, flip, k) gfx.sprite(id, math.floor(x), math.floor(y), flip or false, k or 1) end
  end

  function KIT.load()
    titleFont = gfx.font and gfx.font("data/font_title.lkf")
    textFont = titleFont and gfx.font("data/font_text.lkf")
    G.sprItems = {}
    for name in pairs(KIT.ITEMS) do G.sprItems[name] = gfx.load_sprite("sprites/item_" .. name .. ".png") end
    G.sprItems.roulette = gfx.load_sprite("sprites/item_roulette.png")
    KIT.on = textFont ~= nil
    if not KIT.on then useOldDrawing() end
    KIT.INK, KIT.WHITE, KIT.YELLOW = gfx.rgb(27, 31, 68), gfx.rgb(255, 255, 255), gfx.rgb(255, 210, 31)
    KIT.PANEL, KIT.AMBER_DK, KIT.SOFT = gfx.rgb(27, 27, 58), gfx.rgb(200, 146, 0), gfx.rgb(196, 202, 232)
    KIT.GREEN_DK, KIT.CARD = gfx.rgb(20, 105, 47), gfx.rgb(46, 47, 92)
    KIT.PINK, KIT.PINK_DK, KIT.RED, KIT.RED_DK = gfx.rgb(240, 74, 155), gfx.rgb(168, 31, 102), gfx.rgb(214, 58, 66), gfx.rgb(130, 24, 36)
    KIT.GREEN, KIT.BLUE = gfx.rgb(47, 180, 87), gfx.rgb(63, 134, 251)
    for i, c in ipairs(SLOT) do KIT.SLOT[i] = { fill = gfx.rgb(c[1], c[2], c[3]), dark = gfx.rgb(c[4], c[5], c[6]), rgb = c } end
    G.sprHeads = {}
    for d, drv in ipairs(G.DRIVERS) do G.sprHeads[d] = gfx.load_sprite("sprites/head_" .. drv.id .. ".png") end
  end

  function KIT.titleWidth(s, h) return gfx.ftext_width(titleFont, s, h) end
  function KIT.textWidth(s, h) return gfx.ftext_width(textFont, s, h) end

  --- grows: Die Groesse aendert sich laufend. Dann skaliert die Grafikeinheit, statt jede Groesse neu zu rechnen
  function KIT.title(x, y, s, h, col, outline, align, grows)
    if align and align > 0 then x = x - KIT.titleWidth(s, h) * align end
    gfx.ftext(titleFont, x, y, s, h, col, outline, grows)
  end

  function KIT.text(x, y, s, h, col, align)
    if align and align > 0 then x = x - KIT.textWidth(s, h) * align end
    gfx.ftext(textFont, x, y, s, h, col)
  end

  --- Kuerzt einen Text mit Auslassungspunkten auf die Breite w.
  function KIT.fit(s, h, w)
    if KIT.textWidth(s, h) <= w then return s end
    repeat
      local cut = utf8.offset(s, -1)
      s = s:sub(1, cut - 1)
    until s == "" or KIT.textWidth(s .. "…", h) <= w
    return s .. "…"
  end

  function KIT.panel(x, y, w, h, r, col, alpha) gfx.round(x, y, w, h, r, col, alpha) end

  --- Auswahlrahmen hinter dem Rechteck r, vor dessen Inhalt zeichnen. cols = Spielerfarben aller, die dort gerade
  --- stehen: zwei liegen ineinander, ab drei teilen sie sich den Rahmen von links nach rechts. Aussen eine weisse Kante.
  function KIT.ring(r, cols)
    local n, t = #cols, 3
    local function frame(g, col, w) gfx.round(r.x - g, r.y - g, (w or r.w) + 2 * g, r.h + 2 * g, 7 + g, col) end
    if n < 3 then
      frame(n * t + 1.2, KIT.WHITE)
      for i = n, 1, -1 do frame(i * t, cols[i]) end
      return
    end
    t = 4
    local part = (r.w + 2 * t) / n
    frame(t + 1.2, KIT.WHITE)
    frame(t, cols[n])
    frame(t, cols[1], part + 8)
    for i = 2, n - 1 do gfx.round(r.x - t + (i - 1) * part, r.y - t, part + (i < n - 1 and 1 or 0), r.h + 2 * t, 0, cols[i]) end
  end

  --- Knopf mit dunkler Unterkante; focus = vom Steuerkreuz angewaehlt: true oder die Farbe des Spielers
  function KIT.button(r, label, size, col, edge, textCol, focus)
    if focus == true then gfx.round(r.x - 3, r.y - 3, r.w + 6, r.h + 6, 10, KIT.WHITE) elseif focus then KIT.ring(r, { focus }) end
    gfx.round(r.x, r.y, r.w, r.h, 8, edge)
    gfx.round(r.x, r.y, r.w, r.h - 3, 8, col)
    KIT.title(r.x + r.w / 2, r.y + (r.h - 3 - size) / 2, label, size, textCol, nil, 0.5)
  end

  --- Runder Haken: on = gruen mit Haken, sonst leer
  function KIT.mark(x, y, size, on)
    KIT.panel(x - 1, y - 1, size + 2, size + 2, size / 2 + 1, KIT.WHITE)
    KIT.panel(x, y, size, size, size / 2, on and KIT.GREEN or KIT.INK)
    if not on then return end
    local u = size / 16
    for k = 0, 2 do
      gfx.line(x + 4 * u, y + (7 + k) * u, x + 7 * u, y + (10 + k) * u, KIT.WHITE)
      gfx.line(x + 7 * u, y + (10 + k) * u, x + 12 * u, y + (4 + k) * u, KIT.WHITE)
    end
  end

  --- "ULTRA-DRIFT!" wird "Ultra-Drift!" (Texte, die noch in Grossbuchstaben in den Spieldaten stehen).
  function KIT.cap(s)
    return (KIT.de(s):gsub("(%a)([%a\128-\255]*)", function(a, b) return a .. b:lower():gsub("Ä", "ä"):gsub("Ö", "ö"):gsub("Ü", "ü") end))
  end

  -- Ersatz fuer gfx.text und gfx.text_width mit denselben Werten: Stufe 1 klein, Stufe 2 gross
  local PX = { 7, 13, 20 }
  function KIT.px(x, y, s, col, scale) gfx.ftext(titleFont, x, y, KIT.de(s), PX[scale or 1], col) end
  function KIT.pxWidth(s, scale) return KIT.titleWidth(KIT.de(s), PX[scale or 1]) end

  function KIT.inside(r, x, y) return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h end

  --- Zeile zum Durchschalten: links der Name, rechts der Wert zwischen zwei Pfeilen.
  function KIT.choice(r, label, value, focus)
    if focus then KIT.panel(r.x - 2, r.y - 2, r.w + 4, r.h + 4, 8, KIT.WHITE) end
    KIT.panel(r.x, r.y, r.w, r.h, 7, focus and KIT.YELLOW or KIT.CARD)
    local col, y = focus and KIT.INK or KIT.WHITE, r.y + r.h / 2
    local lh = math.min(8, r.h * 0.32)
    KIT.text(r.x + 9, y - lh / 2, label, lh, focus and KIT.INK or KIT.SOFT)
    local x0 = r.x + (r.labelW or 78)
    local mid, h = (x0 + r.x + r.w) / 2, math.min(10, r.h * 0.36)
    while h > 5 and KIT.titleWidth(value, h) > r.x + r.w - x0 - 30 do h = h - 0.5 end
    KIT.title(x0 + 3, y - 5, "‹", 10, col)
    KIT.title(r.x + r.w - 8, y - 5, "›", 10, col, nil, 1)
    KIT.title(mid, y - h / 2, value, h, col, nil, 0.5)
  end

  --- Schritt-Leiste oben. focus = Nummer des angewaehlten Reiters (oder nil), col = Farbe seines Rahmens, sonst weiss.
  function KIT.tabRect(i, w) return { x = 12 + (i - 1) * (w + 8), y = 4, w = w, h = 22 } end
  function KIT.tab(i, name, active, w, solid)
    local r, act = KIT.tabRect(i, w), active == i
    KIT.panel(r.x, r.y, r.w, r.h, 8, act and KIT.YELLOW or KIT.PANEL, (act or solid) and 255 or 205)
    KIT.title(r.x + w / 2, 11, name, 8, act and KIT.INK or (i < active and KIT.WHITE or KIT.SOFT), nil, 0.5)
  end
  function KIT.tabs(names, active, focus, w, col)
    for i, nm in ipairs(names) do
      if focus == i and col then KIT.ring(KIT.tabRect(i, w), { col })
      elseif focus == i then KIT.panel(10 + (i - 1) * (w + 8), 2, w + 4, 26, 9, KIT.WHITE) end
      KIT.tab(i, nm, active, w, focus == i)
    end
  end

  function KIT.tabAt(x, y, count, w)
    if y > 29 then return nil end
    for i = 1, count do
      local x0 = 12 + (i - 1) * (w + 8)
      if x >= x0 and x <= x0 + w then return i end
    end
  end

  local back, backFile
  function KIT.freeBackdrop()
    if back then gfx.free_sprite(back) end
    back, backFile = nil, nil
  end

  --- Hintergrund ueber das ganze Bild; dim = 0..255 dunkelt ihn ab, damit Karten darauf ruhig wirken.
  function KIT.backdrop(file, dim)
    if backFile ~= file then
      KIT.freeBackdrop()
      back, backFile = gfx.load_sprite("sprites/" .. file .. ".png"), file
    end
    if back then gfx.sprite_smooth(back, 0, 0, false, 2) else gfx.gradient(14, 24, 46, 26, 44, 82) end
    if dim then gfx.rect_alpha(0, 0, G.W, G.H, KIT.INK, dim) end
  end

  function KIT.icon(item, x, y, size)
    local spr = G.sprItems and G.sprItems[item]
    if spr then gfx.sprite_smooth(spr, x, y, false, size / 64) end
  end

  function KIT.head(d, x, y, size)
    local spr = G.sprHeads and G.sprHeads[d]
    if spr then gfx.sprite_smooth(spr, x, y, false, size / 40) end
  end
end
