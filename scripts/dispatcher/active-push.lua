--- Active provider (like the active provider chest): the station should become empty, even without
--- a request. Order of the destinations:
---   1. real requesters (normal requests, rank "empty first" – fields.lua)
---   2. storage up to the maximum stock ("fill up", storage-reader.lua)
---   3. cleanup stations that accept the item (this file)
--- The requests carry `only_active` – then only active providers are considered (select.lua).
--- Capped (UPS): at most ACTIVE_SCAN active providers per run, round-robin.
local Pause = require("scripts.dispatcher.pause")
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Networks = require("scripts.stations.networks")
local Deliveries = require("scripts.deliveries.deliveries")
local Fields = require("scripts.stations.fields")
local Util = require("scripts.lib.util")

local ActivePush = {}

local ACTIVE_SCAN = 10
local REST_TICKS = 5 * 3600 -- "fill up" a storage: stock unchanged for this long = a rest, no full load will follow
ActivePush.TIER_REQUEST, ActivePush.TIER_FILL, ActivePush.TIER_CLEANUP = 0, 1, 2

--- Nearest cleanup station for `key` that can be used from the active provider (same surface,
--- same team, linked network). Items entered explicitly come first.
local function cleanup_for(provider, key)
  local kind, name = Util.split_key(key)
  local p_stop = provider.stop
  local place = Networks.place(p_stop.surface_index, p_stop.force_index)
  local best, best_explicit, best_dist = nil, false, math.huge
  for unit in pairs(storage.service_stations.cleanup) do
    local station = Registry.get(unit)
    local stop = station and station.stop
    if station and station.config.mode == "cleanup" and stop and stop.valid and station.entity.valid
      and stop.surface_index == p_stop.surface_index and stop.force_index == p_stop.force_index
      and Networks.related(place, provider.config.network, station.config.network) then
      local ok, explicit = Fields.cleanup_accepts(station.config, kind, name)
      if ok then
        local dist = Util.dist2(stop.position, p_stop.position)
        if (explicit and not best_explicit) or (explicit == best_explicit and dist < best_dist) then
          best, best_explicit, best_dist = station, explicit, dist
        end
      end
    end
  end
  return best
end

--- Smallest amount a trip from `provider` is worthwhile for. Active provider: its own provide threshold instead of the
--- request threshold of the requester, otherwise a small rest would stay there forever (GitHub #28). Filling up a storage
--- is not urgent: full loads as long as the stock still changes, the rest only afterwards.
function ActivePush.minimum(request, provider)
  local cfg = provider.config
  if not Fields.is_active(cfg) then return request.minimum end
  if request.tier == ActivePush.TIER_FILL and game.tick - (provider.changed or 0) < REST_TICKS then
    return request.minimum
  end
  return math.min(request.minimum, Reader.threshold(cfg.provide_threshold, cfg.provide_stack_threshold, request.key))
end

--- Append requests "off to the cleanup" for the items of active providers to `list`.
--- `peek` = true: do not advance the round-robin pointer (follow-up trip).
function ActivePush.collect(list, peek)
  local dispatch = storage.dispatch
  local active = dispatch.active
  if not active or next(active) == nil then return end
  local unit = dispatch.active_cursor
  if unit and not active[unit] then unit = nil end
  local seen = {} -- only one request per cleanup station and item
  for _ = 1, ACTIVE_SCAN do
    unit = next(active, unit)
    if not unit then break end
    local provider = Registry.get(unit)
    if not (provider and provider.stop and provider.stop.valid and Fields.is_active(provider.config)) then
      active[unit] = nil
    elseif Pause.station(provider) then
      -- paused: do not push anything to the cleanup (GitHub #10)
    else
      for key, amount in pairs(provider.provide) do
        local available = amount - Deliveries.outgoing(unit, key)
        if available > 0 then
          local target = cleanup_for(provider, key)
          local id = target and (target.unit .. "|" .. key) or nil
          if target and id and not seen[id] then
            seen[id] = true
            list[#list + 1] = { station = target, key = key, need = available, minimum = 1,
              priority = target.config.request_priority, only_active = true,
              tier = ActivePush.TIER_CLEANUP, since = game.tick }
          end
        end
      end
    end
  end
  if not peek then dispatch.active_cursor = unit end
end

return ActivePush
