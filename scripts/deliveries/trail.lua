--- Short history per delivery (created, arrived, topped up, lowered, left) for /utl-log
--- (gui/report/train-log.lua). It is attached to the delivery itself and disappears with it; it is only written on
--- a step of the delivery, never per tick. The texts are English because they end up in a GitHub issue.
local Util = require("scripts.lib.util")

local Trail = {}

local SIZE = 12

--- Item as a short text: "iron-ore" or "iron-ore (rare)".
function Trail.ware(key)
  local _, name, quality = Util.split_key(key)
  if quality ~= "normal" then return name .. " (" .. quality .. ")" end
  return name
end

--- List of items as text, sorted: "500 coal, 2000 iron-ore".
function Trail.goods(goods)
  local keys = {}
  for key in pairs(goods) do keys[#keys + 1] = key end
  table.sort(keys)
  for i, key in ipairs(keys) do keys[i] = goods[key] .. " " .. Trail.ware(key) end
  return #keys > 0 and table.concat(keys, ", ") or "nothing"
end

--- Remember a step. `goods` (optional) = list of items for it. If the history is full, the second oldest step is
--- dropped: the first one (the order) always stays.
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
