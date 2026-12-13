--- Train counts per network for the network combinator (mode "Trains").
---
--- A train counts for the network of its home depot (storage.trains.home – trains that have been in
--- a UTL depot at least once). Free = waiting in the depot (pool of the dispatcher), on the road = has a
--- delivery. Deliveries count for the network of the requester. If a train works for another
--- (linked) network, it counts there as "helped out" (borrowed) and at home as "lent" (lent).
---
--- Performance: it counts in small portions (BATCH trains per heartbeat, round-robin like Reader.step), one
--- full round, then a pause until EVERY ticks after the last start. The combinators output the
--- last complete state. Only as long as a combinator in the mode "Trains" asks for it.
--- The intermediate state is in storage (not in Lua variables): a player who joins must see the same
--- values as the server – otherwise it desyncs.
local Networks = require("scripts.stations.networks")
local Fuel = require("scripts.trains.fuel")

local Census = {}

--- Network a delivery is made for: that of the requester (delivery.network is the network of the train).
function Census.job_network(delivery)
  local requester = storage.stations.by_unit[delivery.requester]
  return requester and requester.config.network or delivery.network or "default"
end

local BATCH = 40    -- trains per heartbeat
local EVERY = 300   -- ticks from round start to round start (minimum)
local IDLE = 600    -- counting continues for this long after the last query

local function data()
  local census = storage.readout_census
  if not census or not census.building then
    census = { counts = {}, building = {}, cursor = nil, started = nil, asked = nil }
    storage.readout_census = census
  end
  return census
end

local function bump(counts, key, field)
  local entry = counts[key]
  if not entry then
    entry = { total = 0, free = 0, busy = 0, deliveries = 0, low_fuel = 0, no_fuel = 0, no_path = 0, borrowed = 0, lent = 0 }
    counts[key] = entry
  end
  entry[field] = (entry[field] or 0) + 1 -- "or 0": counts from older saves
end

local function count_train(counts, id, home)
  local train, stop = home.train, home.stop
  if not (train and train.valid and stop and stop.valid) then return end
  local stations = storage.stations
  local unit = stations.by_stop[stop.unit_number]
  local station = unit and stations.by_unit[unit]
  if not station then return end
  local place, home_net = Networks.place_of(stop), station.config.network or "default"
  local key = place .. "|" .. home_net
  bump(counts, key, "total")
  if storage.trains.by_id[id] then bump(counts, key, "free") end
  local delivery_id = storage.deliveries.by_train[id]
  if delivery_id then
    bump(counts, key, "busy")
    -- Does the train work for another (linked) network? Then its network helps out there.
    local delivery = storage.deliveries.active[delivery_id]
    local job_net = delivery and Census.job_network(delivery)
    if job_net and job_net ~= home_net then
      bump(counts, key, "lent")
      bump(counts, place .. "|" .. job_net, "borrowed")
    end
  end
  if Fuel.is_low(train) then bump(counts, key, "low_fuel") end
  if Fuel.is_empty(train) then bump(counts, key, "no_fuel") end
  if train.state == defines.train_state.no_path then bump(counts, key, "no_path") end
end

--- Finish the round: add the deliveries, take over the state.
local function finish(census)
  local counts = census.building
  for _, delivery in pairs(storage.deliveries.active) do
    local train = delivery.train
    local front = train and train.valid and train.front_stock
    if front then bump(counts, Networks.place_of(front) .. "|" .. Census.job_network(delivery), "deliveries") end
  end
  census.counts, census.building, census.cursor = counts, {}, nil
end

--- Heartbeat: count the next portion (only if someone asks for train counts).
function Census.step()
  local census = data()
  local now = game.tick
  if not census.asked or now - census.asked > IDLE then return end
  local home = storage.trains.home
  local id = census.cursor
  if id == nil then
    if census.started and now - census.started < EVERY then return end -- pause between the rounds
    census.started, census.building = now, {}
  elseif home[id] == nil then
    -- the bookmark is gone (train rebuilt/destroyed): start the round again
    census.cursor, census.started, census.building = nil, now, {}
    id = nil
  end
  local entry
  for _ = 1, BATCH do
    id, entry = next(home, id)
    if id == nil then
      finish(census)
      return
    end
    count_train(census.building, id, entry)
  end
  census.cursor = id
end

local ZERO = { total = 0, free = 0, busy = 0, deliveries = 0, low_fuel = 0, no_fuel = 0, no_path = 0, borrowed = 0, lent = 0 }

--- Train counts of a network from the last complete round (never nil).
function Census.net(place, name)
  local census = data()
  census.asked = game.tick
  return census.counts[place .. "|" .. name] or ZERO
end

return Census
