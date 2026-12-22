--- Storage: supply and demand from the stock and the limits per item.
---
---   Stock:  0 ──── minimum ═══════════════════ ∞
---           requests       offers (like a normal provider –
---           up to maximum  if the storage is closer to the requester, it wins)
---
--- * Below the minimum: request = maximum − stock (fill up to the maximum, not only to the minimum –
---   otherwise it fills up in many small trips just above the limit).
--- * Supply = stock − minimum, ranked the same as normal providers: a storage
---   is a buffer for short ways – with the same amount the closer one wins.
--- * Items without limits (e.g. accepted leftover cargo): offer all of it, rank "reserve".
--- * Between minimum and maximum: "fill up" = maximum − stock – only from active providers
---   (switch at the provider, like the active provider chest: the station should become empty).
--- No pushing back and forth between two storages: only what is above the minimum is offered,
--- and requests are only made below the minimum – cargo moves at most once from "too much" to "too little".
--- The general provide/request thresholds do not apply here: minimum and maximum are the
--- thresholds the player sets on purpose (with the defaults a storage with a maximum of
--- 800 would silently do nothing). Tiny trips are still prevented by the threshold of the requester.
local Util = require("scripts.lib.util")
local Fields = require("scripts.stations.fields")

local StorageReader = {}

local signal_key = Util.signal_key

--- Calculate new tables. `net` = stock per item (without request slots), `enabled` =
--- map switch. Returns supply, demand, rank and fill up (only from active providers).
function StorageReader.compute(net, cfg, enabled)
  local provide, request, rank, fill = {}, {}, {}, {}
  if not enabled then return provide, request, rank, fill end
  local limited = {}
  for _, limit in pairs(cfg.storage.limits) do
    local key = limit.signal and signal_key(limit.signal)
    if key then
      limited[key] = true
      local stock = math.max(0, net[key] or 0)
      local min = math.max(0, limit.min or 0)
      local max = math.max(min, limit.max or 0)
      if stock < min and max > stock then
        request[key] = max - stock
      elseif max > stock then
        fill[key] = max - stock
      end
      local spare = stock - min
      if spare > 0 then
        provide[key] = spare
        rank[key] = Fields.RANK_NORMAL
      end
    end
  end
  for key, n in pairs(net) do
    if not limited[key] and n > 0 then
      provide[key] = n
      rank[key] = Fields.RANK_RESERVE
    end
  end
  return provide, request, rank, fill
end

local function same(a, b)
  for key, value in pairs(a) do
    if b[key] ~= value then return false end
  end
  for key in pairs(b) do
    if a[key] == nil then return false end
  end
  return true
end

local function count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

--- Evaluate the station again; swap tables only on a change and mark it for the dispatcher.
function StorageReader.apply(station, net, cfg)
  local enabled = storage.cfg.storage_enabled ~= false
  local provide, request, rank, fill = StorageReader.compute(net, cfg, enabled)
  -- remember the stock (for the network combinator, mode "storage stock")
  local stock = {}
  for key, n in pairs(net) do
    if n > 0 then stock[key] = n end
  end
  if same(provide, station.provide) and same(request, station.request) and same(rank, station.provide_rank or {})
    and same(stock, station.stock or {}) and same(fill, station.fill or {}) then
    return
  end
  station.provide, station.provide_count = provide, count(provide)
  station.request, station.request_count = request, count(request)
  station.provide_rank = rank
  station.fill = fill
  station.stock = stock
  station.version = station.version + 1
  storage.stations.dirty[station.unit] = true
end

return StorageReader
