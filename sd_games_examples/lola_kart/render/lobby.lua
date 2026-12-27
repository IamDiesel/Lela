-- Lola-Kart 3D · WLAN-Lobby: Raum suchen, Startaufstellung, Rennen einstellen, Strecke
--
-- MP.lobbyStep: 1 = Raum suchen oder oeffnen, 2 = Startaufstellung (render/lobby_seats.lua), 3 = Rennen,
-- 4 = Strecke (render/track_picker.lua). Schritt 3 und 4 hat nur der Host. Die Bedienung steckt in
-- core/mp.lua (MP.updateLobby); wo getippt wird, beantwortet LOBBY.hit(schritt, x, y).
return function(G)
  local KIT, MP, PICK = G.KIT, G.MP, G.PICK
  local LOBBY = {}
  G.LOBBY = LOBBY
  local floor, sin = math.floor, math.sin
  local inside, de = KIT.inside, KIT.de

  -- Fokusnummern neben den Zeilen der Schritte: Reiter 101..104 und "Optionen" unten rechts
  LOBBY.TAB, LOBBY.OPTIONS = 100, 200
  local R_OPTIONS = { x = 540, y = 308, w = 88, h = 20 }

  -- Schritt 1: links vier Knoepfe (Fokus 1..4), rechts bis zu vier Raeume (Fokus 5..8)
  local ACTIONS = {
    { x = 12, y = 34,  w = 214, h = 62, label = "Raum öffnen", sub = "Andere treten bei dir bei" },
    { x = 12, y = 104, w = 214, h = 62, label = "Neu suchen",  sub = "Räume im WLAN finden" },
    { x = 12, y = 174, w = 214, h = 56, label = "Optionen",    sub = "Bild, Ton, Steuerung" },
    { x = 12, y = 238, w = 214, h = 56, label = "Zurück",      sub = "Zum Startbild" },
  }
  local function roomRect(i) return { x = 244, y = 60 + (i - 1) * 61, w = 376, h = 54 } end

  -- Schritt 3: vier Zeilen (Fokus 1..4), Zurueck (5), Weiter (6)
  LOBBY.SETUP = { "mode", PICK.TIER, PICK.AI, PICK.LAPS }
  local LABELS = { "Modus", "Tempo", "Gegner", "Runden" }
  local HINTS = { "Ein Rennen oder ein ganzer Cup", "Wie schnell die Karts fahren", "Wie gut der Computer fährt", "Automatisch passt zur Strecke" }
  local function setupRect(i) return { x = 24, y = 44 + (i - 1) * 50, w = 592, h = 42, labelW = 300 } end
  local R_BACK3 = { x = 24, y = 250, w = 180, h = 46 }
  local R_NEXT3 = { x = 214, y = 250, w = 402, h = 46 }

  local PARTY_TABS = { "‹ Verlassen", "1  Spieler", "2  Teams", "3  Spiel", "4  Strecken" }

  --- Namen der Reiter und ihre Breite
  function LOBBY.tabs()
    if MP.partyRoom then                                -- Pfotenparty: Alles nach "Spieler" zeichnet party/setup.lua
      if MP.role ~= "client" then return PARTY_TABS, 116.8 end
      if G.PARTY.teamChoices() > 0 then return { "‹ Verlassen", "Spieler", "Teams" }, 200 end
      return { "‹ Verlassen", "Spieler" }, 304
    end
    if MP.role == "client" then return { "1  Räume", "2  Startaufstellung" }, 304 end
    return { "1  Räume", "2  Startaufstellung", "3  Rennen", "4  Strecke" }, 148
  end

  --- Anzahl der Reiter, die man gerade betreten darf (beim Suchen nur der erste).
  function LOBBY.tabCount() return MP.role == "search" and 1 or #LOBBY.tabs() end

  --- Reiter oben unter dem Finger (nur Reiter, die man auch betreten darf).
  function LOBBY.tabAt(x, y)
    if MP.role ~= "host" and MP.role ~= "client" then return nil end
    local names, w = LOBBY.tabs()
    return KIT.tabAt(x, y, #names, w)
  end

  function LOBBY.onOptions(x, y) return x >= R_OPTIONS.x - 8 and y >= R_OPTIONS.y - 2 end

  --- Fokusnummer unter dem Finger und Richtung (Schritt 1 und 3; Schritt 2 uebernimmt SEATS, Schritt 4 PICK).
  function LOBBY.hit(step, x, y)
    if step == 1 then
      for i, r in ipairs(ACTIONS) do if inside(r, x, y) then return i end end
      for i = 1, math.min(4, #MP.getSortedFound()) do if inside(roomRect(i), x, y) then return 4 + i end end
    elseif step == 3 then
      for i = 1, 4 do if inside(setupRect(i), x, y) then return i, x < 460 and -1 or 1 end end
      if inside(R_BACK3, x, y) then return 5 end
      if inside(R_NEXT3, x, y) then return 6 end
    end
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

  local function drawSetup(f)
    KIT.panel(12, 34, 616, 270, 12, KIT.PANEL, 225)
    for i = 1, 4 do
      local r, id = setupRect(i), LOBBY.SETUP[i]
      local value = id == "mode" and (G.gameMode == "gp" and "Grand Prix" or "Einzelrennen") or PICK.valueOf(id)
      KIT.choice(r, LABELS[i], value, f == i)
      KIT.text(r.x + 92, r.y + r.h / 2 - 3, HINTS[i], 7, f == i and KIT.INK or KIT.SOFT)
    end
    KIT.button(R_BACK3, "Zurück", 12, KIT.CARD, KIT.INK, KIT.WHITE, f == 5)
    KIT.button(R_NEXT3, G.gameMode == "gp" and "Weiter zum Cup" or "Weiter zur Strecke", 16, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, f == 6)
  end

  function LOBBY.draw()
    local now, f, step = game.time(), MP.mpFocus or 1, MP.lobbyStep or 1
    if MP.role == "search" then step = 1
    elseif MP.role == "client" and step > 2 then step = 2 end
    if step == 2 then KIT.backdrop("ui_lobby") else KIT.backdrop("ui_start", 120) end
    local mine = step == 2 and KIT.SLOT[MP.localLobbySlot()].fill      -- im Raum hat jeder Spieler seine Farbe
    local names, w = LOBBY.tabs()
    KIT.tabs(names, step, f > LOBBY.TAB and f < LOBBY.OPTIONS and f - LOBBY.TAB or nil, w, mine)

    local hint = G.IN.hint("A  Auswählen   ·   B  Zurück   ·   Start  Optionen", "Enter  Auswählen   ·   Rücktaste  Zurück   ·   Esc  Optionen",
      "Antippen zum Auswählen")
    if step == 1 then drawSearch(f, now)
    elseif step == 2 then G.SEATS.draw(now) hint = nil      -- hat unten eigene Hinweise
    elseif step == 3 then drawSetup(f)
    else PICK.draw(f, "Alle starten!") end
    if hint and (MP.role == "host" or MP.role == "client") and G.pad2Hint then hint = G.pad2Hint end
    if hint then KIT.text(14, 314, hint, 7.5, KIT.WHITE) end
    local label = step == 2 and G.IN.hint("Start  Optionen", "Esc  Optionen", "Optionen") or "Optionen"      -- im Raum fuehrt kein Steuerkreuz dorthin
    KIT.button(R_OPTIONS, label, 8, KIT.CARD, KIT.INK, KIT.WHITE, f == LOBBY.OPTIONS and (mine or true))
  end
end
