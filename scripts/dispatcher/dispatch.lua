--- Dispatcher: connects demand with supply and a free train.
---
--- Hard cap per run (UPS): at most `max_deliveries` new deliveries, and only a few
--- providers/trains per request – the selection itself is in `select.lua`, the warnings in
--- `no-train-alerts.lua`.
---
--- Selection (goal: few trains, full loads):
---   Requests:   higher requester priority first.
---   Providers:  higher provider priority, then larger deliverable amount, then closer to the requester.
---   Train:      more cargo per trip first, then closer to the provider; reachable according to the path search.
local Deliveries = require("scripts.deliveries.deliveries")
local Networks = require("scripts.stations.networks")
local Depot = require("scripts.trains.depot")
local Index = require("scripts.dispatcher.index")
local Util = require("scripts.lib.util")
local Reach = require("scripts.dispatcher.reach")
local Fuel = require("scripts.trains.fuel")
local Select = require("scripts.dispatcher.select")
local Warn = require("scripts.dispatcher.no-train-alerts")
local TopUp = require("scripts.dispatcher.top-up")
local Held = require("scripts.trains.held")
local Log = require("scripts.lib.log")
local TrainFilter = require("scripts.api.train-filter")
local Why = require("scripts.dispatcher.why")
local Pause = require("scripts.dispatcher.pause")

local Dispatch = {}

local dist2 = Util.dist2

--- Collective warning per network (heartbeat task).
Dispatch.starving_alerts = Warn.starving_alerts

--- Detour via `b` in percent of the direct distance a → r (straight line, no path search).
local function detour_percent(a, b, r)
  local direct = math.sqrt(dist2(a, r))
  local via = math.sqrt(dist2(a, b)) + math.sqrt(dist2(b, r))
  if direct < 1 then return via < 1 and 0 or math.huge end
  return (via - direct) * 100 / direct
end

--- Second provider (map value "utl-multi-pickup"): if `first` does not cover the demand, take the
--- next best provider on the same side (not behind an elevator) for the rest – only
--- if the detour is at most "utl-multi-pickup-detour" percent (0 = does not matter).
local function second_provider(request, providers, first)
  if not storage.cfg.multi_pickup or first.via or first.amount >= request.need then return nil end
  local limit = storage.cfg.multi_pickup_detour or 50
  local a, r = first.station.stop.position, request.station.stop.position
  for _, other in ipairs(providers) do
    if other ~= first and not other.via
      and (limit <= 0 or detour_percent(a, other.station.stop.position, r) <= limit) then
      return other
    end
  end
  return nil
end

local function try_request(request)
  -- Not a single free train in the network: do not look for providers (saves most of the time in
  -- continuous operation). Only keep track of the waiting time for the warning; a provider for the
  -- text is only looked up when a warning would be raised.
  if #Select.pools_for(request.station) == 0 then
    if request.only_active then return false end -- Emptying active providers: no warning
    local unit, key = request.station.unit, request.key
    if Deliveries.incoming(unit, key) > 0 then
      Warn.waiting_since(unit, key, true)
      return false
    end
    -- does anyone offer this item at all? Otherwise "no provider" is the right reason, not "no train"
    local offered = storage.dispatch.providers[key]
    Why.set(unit, key, (offered and next(offered)) and "no_train" or "no_provider", request.station.config.network)
    if game.tick - Warn.waiting_since(unit, key) < storage.cfg.alert_no_train_minutes * 3600 then return false end
    local providers = Select.providers(request)
    if providers and #providers > 0 then Warn.no_train(request, providers[1], false) end
    return false
  end
  local providers = Select.providers(request)
  if not providers or #providers == 0 then
    if not request.only_active then Why.set(request.station.unit, request.key, "no_provider", request.station.config.network) end
    return false
  end
  local rest = false -- a small rest was left out because of the minimum load
  local below, unreachable = 0, nil -- Reasons for having no train, for a more precise warning
  local tried = math.min(#providers, Select.PROVIDER_TRIES)
  for i = 1, tried do
    local provider = providers[i]
    local second = second_provider(request, providers, provider)
    local wanted = provider.amount + (second and math.min(second.amount, request.need - provider.amount) or 0)
    local record, amount, later, fuel_stop, reason, where = Select.train(request, provider, wanted)
    if reason == "below_threshold" then below = below + 1 end
    if reason == "unreachable" then unreachable = unreachable or where end
    if later then return false, true end -- continue in the next run, no warning
    local pickup = nil
    if record and second and amount > provider.amount then
      -- Rest from the second provider if the train can reach it; otherwise only the first (if that is worthwhile)
      -- Path depot → second provider, first → second and second → requester (each cached)
      local p2 = second.station.stop
      local ok ---@type boolean?
      ok = Select.length_ok(second.station.config, record.length) -- train length at the second stop as well
      if ok then ok = Reach.check(record.train, record.stop, p2) end
      if ok then ok = Reach.between(record.train, provider.station.stop, p2) end
      if ok then ok = Reach.between(record.train, p2, request.station.stop) end
      if ok == nil then return false, true end -- Search budget used up: continue in the next run
      if ok then
        pickup = { station = second.station, manifest = { [request.key] = amount - provider.amount } }
      elseif provider.amount >= provider.minimum then
        amount = provider.amount
      else
        record = nil
      end
    end
    if record then
      local manifest, packed = Select.manifest(request, provider, record, amount)
      -- Minimum load (map value and the own values of provider and requester): too little → keep waiting
      if not Select.full_enough(record, manifest, provider.station.config, request.station.config, packed) then
        if not request.only_active then Why.set(request.station.unit, request.key, "min_load") end
        -- only a small rest of an active provider: it must not block the next provider
        if amount < request.minimum then
          rest = true
          goto next_provider
        end
        return false
      end
      local created = Deliveries.create(record, provider.station, request.station, manifest, fuel_stop, provider.via,
        pickup) ~= nil
      if created and not request.only_active then Warn.waiting_since(request.station.unit, request.key, true) end
      return created
    end
    ::next_provider::
  end
  if not request.only_active and not rest then
    local unit, key, best = request.station.unit, request.key, providers[1]
    if unreachable then
      Why.set(unit, key, "unreachable", unreachable.valid and unreachable.backer_name or "?")
      Warn.unreachable(request, unreachable)        -- suitable trains exist, but no path
    elseif below == tried then
      Why.set(unit, key, "below", best.station.stop.backer_name, math.floor(best.amount), best.minimum)
      Warn.below_threshold(request, best)           -- trains exist, but not enough cargo for a trip
    else
      Why.set(unit, key, "no_fit")
      Warn.no_train(request, best, true)
    end
  end
  return false
end

--- Order of the candidates as in the normal selection (select.lua): request priority, rank of the
--- provider (cleanup "empty first" / "reserve only", leftover cargo in storage), provide priority,
--- full load, and finally a short way from the train to the provider.
local function better(a, b)
  if a.request.tier ~= b.request.tier then return a.request.tier < b.request.tier end -- real requests first
  if a.request.priority ~= b.request.priority then return a.request.priority > b.request.priority end
  if a.provider.rank ~= b.provider.rank then return a.provider.rank > b.provider.rank end
  if a.provider.priority ~= b.provider.priority then return a.provider.priority > b.provider.priority end
  if a.amount ~= b.amount then return a.amount > b.amount end
  return a.distance < b.distance
end

--- Straight to the next job: a train that has just unloaded or comes from cleanup/refuelling
--- takes over a suitable delivery right away – preferably with a provider
--- nearby – instead of going to the depot first. `from_stop` = train stop it is leaving right now
--- (key for the reachability cache). Returns the delivery or nil.
function Dispatch.chain(train, network, from_stop, depot_name)
  if not (storage.cfg.chaining and train.valid and from_stop and from_stop.valid) then return nil end
  if Held.is(train.id) then return nil end -- another mod is holding it
  -- cleanup/refuelling first; almost empty (below the minimum fuel): to the depot, no further trip
  if Depot.has_cargo(train) or Fuel.needs_station(train, network, from_stop) or Fuel.is_empty(train) then return nil end
  local front = train.front_stock
  if not front then return nil end
  -- network paused: no follow-up trip, the train goes home (GitHub #10)
  if Pause.network(Networks.place(front.surface_index, front.force_index), network) then return nil end
  local slots, wagons, fluid = Depot.measure(train)
  local record = {
    train = train, id = train.id, network = network, surface_index = front.surface_index,
    force_index = front.force_index,
    position = front.position, length = #train.carriages, slots = slots, wagons = wagons, fluid = fluid,
    stop = from_stop, depot_name = depot_name,
  }
  Index.update()
  local best
  for _, request in ipairs(Select.requests(true)) do
    local r_stop = request.station.stop
    if Select.has_room(request.station) -- requests now also come in without free room
      and r_stop.surface_index == record.surface_index and r_stop.force_index == record.force_index
      and Networks.related(Networks.place(record.surface_index, record.force_index), request.station.config.network, network) then
      local providers = Select.providers(request) or {}
      for i = 1, math.min(#providers, Select.PROVIDER_TRIES) do
        local provider = providers[i]
        local p_cfg, r_cfg = provider.station.config, request.station.config
        local capacity = Select.capacity_of(record, request.key, p_cfg.locked_slots)
        if capacity > 0 and not provider.via and Select.length_ok(p_cfg, record.length) and Select.length_ok(r_cfg, record.length) then
          local amount = math.min(provider.amount, capacity)
          if Select.worth(amount, capacity, provider.minimum) then
            local distance = dist2(record.position, provider.station.stop.position)
            local candidate = { request = request, provider = provider, amount = amount, distance = distance }
            if not best or better(candidate, best) then best = candidate end
          end
        end
      end
    end
  end
  if not best then return nil end
  -- add-on role involved: may this train take the trip?
  if not TrainFilter.apply({ { record = record } }, best.provider.station, best.request.station, best.request.key)[1] then
    return nil
  end
  if not (Reach.check(train, from_stop, best.provider.station.stop, true)
      and Reach.check(train, from_stop, best.request.station.stop, true)) then return nil end
  local manifest, packed = Select.manifest(best.request, best.provider, record, best.amount)
  if not Select.full_enough(record, manifest, best.provider.station.config, best.request.station.config, packed) then
    return nil
  end
  local delivery = Deliveries.create(record, best.provider.station, best.request.station, manifest, nil)
  if delivery then
    -- delivery.train_id instead of train.id: a receiver of on_delivery_created may rebuild the train
    Log.debug("Follow-up trip: train " .. delivery.train_id .. " takes delivery " .. delivery.id .. " directly from "
      .. Log.stop_name(from_stop) .. ".")
    delivery.chained = true
    storage.deliveries.chained = (storage.deliveries.chained or 0) + 1
    if not best.request.only_active then Warn.waiting_since(best.request.station.unit, best.request.key, true) end
  end
  return delivery
end

--- Heartbeat task.
function Dispatch.run()
  Index.update()
  Reach.begin_run()
  -- Keep running without free trains too (capped), so that "no free train" can be reported.
  local requests = Select.requests()
  local budget = storage.cfg.max_deliveries
  local created = 0
  local busy = {} -- only one new delivery per requester and run
  for i = 1, #requests do
    if created >= budget then break end
    local request = requests[i]
    local unit = request.station.unit
    -- Top up first: the demand can go onto a running delivery, even if the requester has already
    -- reached its train limit (that train is going there anyway).
    if not busy[unit] and not request.only_active and TopUp.try(request) then
      busy[unit] = true
      created = created + 1
      Why.clear(unit, request.key) -- served by topping up
    elseif not busy[unit] and not Select.has_room(request.station) then
      if not request.only_active then Why.set(unit, request.key, "requester_full") end
    elseif not busy[unit] then
      local ok, later = try_request(request)
      if ok then
        busy[unit] = true
        created = created + 1
      elseif later then
        break -- Budget for new path searches used up: the rest in the next run
      end
    end
  end
end

return Dispatch
