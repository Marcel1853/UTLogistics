--- Why is a request waiting? For every requester and item the dispatcher remembers the last reason why no
--- delivery was created; the station window shows it ("Why is no train coming?").
--- storage.dispatch.why[unit][key] = { reason = "...", tick = n, a = ..., b = ..., c = ... }
--- Reasons: no_train, no_provider, below, unreachable, min_load, no_fit, requester_full.
--- Costs only one assignment into an existing table per attempt.
local Why = {}

local FRESH = 7200 -- this long a reason counts as current (2 minutes)

local function map()
  local dispatch = storage.dispatch
  dispatch.why = dispatch.why or {}
  return dispatch.why
end

--- Remember a reason. `a`, `b`, `c` = additional details for the text (name, amount, threshold …).
function Why.set(unit, key, reason, a, b, c)
  local all = map()
  local by_key = all[unit]
  if not by_key then
    by_key = {}
    all[unit] = by_key
  end
  local entry = by_key[key]
  if not entry then
    entry = {}
    by_key[key] = entry
  end
  entry.reason, entry.tick, entry.a, entry.b, entry.c = reason, game.tick, a, b, c
end

--- Delete a reason (request served).
function Why.clear(unit, key)
  local by_key = map()[unit]
  if not by_key then return end
  by_key[key] = nil
  if next(by_key) == nil then map()[unit] = nil end
end

--- Current reasons of a requester: list { key, reason, a, b, c }, only items it still requests.
function Why.list(station)
  local by_key = map()[station.unit]
  local list = {}
  if not by_key then return list end
  local now = game.tick
  for key, entry in pairs(by_key) do
    if now - entry.tick <= FRESH and station.request[key] then
      list[#list + 1] = { key = key, reason = entry.reason, a = entry.a, b = entry.b, c = entry.c, tick = entry.tick }
    end
  end
  table.sort(list, function(x, y) return x.key < y.key end)
  return list
end

--- Clean up (rare, heartbeat): old entries and entries of removed stations.
function Why.sweep()
  local now = game.tick
  local by_unit = storage.stations.by_unit
  for unit, by_key in pairs(map()) do
    if not by_unit[unit] then
      map()[unit] = nil
    else
      for key, entry in pairs(by_key) do
        if now - entry.tick > 5 * FRESH then by_key[key] = nil end
      end
      if next(by_key) == nil then map()[unit] = nil end
    end
  end
end

return Why
