--- Cleanup route (which items a station accepts is set in the station window):
--- Every leftover item needs a cleanup station that accepts it. Stations that have the item
--- entered explicitly come before "All items"/"All fluids"; if one station is not enough,
--- the train visits several one after the other. Among the suitable ones a path search
--- always takes the nearest reachable one.
local Fields = require("scripts.stations.fields")
local ServiceStops = require("scripts.trains.service-stops")

local CleanupRoute = {}

local MAX_STOPS = 4 -- no more stops (and path searches) per train

--- Leftover cargo as a list { kind, name, quality }.
local function wares_of(train)
  local wares = {}
  for _, item in pairs(train.get_contents()) do
    wares[#wares + 1] = { kind = "item", name = item.name, quality = item.quality }
  end
  for name in pairs(train.get_fluid_contents()) do
    wares[#wares + 1] = { kind = "fluid", name = name }
  end
  return wares
end

--- Stations from `candidates` (without those already used) that accept `ware`; `specific` = only
--- those entered explicitly.
local function accepting(candidates, used, ware, specific)
  local list = {}
  for _, candidate in ipairs(candidates) do
    if not used[candidate.stop.unit_number] then
      local ok, explicit = Fields.cleanup_accepts(candidate.config, ware.kind, ware.name)
      if ok and (explicit or not specific) then list[#list + 1] = candidate end
    end
  end
  return list
end

--- Route for the leftover cargo of the train. Returns a list { stop, wares } or nil and the first
--- item for which there is no suitable, free and reachable cleanup station.
function CleanupRoute.plan(train, network)
  local remaining = wares_of(train)
  if #remaining == 0 then return nil, nil end
  local candidates = ServiceStops.candidates(train, network, "cleanup")
  local route, used = {}, {}
  while #remaining > 0 do
    if #route >= MAX_STOPS then return nil, remaining[1] end
    -- first an item with an explicitly matching station, otherwise the first via "All …"
    local target, pool
    for _, ware in ipairs(remaining) do
      local specific = accepting(candidates, used, ware, true)
      if #specific > 0 then
        target, pool = ware, specific
        break
      end
    end
    if not target then
      target = remaining[1]
      pool = accepting(candidates, used, target, false)
    end
    local chosen = #pool > 0 and ServiceStops.nearest(train, pool) or nil
    if not chosen then return nil, target end
    used[chosen.stop.unit_number] = true
    local take, rest = {}, {}
    for _, ware in ipairs(remaining) do
      if Fields.cleanup_accepts(chosen.config, ware.kind, ware.name) then take[#take + 1] = ware else rest[#rest + 1] = ware end
    end
    route[#route + 1] = { stop = chosen.stop, wares = take }
    remaining = rest
  end
  return route, nil
end

--- Item as rich text for warnings.
function CleanupRoute.rich(ware)
  if not ware then return "?" end
  return "[" .. ware.kind .. "=" .. ware.name .. "]"
end

return CleanupRoute
