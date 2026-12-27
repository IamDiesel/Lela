-- Lola-Kart 3D · Mehrere Spieler hinter einer IP-Adresse
--
-- Spielen an einem Handy mehrere Controller mit, melden sie sich beim Gastgeber einzeln an, teilen sich aber die
-- Leitung. Ihre Pakete tragen vorn "L#nummer|". Beim Gastgeber wird daraus eine eigene Adresse "ip#nummer", an die er
-- wie gewohnt antwortet. Beim Mitspieler landen die Antworten ueber SEATNET.onSeat beim richtigen Controller.
return function(G)
  local SEATNET = {}
  G.SEATNET = SEATNET
  if not (net and net.recv) then return end
  local real = net

  --- Paket eines weiteren Controllers an den Gastgeber.
  function SEATNET.sendAs(seat, ip, port, msg) return real.send(ip, port, "L#" .. seat .. "|" .. msg) end

  net = setmetatable({
    send = function(ip, port, msg)
      local base, seat = ip:match("^(.-)#(%d)$")
      if base then return SEATNET.sendAs(seat, base, port, msg) end
      return real.send(ip, port, msg)
    end,
    recv = function()
      while true do
        local msg, ip, port = real.recv()
        if not msg then return nil end
        local seat, body = msg:match("^L#(%d)|(.*)$")
        if not seat then return msg, ip, port end
        if G.MP.role == "host" then return body, ip .. "#" .. seat, port end
        if SEATNET.onSeat then SEATNET.onSeat(tonumber(seat), body) end
      end
    end,
  }, { __index = real })
end
