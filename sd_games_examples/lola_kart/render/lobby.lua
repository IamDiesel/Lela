-- Lola-Kart 3D · Raum im WLAN suchen oder oeffnen
--
-- Das ist der Bildschirm hinter "Gemeinsam". Ist man in einem Raum, zeichnet core/flow.lua. Die Bedienung steckt in
-- core/mp.lua (MP.updateLobby); wo getippt wird, beantwortet LOBBY.hit(x, y).
return function(G)
  local KIT, MP, PICK = G.KIT, G.MP, G.PICK
  local LOBBY = {}
  G.LOBBY = LOBBY
  local floor, sin = math.floor, math.sin
  local inside, de = KIT.inside, KIT.de

  LOBBY.OPTIONS = 200                                  -- Fokusnummer von "Optionen" unten rechts
  local R_OPTIONS = { x = 540, y = 308, w = 88, h = 20 }

  -- Links vier Knoepfe (Fokus 1..4), rechts bis zu vier Raeume (Fokus 5..8)
  local ACTIONS = {
    { x = 12, y = 34,  w = 214, h = 62, label = "Raum öffnen", sub = "Andere treten bei dir bei" },
    { x = 12, y = 104, w = 214, h = 62, label = "Neu suchen",  sub = "Räume im WLAN finden" },
    { x = 12, y = 174, w = 214, h = 56, label = "Optionen",    sub = "Bild, Ton, Steuerung" },
    { x = 12, y = 238, w = 214, h = 56, label = "Zurück",      sub = "Zum Startbild" },
  }
  local function roomRect(i) return { x = 244, y = 60 + (i - 1) * 61, w = 376, h = 54 } end

  --- Reiter im Raum unter dem Finger
  function LOBBY.tabAt(x, y)
    local names, w = G.FLOW.tabs()
    return KIT.tabAt(x, y, #names, w)
  end

  function LOBBY.onOptions(x, y) return x >= R_OPTIONS.x - 8 and y >= R_OPTIONS.y - 2 end

  --- Fokusnummer unter dem Finger
  function LOBBY.hit(x, y)
    for i, r in ipairs(ACTIONS) do if inside(r, x, y) then return i end end
    for i = 1, math.min(4, #MP.getSortedFound()) do if inside(roomRect(i), x, y) then return 4 + i end end
  end

  local function drawSearch(f, now)
    local colors = { { KIT.YELLOW, KIT.AMBER_DK, KIT.INK }, { KIT.BLUE, KIT.INK, KIT.WHITE }, { KIT.PANEL, KIT.INK, KIT.WHITE }, { KIT.PANEL, KIT.INK, KIT.WHITE } }
    for i, r in ipairs(ACTIONS) do
      local c = colors[i]
      if f == i then KIT.panel(r.x - 3, r.y - 3, r.w + 6, r.h + 6, 12, KIT.WHITE) end
      KIT.panel(r.x, r.y, r.w, r.h, 10, c[2])
      KIT.panel(r.x, r.y, r.w, r.h - 4, 10, c[1])
      KIT.title(r.x + 16, r.y + r.h / 2 - 16, r.label, 14, c[3])
      KIT.text(r.x + 16, r.y + r.h / 2 + 6, r.sub, 7.5, c[3])
    end

    KIT.panel(236, 34, 392, 270, 12, KIT.PANEL, 225)
    local ip = net and net.local_ip and net.local_ip() or ""
    KIT.title(248, 43, "Räume in deinem WLAN", 10, KIT.YELLOW)
    KIT.text(618, 44, ip ~= "" and ip or "kein WLAN", 7, ip ~= "" and KIT.SOFT or KIT.PINK, 1)
    local list = MP.getSortedFound()
    for i = 1, math.min(4, #list) do
      local h, r, foc = list[i], roomRect(i), f == 4 + i
      if foc then KIT.panel(r.x - 3, r.y - 3, r.w + 6, r.h + 6, 12, KIT.WHITE) end
      KIT.panel(r.x, r.y, r.w, r.h, 10, foc and KIT.YELLOW or KIT.GREEN)
      local col = foc and KIT.INK or KIT.WHITE
      local tr = G.TRACKS[h.tr]
      if tr then PICK.thumb(h.tr, r.x + 6, r.y + 6, 92) end
      KIT.title(r.x + 108, r.y + 12, KIT.fit(h.name, 12, 180), 12, col)
      KIT.text(r.x + 108, r.y + 33, tr and de(tr.name) or "", 7.5, col)
      KIT.title(r.x + r.w - 12, r.y + 12, h.humans .. " von 6", 11, col, nil, 1)
      KIT.text(r.x + r.w - 12, r.y + 33, "Beitreten ›", 7.5, col, 1)
    end
    if #list > 0 then return end
    -- Noch nichts gefunden: der eigene Fahrer dreht so lange seine Runden
    KIT.title(432, 84, "Suche" .. string.rep(".", 1 + floor(now * 2) % 3), 16, KIT.WHITE, nil, 0.5)
    KIT.text(432, 112, "Öffne am anderen Gerät „Gemeinsam“ und dort einen Raum,", 7.5, KIT.SOFT, 0.5)
    KIT.text(432, 125, "oder öffne links selbst einen.", 7.5, KIT.SOFT, 0.5)
    local span = 296
    local p = (now * 70) % (span * 2)
    local right = p < span
    local x = 284 + (right and p or span * 2 - p)
    KIT.panel(248, 266, 368, 4, 2, KIT.CARD)
    G.drawModularKart2D(1, G.selDriver, x, 272 + sin(now * 14) * 0.7, 1.05, 0, G.H, "side", not right, 0)
  end

  function LOBBY.drawOptions(focus)
    KIT.button(R_OPTIONS, G.FLOW.on() and G.IN.hint("Start  Optionen", "Esc  Optionen", "Optionen") or "Optionen", 8, KIT.CARD, KIT.INK, KIT.WHITE, focus)
  end

  function LOBBY.draw()
    local now, f = game.time(), MP.mpFocus or 1
    if G.FLOW.on() then G.FLOW.draw(now) return end
    KIT.backdrop("ui_start", 120)
    KIT.title(14, 9, "Gemeinsam", 14, KIT.YELLOW, KIT.INK)
    drawSearch(f, now)
    KIT.text(14, 314, G.IN.hint("A  Auswählen   ·   B  Zurück   ·   Start  Optionen", "Enter  Auswählen   ·   Rücktaste  Zurück   ·   Esc  Optionen",
      "Antippen zum Auswählen"), 7.5, KIT.WHITE)
    LOBBY.drawOptions(f == LOBBY.OPTIONS)
  end
end
