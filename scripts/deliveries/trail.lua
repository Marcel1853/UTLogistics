--- Kurzer Verlauf je Lieferung (angelegt, angekommen, nachgeladen, gesenkt, abgefahren) für /utl-log
--- (gui/report/train-log.lua). Hängt an der Lieferung selbst und verschwindet mit ihr; geschrieben wird nur bei
--- einem Schritt der Lieferung, nie je Tick. Texte englisch: sie landen in einem GitHub-Issue.
local Util = require("scripts.lib.util")

local Trail = {}

local SIZE = 12

--- Ware als kurzer Text: „iron-ore“ bzw. „iron-ore (rare)“.
function Trail.ware(key)
  local _, name, quality = Util.split_key(key)
  if quality ~= "normal" then return name .. " (" .. quality .. ")" end
  return name
end

--- Warenliste als Text, sortiert: „500 coal, 2000 iron-ore“.
function Trail.goods(goods)
  local keys = {}
  for key in pairs(goods) do keys[#keys + 1] = key end
  table.sort(keys)
  for i, key in ipairs(keys) do keys[i] = goods[key] .. " " .. Trail.ware(key) end
  return #keys > 0 and table.concat(keys, ", ") or "nothing"
end

--- Schritt merken. `goods` (optional) = Warenliste dazu. Ist der Verlauf voll, fällt der zweitälteste Schritt weg:
--- der erste (die Bestellung) bleibt immer stehen.
function Trail.add(delivery, what, goods)
  local trail = delivery.trail
  if not trail then
    trail = {}
    delivery.trail = trail
  end
  if #trail >= SIZE then table.remove(trail, 2) end
  trail[#trail + 1] = { tick = game.tick, text = goods and (what .. " " .. Trail.goods(goods)) or what }
end

return Trail
