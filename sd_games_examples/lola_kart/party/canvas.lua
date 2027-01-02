-- Lola-Kart 3D · Pfotenparty: Zeichenflaeche fuer Minispiele
--
-- Jedes Minispiel zeichnet in gedachten 160 x 100 Punkten. Der Stift rechnet das in den Kasten des Spielers um,
-- egal ob der den ganzen Bildschirm fuellt oder nur eines von sechs Fernsehbildern. Flaechen werden am Kasten
-- abgeschnitten; Koepfe und Texte, die herausragen wuerden, fallen weg (die Engine kann Bilder nicht beschneiden).
--
--   local pen = PARTY.pen(box)            box = { x, y, w, h } in Bildschirmpunkten
--   pen.round(x, y, w, h, r, farbe, alpha)  pen.dot(x, y, r, farbe)  pen.line(x1, y1, x2, y2, dicke, farbe)
--   pen.head(fahrer, x, y, groesse)         pen.title / pen.text(x, y, text, hoehe, farbe, align)
return function(G)
  local PARTY = G.PARTY
  local KIT = G.KIT
  local VW, VH = 160, 100
  PARTY.VW, PARTY.VH = VW, VH

  --- vw, vh, left, top: anderer Ausschnitt als 160 x 100 ab 0, zum Beispiel fuer eine groessere Arena
  function PARTY.pen(box, vw, vh, left, top)
    vw, vh = vw or VW, vh or VH
    local k = math.min(box.w / vw, box.h / vh)
    local ox, oy = box.x + (box.w - vw * k) / 2 - (left or 0) * k, box.y + (box.h - vh * k) / 2 - (top or 0) * k
    local x0, y0, x1, y1 = box.x, box.y, box.x + box.w, box.y + box.h
    local pen = { k = k, box = box }
    -- sichtbarer Bereich in gedachten Punkten, etwas groesser als 160 x 100, wenn der Kasten breiter ist
    pen.left, pen.right, pen.top, pen.bottom = (x0 - ox) / k, (x1 - ox) / k, (y0 - oy) / k, (y1 - oy) / k

    function pen.round(x, y, w, h, r, col, alpha)
      local ax, ay = math.max(x0, ox + x * k), math.max(y0, oy + y * k)
      local bx, by = math.min(x1, ox + (x + w) * k), math.min(y1, oy + (y + h) * k)
      if bx - ax < 1 or by - ay < 1 then return end
      gfx.round(ax, ay, bx - ax, by - ay, math.min(r * k, (bx - ax) / 2, (by - ay) / 2), col, alpha or 255)
    end

    function pen.dot(x, y, r, col, alpha) pen.round(x - r, y - r, 2 * r, 2 * r, r, col, alpha) end

    --- Dicke Linie aus Punkten; fuer kurze Striche wie Schwaenze und Schnurrhaare.
    function pen.line(ax, ay, bx, by, thick, col)
      local n = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / (thick * 0.5)))
      for i = 0, n do pen.dot(ax + (bx - ax) * i / n, ay + (by - ay) * i / n, thick / 2, col) end
    end

    function pen.fits(x, y, w, h)
      return ox + x * k >= x0 and oy + y * k >= y0 and ox + (x + w) * k <= x1 and oy + (y + h) * k <= y1
    end

    --- Kopf mittig auf (x, y)
    function pen.head(drv, x, y, size)
      if pen.fits(x - size / 2, y - size / 2, size, size) then
        KIT.head(drv, ox + (x - size / 2) * k, oy + (y - size / 2) * k, size * k)
      end
    end

    --- Bild mittig auf (x, y), width breit. In kleinen Kaesten faellt ein Bild weg, das ueber den Rand ragt (false).
    function pen.image(id, x, y, width, flip)
      local w, h = gfx.sprite_size(id)
      if w == 0 then return false end
      local s = width / w
      if box.w < G.W - 1 and not pen.fits(x - width / 2, y - h * s / 2, width, h * s) then return false end
      gfx.sprite_smooth(id, ox + (x - width / 2) * k, oy + (y - h * s / 2) * k, flip or false, s * k)
      return true
    end

    function pen.title(x, y, s, h, col, outline, align, grows) KIT.title(ox + x * k, oy + y * k, s, h * k, col, outline, align, grows) end
    function pen.text(x, y, s, h, col, align) KIT.text(ox + x * k, oy + y * k, s, h * k, col, align) end
    return pen
  end

  -- Farben der Minispiele, erst nach KIT.load() verfuegbar
  local col
  function PARTY.colors()
    if col then return col end
    local rgb = gfx.rgb
    col = {
      ink = rgb(27, 31, 68), white = rgb(255, 255, 255), yellow = rgb(255, 210, 31), green = rgb(47, 180, 87),
      red = rgb(214, 58, 66), pink = rgb(240, 74, 155), sky = rgb(142, 208, 245), cloud = rgb(224, 243, 252),
      rope = rgb(222, 186, 132), ropeDk = rgb(190, 148, 94), plush = rgb(168, 122, 214), plushDk = rgb(126, 84, 172),
      wall = rgb(255, 226, 186), wallDk = rgb(246, 205, 154), wood = rgb(178, 118, 70), woodDk = rgb(138, 86, 48),
      woodLt = rgb(204, 146, 94), tin = rgb(206, 214, 224), tinDk = rgb(150, 162, 178), tinIn = rgb(236, 240, 245),
      fish = rgb(250, 150, 110), night = rgb(44, 40, 92), nightDk = rgb(32, 28, 70), brick = rgb(92, 72, 138),
      orange = rgb(244, 138, 42), orangeDk = rgb(196, 94, 20), cream = rgb(255, 236, 206), lamp = rgb(255, 232, 150),
      mat = rgb(196, 60, 84), matDk = rgb(150, 38, 60), cloth = rgb(250, 250, 246), clothDk = rgb(226, 90, 100),
      floor = rgb(120, 170, 150), floorDk = rgb(104, 152, 134), shadow = rgb(60, 40, 40),
    }
    return col
  end
end
