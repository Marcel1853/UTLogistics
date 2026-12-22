--- Room in the train for a manifest. Locked slots (station value `locked_slots`) stay free per wagon **and
--- per item**: that is where an inserter drops what it still has in its hand (GitHub #6, #16). The
--- wagon filters (trains/wagon-filters.lua) give every item the same number of slots in every wagon, so
--- this calculates with the same rounded-up shares per wagon.
local Util = require("scripts.lib.util")

local Space = {}

--- Free slots for (more of) item `key` next to the manifest `manifest`. Can be negative.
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

--- Fill level of the wagons in percent: slots used by the manifest ÷ slots without the locked ones.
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
  -- several items with locked slots: for each item the rounded-up share per wagon counts (as above)
  local rounded = locked > 0 and goods > 1 and wagons > 0
  for i = 1, goods do used = used + (rounded and math.ceil(needs[i] / wagons) * wagons or needs[i]) end
  local usable = slots - wagons * locked * math.max(1, goods)
  return usable > 0 and used * 100 / usable or 0
end

return Space
