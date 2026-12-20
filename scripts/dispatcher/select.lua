--- Selection for the dispatcher: open requests, suitable providers and a free train for them.
--- Everything has a hard cap (UPS): at most REQUESTER_SCAN requesters per run, PROVIDER_SCAN providers
--- per request, TRAIN_SCAN trains per request – and only the best candidates are checked with the
--- game (path search, fuel). The preselection only uses stored values.
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Deliveries = require("scripts.deliveries.deliveries")
local Networks = require("scripts.stations.networks")
local Depot = require("scripts.trains.depot")
local Util = require("scripts.lib.util")
local Pause = require("scripts.dispatcher.pause")
local Index = require("scripts.dispatcher.index")
local Reach = require("scripts.dispatcher.reach")
local Fuel = require("scripts.trains.fuel")
local Capacity = require("scripts.trains.capacity")
local Pending = require("scripts.trains.pending")
local Fields = require("scripts.stations.fields")
local Warn = require("scripts.dispatcher.no-train-alerts")
local Elevators = require("scripts.compat.se-elevators")
local ActivePush = require("scripts.dispatcher.active-push")
local TrainFilter = require("scripts.api.train-filter")
local Manifest = require("scripts.dispatcher.manifest")

local Select = {}

local REQUESTER_SCAN = 20
local PROVIDER_SCAN = 50
Select.PROVIDER_TRIES = 3
local PROVIDER_TRIES = Select.PROVIDER_TRIES
local TRAIN_SCAN = 100
local TRAIN_TRIES = 3

local dist2 = Util.dist2
local blocked = Manifest.blocked
local capacity_of = Manifest.capacity_of

--- Room for another train? UTL value "max. trains" and the vanilla train limit of the stop
--- (which otherwise has no effect because of the rail waypoint).
local function has_room(station)
  local limit = station.config.max_trains
  if limit > 0 and Deliveries.trains_at(station.unit) >= limit then return false end
  local stop = station.stop
  if not (stop and stop.valid) then return true end
  if station.config.fuel_provide and station.config.roles.fuel then
    -- fuel station that also provides fuel: refuelling trains take up the same places
    return Capacity.has_room(stop, station.config, {}, nil,
      Pending.count(stop.unit_number) + Capacity.deliveries_heading(station))
  end
  return stop.trains_count < stop.trains_limit
end

local function usable(station)
  local stop = station and station.stop
  -- paused stations and stations of paused networks get no new deliveries (GitHub #10)
  return stop and stop.valid and station.entity.valid and not Pause.station(station)
end

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Collect open requests (round-robin over the requesters).
--- `peek` = true: do not advance the round-robin pointer (follow-up trip, otherwise the next
--- dispatcher run would skip these requesters).
local function collect_requests(peek)
  local dispatch = storage.dispatch
  local requesters = dispatch.requesters
  local unit = dispatch.cursor
  if unit and not requesters[unit] then unit = nil end
  local list = {}
  for _ = 1, REQUESTER_SCAN do
    unit = next(requesters, unit)
    if not unit then break end
    local station = Registry.get(unit)
    if not station then
      Index.remove(unit)
    -- `has_room` is **not** checked here: when topping up, the demand goes onto a train that is
    -- on its way anyway. For new deliveries `Dispatch.run` checks it.
    elseif usable(station) and station.config.roles.requester then
      local cfg = station.config
      for key, amount in pairs(station.request) do -- items and fluids
        local need = amount - Deliveries.incoming(unit, key)
        local minimum = Reader.threshold(cfg.request_threshold, cfg.request_stack_threshold, key)
        -- storage: minimum/maximum are its thresholds – a trip up to the maximum is always worthwhile
        if cfg.roles.storage and need > 0 and need < minimum then minimum = need end
        if need >= minimum then
          list[#list + 1] = { station = station, key = key, need = need, minimum = minimum,
            priority = cfg.request_priority, storage = cfg.roles.storage,
            -- open since (same clock as the "no train" warning; reset when served)
            since = Warn.waiting_since(unit, key), tier = ActivePush.TIER_REQUEST }
        end
      end
      -- storage above the minimum: fill up to the maximum, but only from active providers
      if cfg.roles.storage and station.fill and next(dispatch.active) ~= nil then
        for key, amount in pairs(station.fill) do
          local need = amount - Deliveries.incoming(unit, key)
          if need > 0 then
            list[#list + 1] = { station = station, key = key, need = need, minimum = need,
              priority = cfg.request_priority, storage = true, only_active = true,
              tier = ActivePush.TIER_FILL, since = game.tick }
          end
        end
      end
    end
  end
  if not peek then dispatch.cursor = unit end
  ActivePush.collect(list, peek) -- rest of active providers to the cleanup
  -- real requests before "fill up" and "off to the cleanup" (active providers); then higher priority;
  -- with the same priority real requesters before storage (storage is a buffer),
  -- then the oldest request (otherwise the same one always wins when trains are scarce – order of pairs)
  table.sort(list, function(a, b)
    if a.tier ~= b.tier then return a.tier < b.tier end
    if a.priority ~= b.priority then return a.priority > b.priority end
    if (a.storage == true) ~= (b.storage == true) then return not a.storage end
    if a.since ~= b.since then return a.since < b.since end
    if a.station.unit ~= b.station.unit then return a.station.unit < b.station.unit end
    return a.key < b.key
  end)
  return list
end

--- Best providers for a request (at most PROVIDER_TRIES, sorted).
local function find_providers(request)
  local set = storage.dispatch.providers[request.key]
  if not set then return nil end
  local requester = request.station
  local network = requester.config.network
  local surface, force = requester.stop.surface_index, requester.stop.force_index
  local place = Networks.place(surface, force)
  local position = requester.stop.position
  -- Space Exploration: places behind a space elevator (network of the same name, switch on)
  local linked = Elevators.linked_places(place, network)
  local found = {}
  -- Round-robin, at most PROVIDER_SCAN providers per item (the set covers the whole map): with a fixed
  -- start, providers from position 51 on would never get a turn, not even the nearest or fullest.
  local cursors = storage.dispatch.provider_cursor or {}
  storage.dispatch.provider_cursor = cursors
  local unit = cursors[request.key]
  if unit ~= nil and set[unit] == nil then unit = nil end
  local first = nil
  for _ = 1, PROVIDER_SCAN do
    unit = next(set, unit)
    if unit == nil then unit = next(set) end -- continue from the front at the end
    if unit == nil or unit == first then break end
    first = first or unit
    local provider = Registry.get(unit)
    if not provider then
      set[unit] = nil
    elseif unit ~= requester.unit and usable(provider) and provider.config.roles.provider
      and (not request.only_active or Fields.is_active(provider.config))
      and has_room(provider) and not blocked(provider, requester.unit, request.key) then
      local p_stop = provider.stop
      local via = nil
      local ok = p_stop.surface_index == surface and p_stop.force_index == force
        and Networks.related(place, provider.config.network, network)
      if not ok and linked and provider.config.network == network then
        local p_place = Networks.place(p_stop.surface_index, p_stop.force_index)
        via = linked[p_place] and Elevators.route(p_place, place, network, p_stop.position) or nil
        ok = via ~= nil
      end
      local available = ok and (provider.provide[request.key] or 0) - Deliveries.outgoing(unit, request.key) or 0
      if available > 0 then
        found[#found + 1] = {
          via = via, -- via the elevator: { here = elevator stop at the provider, there = at the requester }
          station = provider,
          amount = math.min(available, request.need),
          minimum = ActivePush.minimum(request, provider), -- active providers: also small rests
          -- Rank: cleanup "reserve"/"empty first"; storage normal, only leftover cargo without limits is reserve
          rank = provider.provide_rank and provider.provide_rank[request.key] or Fields.provider_rank(provider.config),
          storage = provider.config.roles.storage == true,
          priority = provider.config.provide_priority,
          -- via the elevator: after all providers on the same side
          distance = via and math.huge or dist2(p_stop.position, position),
        }
      end
    end
  end
  cursors[request.key] = unit
  table.sort(found, function(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.priority ~= b.priority then return a.priority > b.priority end
    if a.amount ~= b.amount then return a.amount > b.amount end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return b.storage and not a.storage -- same distance: normal provider before storage
  end)
  return found
end

--- Is the trip worthwhile? At least `minimum` (request threshold, for active providers less) or a full train. ("Minimum load per
--- trip" is checked by `Manifest.full_enough` only with the finished manifest – other items count too.)
local function worth(amount, capacity, minimum)
  return amount >= minimum or amount == capacity
end
Select.worth = worth

--- Does (amount, distance) belong in the list of the best `best` (at most TRAIN_TRIES)?
--- More cargo first, then closer to the provider.
local function better(amount, distance, other)
  return amount > other.amount or (amount == other.amount and distance < other.distance)
end

--- Insert into the sorted list of the best. New tables only for trains that get in.
local function keep_best(best, record, amount, distance)
  local n = #best
  if n >= TRAIN_TRIES then
    if not better(amount, distance, best[n]) then return end
    best[n] = nil
    n = n - 1
  end
  local i = n + 1
  while i > 1 and better(amount, distance, best[i - 1]) do
    best[i] = best[i - 1]
    i = i - 1
  end
  best[i] = { record = record, amount = amount, distance = distance }
end

--- Train pools that may help a requester: its own network and – in a star – the centre
--- or the partners. Returns a list (empty if there is no free train anywhere).
local function pools_for(station)
  local pools = {}
  local idle = storage.trains.idle
  local stop = station.stop
  local place = stop and stop.valid and Networks.place_of(stop)
  if not place then return pools end
  for _, name in ipairs(Networks.related_list(place, station.config.network)) do
    local pool = idle[place .. "|" .. name]
    if pool and next(pool) ~= nil then pools[#pools + 1] = pool end
  end
  -- trains behind a space elevator (they pick up at the provider on their side)
  for other in pairs(Elevators.linked_places(place, station.config.network) or {}) do
    local pool = idle[other .. "|" .. station.config.network]
    if pool and next(pool) ~= nil then pools[#pools + 1] = pool end
  end
  return pools
end

--- Is the train in a paused depot or network? Then it gets no new jobs.
local function paused_depot(record)
  if Pause.network(record.place, record.network) then return true end
  local unit = storage.stations.by_stop[record.stop_unit]
  local depot = unit and storage.stations.by_unit[unit]
  return depot ~= nil and depot.config.paused == true
end

--- Free train for provider → requester. Returns train entry and amount.
--- Without a train, the fifth value is the reason if it is clear (for a more precise warning than "no train"):
---   "below_threshold" – free trains fit, but the amount reaches neither the request threshold nor a full train,
---   "unreachable"     – suitable trains find no path; the sixth value is the train stop they cannot reach.
--- The preselection only uses stored values (position, length, cargo space) – no
--- API calls per train. Only the best candidates are checked with the game.
local function find_train(request, provider, wanted)
  local pools = pools_for(request.station)
  if #pools == 0 then return nil end
  local p_cfg, r_cfg = provider.station.config, request.station.config
  local p_stop = provider.station.stop
  local surface, force, position = p_stop.surface_index, p_stop.force_index, p_stop.position
  local locked = p_cfg.locked_slots
  local by_id = storage.trains.by_id
  local best = {}
  local scanned = 0
  local fits = false -- a free train fits (network, length, cargo space), even if the amount is not worthwhile
  for _, pool in ipairs(pools) do
    for id in pairs(pool) do
      scanned = scanned + 1
      if scanned > TRAIN_SCAN then break end
      local record = by_id[id]
      if not record then
        pool[id] = nil
      elseif not paused_depot(record) -- a train of a paused depot or network stays where it is
        and (record.cargo_key == nil or record.cargo_key == request.key) -- leftover cargo: only this item (#13)
        and record.surface_index == surface and record.force_index == force -- same team
        and length_ok(p_cfg, record.length) and length_ok(r_cfg, record.length) then
        local capacity = capacity_of(record, request.key, locked)
        if capacity > 0 then
          fits = true
          local amount = wanted < capacity and wanted or capacity
          -- no tiny trips (threshold, full train, minimum load)
          if worth(amount, capacity, provider.minimum) then
            keep_best(best, record, amount, dist2(record.position, position))
          end
        end
      end
    end
  end
  -- add-ons may have a say in trips from/to their roles (only then a remote.call)
  if #best == 0 and fits then return nil, nil, nil, nil, "below_threshold" end
  best = TrainFilter.apply(best, provider.station, request.station, request.key)
  local unreachable ---@type LuaEntity?
  for i = 1, #best do
    local record = best[i].record
    if not Depot.is_ready(record) then
      Depot.remove(record.id)
    else
      -- Low on fuel and a fuel station can be reached: send it with a fuel stop; if none is
      -- free right now, it goes anyway. Below the minimum fuel it only goes with a fuel stop –
      -- otherwise it stays in the depot (warning from depot.lua).
      local fuel_stop = nil
      local usable = true
      if Fuel.needs_station(record.train, record.network, record.stop) then
        fuel_stop = Fuel.stop_if_low(record.train, record.network)
        usable = fuel_stop ~= nil or not Fuel.is_empty(record.train)
      elseif Fuel.is_empty(record.train) then
        usable = false
      end
      if usable then
        -- Provider AND requester must be reachable: one network can contain separate rail
        -- or water networks (Cargo Ships: ports and train stops in the same UTL network)
        -- Via the elevator: check the elevator stop on this side instead of the requester (other surface)
        local reachable = Reach.check(record.train, record.stop, p_stop)
        local target = provider.via and provider.via.here or request.station.stop
        local missing = p_stop
        if reachable then
          reachable = Reach.check(record.train, record.stop, target)
          missing = target
        end
        if reachable then return record, best[i].amount, nil, fuel_stop end
        if reachable == nil then return nil, nil, true end -- search budget used up: later
        unreachable = unreachable or missing
      end
    end
  end
  if unreachable then return nil, nil, nil, nil, "unreachable", unreachable end
  return nil
end

Select.has_room = has_room
Select.length_ok = length_ok
Select.requests = collect_requests
Select.providers = find_providers
Select.capacity_of = capacity_of
Select.manifest = Manifest.build
Select.full_enough = Manifest.full_enough
Select.pools_for = pools_for
Select.train = find_train

return Select
