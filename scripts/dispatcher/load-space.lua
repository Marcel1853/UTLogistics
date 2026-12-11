--- Platz im Zug für eine Ladeliste. Gesperrte Slots (Stationswert `locked_slots`) bleiben je Wagen **und
--- je Ware** frei: dort legt ein Greifarm ab, was er noch in der Hand hat (GitHub #6, #16). Die
--- Wagenfilter (trains/wagon-filters.lua) geben jeder Ware in jedem Wagen gleich viele Slots, deshalb
--- wird hier mit denselben aufgerundeten Anteilen je Wagen gerechnet.
local Util = require("scripts.lib.util")

local Space = {}

--- Freie Slots für (weitere) Ware `key` neben der Ladeliste `manifest`. Kann negativ sein.
function Space.free_slots(slots, wagons, manifest, key, locked)
  local used, others_share, own, goods = 0, 0, 0, 0
  for other, amount in pairs(manifest) do
    local size = Util.stack_size(other)
    if size then
      local need = math.ceil(amount / size)
      used = used + need
      if other == key then own = need else
        goods = goods + 1
        if wagons > 0 then others_share = others_share + math.ceil(need / wagons) end
      end
    end
  end
  locked = locked or 0
  if locked <= 0 or goods == 0 or wagons <= 0 then return slots - wagons * locked - used end
  local per_wagon = math.floor(slots / wagons) - others_share - (goods + 1) * locked
  return per_wagon * wagons - own
end

--- Füllgrad der Wagen in Prozent: belegte Slots der Ladeliste ÷ Slots ohne die gesperrten.
function Space.filled_percent(slots, wagons, manifest, locked)
  local used, goods = 0, 0
  local needs = {}
  for key, amount in pairs(manifest) do
    local size = Util.stack_size(key)
    if size then
      goods = goods + 1
      needs[goods] = math.ceil(amount / size)
    end
  end
  locked = locked or 0
  -- mehrere Waren mit gesperrten Slots: je Ware zählt der aufgerundete Anteil je Wagen (wie oben)
  local rounded = locked > 0 and goods > 1 and wagons > 0
  for i = 1, goods do used = used + (rounded and math.ceil(needs[i] / wagons) * wagons or needs[i]) end
  local usable = slots - wagons * locked * math.max(1, goods)
  return usable > 0 and used * 100 / usable or 0
end

return Space
