--- "No train" warnings for the dispatcher: waiting times per request, the single warning "no
--- suitable train" and the collective warning "N requests are waiting" per network and place.
local Deliveries = require("scripts.deliveries.deliveries")
local Networks = require("scripts.stations.networks")
local Util = require("scripts.lib.util")
local Alerts = require("scripts.alerts.alerts")
local PublicEvents = require("scripts.api.public-events")
local Depot = require("scripts.trains.depot")
local Log = require("scripts.lib.log")
local Why = require("scripts.dispatcher.why")

local Warn = {}

--- Rich text icon of an item for warnings, e.g. "[item=iron-plate]".
local function ware_icon(key)
  local kind, name, quality = Util.split_key(key)
  if kind == "item" and quality ~= "normal" then return "[item=" .. name .. ",quality=" .. quality .. "]" end
  return "[" .. kind .. "=" .. name .. "]"
end

-- If a request has not been open for some time (demand covered in between), the waiting time
-- starts again. Generous, because requesters are only looked at round-robin (20 per run).
local WAITING_GAP = 3600

--- Since when has this request been waiting unserved? storage.dispatch.waiting[station][key] =
--- { since = tick, seen = tick }. `reset` = request served (drop the waiting time).
function Warn.waiting_since(unit, key, reset)
  local waiting = storage.dispatch.waiting
  local by_key = waiting[unit]
  if reset then
    if by_key then by_key[key] = nil end
    Why.clear(unit, key) -- served: drop the reason for the station window
    return nil
  end
  if not by_key then
    by_key = {}
    waiting[unit] = by_key
  end
  local now = game.tick
  local entry = by_key[key]
  if not entry or now - entry.seen > WAITING_GAP then
    entry = { since = now, seen = now }
    by_key[key] = entry
  end
  entry.seen = now
  return entry.since
end

local FIT_CACHE = 600 -- this long "a suitable train is on the road" is valid per request (ticks)

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Cargo space of a train, measured once and remembered in the home entry (only changes with a new
--- train ID – then there is a new entry).
local function measured(home, train)
  local m = home.measured
  if not m or m.id ~= train.id then
    local slots, wagons, fluid = Depot.measure(train)
    m = { id = train.id, slots = slots, wagons = wagons, fluid = fluid, length = #train.carriages }
    home.measured = m
  end
  return m
end

--- Is there a UTL train in the network of the request that could carry the item – free, with a delivery
--- or on its way home? Then "no suitable train" is wrong, there is just none free right now
--- (collective warning instead of a configuration error). Counts trains with a home depot
--- (storage.trains.home) in a network that may help the request. Only runs if a warning would be
--- raised otherwise; the result is remembered for a short time.
local function fitting_train_exists(request, provider)
  local requester = request.station
  local cache = storage.dispatch.fit_cache
  local cache_key = requester.unit .. "|" .. request.key
  local entry = cache[cache_key]
  if entry and game.tick - entry.tick < FIT_CACHE then return entry.fits end
  local kind = Util.split_key(request.key)
  local place = Networks.place_of(requester.stop)
  local stations = storage.stations
  local r_cfg, p_cfg = requester.config, provider.station.config
  local locked = p_cfg.locked_slots or 0
  local fits = false
  for _, home in pairs(storage.trains.home) do
    local train, stop = home.train, home.stop
    if train and train.valid and stop and stop.valid and Networks.place_of(stop) == place then
      local unit = stations.by_stop[stop.unit_number]
      local depot = unit and stations.by_unit[unit]
      if depot and Networks.related(place, r_cfg.network, depot.config.network or "default") then
        local m = measured(home, train)
        local capacity = kind == "fluid" and m.fluid or (m.slots - m.wagons * locked)
        if capacity > 0 and length_ok(p_cfg, m.length) and length_ok(r_cfg, m.length) then
          fits = true
          break
        end
      end
    end
  end
  if Log.on() then Log.debug("fitting_train_exists " .. cache_key .. " = " .. tostring(fits) .. " (network " .. r_cfg.network .. ")") end
  cache[cache_key] = { tick = game.tick, fits = fits }
  return fits
end

--- Provider exists, but no train: warn – only once the request has been unserved for longer than the
--- configured waiting time and no train with this item is on its way there.
--- `has_pools` = there are free trains in the network (the caller already knows).
function Warn.no_train(request, provider, has_pools)
  local requester = request.station
  local unit, key = requester.unit, request.key
  if Deliveries.incoming(unit, key) > 0 then
    Warn.waiting_since(unit, key, true) -- a train is already bringing the item: counts as served
    return
  end
  local since = Warn.waiting_since(unit, key)
  if game.tick - since < storage.cfg.alert_no_train_minutes * 3600 then return end
  local cfg = requester.config
  -- Free trains do not fit, but a suitable one is on the road: collect it like "no free train"
  local busy_fit = has_pools and fitting_train_exists(request, provider)
  -- for other mods (e.g. build or borrow a train): at most once per minute and request
  local sent = storage.dispatch.unserved
  local id = unit .. "|" .. key
  if not sent[id] or game.tick - sent[id] >= 3600 then
    sent[id] = game.tick
    PublicEvents.raise_data("on_request_unserved", { station = unit, key = key, network = cfg.network, since = since,
      reason = (has_pools and not busy_fit) and "no-fitting-train" or "no-free-train",
      provider = provider and provider.station.unit })
  end
  if not has_pools or busy_fit then
    -- No free train in the whole network: do not warn per requester (otherwise half the map blinks),
    -- but collect – Dispatch.starving_alerts raises one warning per network.
    -- Key with place: otherwise the warning of one team would suppress that of another
    local starving = storage.dispatch.starving
    local net_key = Networks.place_of(requester.stop) .. "|" .. cfg.network
    local by_net = starving[net_key]
    if not by_net then
      by_net = { network = cfg.network }
      starving[net_key] = by_net
    end
    by_net[unit .. "|" .. key] = { seen = game.tick, since = since, stop = requester.stop }
    return
  end
  if Log.on() then
    Log.debug("No matching train for " .. request.key .. " at " .. Log.stop_name(requester.stop) .. ' (network "'
      .. cfg.network .. '", ' .. table_size(storage.deliveries.active) .. " deliveries running).")
  end
  -- Trains are free, but none in the network fits (length/cargo space), not even a busy one or one on its
  -- way home: configuration error at this station.
  local message = { "utl-alert.no-fitting-train", ware_icon(request.key), provider.station.stop.backer_name,
    requester.stop.backer_name, cfg.network }
  Alerts.raise("no_train", "no_train", requester.stop, message, "no-train:" .. requester.unit .. ":" .. request.key)
end

--- Common precondition of the more precise warnings: as with "no train" only after the configured waiting
--- time, and not while a train with this item is already on its way to the station.
local function overdue(request)
  local unit, key = request.station.unit, request.key
  if Deliveries.incoming(unit, key) > 0 then
    Warn.waiting_since(unit, key, true)
    return false
  end
  return game.tick - Warn.waiting_since(unit, key) >= storage.cfg.alert_no_train_minutes * 3600
end

--- Free trains fit, but no provider has enough for the request threshold or a full train.
--- Not an error, only an explanation – "no train" would be misleading here (GitHub #7).
function Warn.below_threshold(request, provider)
  if not overdue(request) then return end
  local requester = request.station
  Alerts.raise("no_train", "no_train", requester.stop,
    { "utl-alert.below-threshold", ware_icon(request.key), requester.stop.backer_name, provider.station.stop.backer_name,
      tostring(math.floor(provider.amount)), tostring(provider.minimum or request.minimum) },
    "below:" .. requester.unit .. ":" .. request.key)
end

--- Suitable free trains, but none finds a path to the provider or requester (rails, signals).
function Warn.unreachable(request, stop)
  if not overdue(request) then return end
  local requester = request.station
  Alerts.raise("train", "no_path", stop.valid and stop or requester.stop,
    { "utl-alert.unreachable", ware_icon(request.key), requester.stop.backer_name, stop.valid and stop.backer_name or "?" },
    "unreachable:" .. requester.unit .. ":" .. request.key)
end

--- Heartbeat task (rare): one collective warning per network "N requests are waiting for a train",
--- attached to the requester that has been waiting longest. Entries that have not been seen for
--- some time (request served/gone) drop out.
function Warn.starving_alerts()
  local now = game.tick
  Why.sweep()
  -- Lock for on_request_unserved: remove old entries (request served or gone)
  for id, tick in pairs(storage.dispatch.unserved) do
    if now - tick > 7200 then storage.dispatch.unserved[id] = nil end
  end
  for net_key, by_net in pairs(storage.dispatch.starving) do
    local network = by_net.network or net_key
    local count = 0
    local oldest ---@type { stop: LuaEntity, since: integer, seen: integer }?
    for id, entry in pairs(by_net) do
      if id == "network" then -- name of the network, not an entry: skip
      elseif now - entry.seen > 7200 or not entry.stop.valid then
        by_net[id] = nil
      else
        count = count + 1
        if not oldest or entry.since < oldest.since then oldest = entry end
      end
    end
    if count == 0 or not oldest then
      storage.dispatch.starving[net_key] = nil
    else
      Alerts.raise("no_train", "no_train", oldest.stop,
        { "utl-alert.no-free-trains", network, count, math.floor((now - oldest.since) / 3600) },
        "no-train-net:" .. net_key)
    end
  end
end

return Warn
