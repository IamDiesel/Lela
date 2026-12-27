-- Lola-Kart 3D · Pfotenparty: Baukasten fuer Menueseiten, die mit Finger und Controller gleich gut gehen
--
-- Eine Seite ist eine Liste von Knoepfen. Der Finger tippt sie an, das Steuerkreuz springt zum naechsten Knopf in der
-- gedrueckten Richtung, A drueckt ihn. Mehr muss eine Seite darueber nicht wissen.
--
--   PAGE.new{ items = fn, back = fn, more = fn, guests = fn }    more (Y) und guests duerfen fehlen
--     items() liefert { id, r = Rechteck, press = fn, draw = fn(r) }; ausserdem moeglich:
--       area = groessere Flaeche fuer den Finger (kleine Knoepfe darin zuerst nennen), turn = fn(-1 oder 1) fuer links/rechts,
--       idle = true: nur zu sehen, nicht fuer den ersten Spieler dieses Geraets
--     guests() liefert je weiterem Controller { p, slot, items, home }: was er druecken darf und wo er anfaengt
--   page.open(id)                                   oeffnen, Knopf id ist angewaehlt
--   page.update(dt, touches, conf, back) / page.draw() / page.focused(id) / page.hold()
--   page.guest(p, l, r, u, d, ok)                   Tasten eines weiteren Controllers p
--
-- Jeder Controller hat seinen eigenen Auswahlrahmen in seiner Spielerfarbe. Gelb heisst dagegen immer: so ist es eingestellt.
return function(G)
  local PARTY, KIT, MP = G.PARTY, G.KIT, G.MP
  local PAGE = {}
  PARTY.PAGE = PAGE

  --- Luecke zwischen zwei Strecken a..a+la und b..b+lb, 0 = sie ueberlappen sich
  local function gap(a, la, b, lb) return math.max(0, b - a - la, a - b - lb) end

  --- Naechster Knopf von r aus in Richtung (dx, dy): nah in der Richtung, quer dazu moeglichst auf gleicher Hoehe
  local function nearest(items, r, dx, dy)
    local best, bestD
    for _, it in ipairs(items) do
      local q = it.r
      local ox, oy = q.x + q.w / 2 - r.x - r.w / 2, q.y + q.h / 2 - r.y - r.h / 2
      local along = ox * dx + oy * dy
      local side = dx ~= 0 and gap(r.y, r.h, q.y, q.h) or gap(r.x, r.w, q.x, q.w)
      if not it.idle and along > 4 and (dx == 0 or side == 0) then
        local d = along + side * 3 + math.abs(dx ~= 0 and oy or ox) * 0.25
        if not bestD or d < bestD then best, bestD = it, d end
      end
    end
    return best
  end

  function PAGE.new(def)
    local page, focus, down = {}, nil, true
    local guestAt = {}                                   -- [Nummer des Controllers] = sein angewaehlter Knopf

    local function find(items, id)
      for _, it in ipairs(items) do if it.id == id and not it.idle then return it end end
    end

    --- Steuerkreuz ab Knopf at: links/rechts dreht an ihm, wenn er das kann, sonst geht es zum naechsten. Liefert den neuen.
    local function steer(items, at, l, r, u, d)
      if not (l or r or u or d) then return at end
      if (l or r) and at.turn then at.turn(r and 1 or -1); sfx.play("click") return at end
      local to = nearest(items, at.r, r and 1 or l and -1 or 0, d and 1 or u and -1 or 0)
      if to then sfx.play("click") end
      return to or at
    end

    --- Alle Auswahlrahmen: [Knopf] = Liste der Farben
    local function rings()
      local out = {}
      local function add(id, slot)
        out[id] = out[id] or {}
        table.insert(out[id], KIT.SLOT[slot].fill)
      end
      if focus then add(focus, MP.localLobbySlot()) end
      for _, g in ipairs(def.guests and def.guests() or {}) do add((find(g.items, guestAt[g.p.no]) or find(g.items, g.home)).id, g.slot) end
      return out
    end

    function page.open(id)
      focus, down, guestAt = id, true, {}
      MP.resetMenuNav(0.15)
    end
    --- Liegt etwas ueber der Seite? Dann darf der Finger, der es schliesst, hier nichts ausloesen.
    function page.hold() down = true end
    function page.focused(id) return focus == id end

    function page.update(dt, touches, conf, back)
      local items, more = def.items(), MP.pollMore()
      if #touches > 0 and not down then
        down = true
        for _, it in ipairs(items) do
          if not it.idle and KIT.inside(it.area or it.r, touches[1].x, touches[1].y) then focus = it.id; sfx.play("click"); it.press() return end
        end
      elseif #touches == 0 then down = false end
      local at = steer(items, find(items, focus) or items[#items], MP.pollMenuNav(dt))
      focus = at.id
      if conf then sfx.play("click"); at.press()
      elseif back then sfx.play("click"); def.back()
      elseif more and def.more then sfx.play("click"); def.more() end
    end

    function page.guest(p, l, r, u, d, ok)
      for _, g in ipairs(def.guests()) do
        if g.p == p then
          local at = steer(g.items, find(g.items, guestAt[p.no]) or find(g.items, g.home), l, r, u, d)
          guestAt[p.no] = at.id
          if ok then sfx.play("click"); at.press() end
        end
      end
    end

    function page.draw()
      local items, at = def.items(), rings()
      for _, it in ipairs(items) do if at[it.id] then KIT.ring(it.r, at[it.id]) end end
      for _, it in ipairs(items) do it.draw(it.r) end
    end
    return page
  end

  --- Fertiger Knopf fuer items(); look: nil = dunkel, "on" = gewaehlt, "go" = der gelbe Knopf nach vorn
  function PAGE.button(id, r, label, press, look, size)
    local lit = look ~= nil
    return { id = id, r = r, press = press, draw = function(q)
      KIT.button(q, label, size or look == "go" and 14 or 10, lit and KIT.YELLOW or KIT.CARD, lit and KIT.AMBER_DK or KIT.INK, lit and KIT.INK or KIT.WHITE)
    end }
  end
end
