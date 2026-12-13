--- Statistics for the manager tab "Statistics": throughput per item and utilisation per train.
--- Only recorded when a delivery ends (finished or aborted) – no interval.
---
--- storage.statistics = {
---   since  = tick of the start (or of the last reset),
---   places = { [place] = { [slot 0..59] = { minute, goods = { [key] = amount }, deliveries = n } } },
---   trains = { [train] = { deliveries = n, busy = ticks with a job, first = tick, surface, force } },
---   stations = { [station] = { [slot 0..59] = { minute, sent = amount, received = amount } } },
--- }
--- Only totals per station (no items), so that storage stays small even with many stations.
--- Place = surface + team (Networks.place). 60 minute buckets per place: the bucket of a minute is
--- emptied on the first entry of a new minute – so storage has a fixed limit.
local Networks = require("scripts.stations.networks")
local Registry = require("scripts.stations.registry")

local Statistics = {}

local MINUTE = 3600
local SLOTS = 60

function Statistics.data()
  local stats = storage.statistics
  if not stats then
    stats = { since = game.tick, places = {}, trains = {}, stations = {} }
    storage.statistics = stats
  end
  stats.stations = stats.stations or {} -- saves from before the statistics per station
  return stats
end

--- Drop everything (button in the tab).
function Statistics.reset()
  storage.statistics = { since = game.tick, places = {}, trains = {}, stations = {} }
end

--- Amount into the bucket of the current minute of a station (`field` = "sent" | "received").
local function add_station(stats, unit, field, amount, minute)
  if not unit then return end
  local slots = stats.stations[unit]
  if not slots then
    slots = {}
    stats.stations[unit] = slots
  end
  local slot = minute % SLOTS
  local bucket = slots[slot]
  if not bucket or bucket.minute ~= minute then
    bucket = { minute = minute, sent = 0, received = 0 }
    slots[slot] = bucket
  end
  bucket[field] = bucket[field] + amount
end

--- A delivery has ended. `delivered` = { [key] = amount } arrived at the requester (nil when aborted).
function Statistics.record(delivery, canceled, delivered)
  local stats = Statistics.data()
  local train = delivery.train
  local front = train and train.valid and train.front_stock
  -- train: time with a job, number of finished deliveries
  local entry = stats.trains[delivery.train_id]
  if not entry then
    entry = { deliveries = 0, busy = 0, first = delivery.started or game.tick }
    stats.trains[delivery.train_id] = entry
  end
  if front then entry.surface, entry.force = front.surface_index, front.force_index end
  entry.busy = entry.busy + math.max(0, game.tick - (delivery.started or game.tick))
  if not canceled then entry.deliveries = entry.deliveries + 1 end
  if canceled or not delivered or not front then return end
  -- item: into the bucket of the current minute
  local place = Networks.place_of(front)
  local slots = stats.places[place]
  if not slots then
    slots = {}
    stats.places[place] = slots
  end
  local minute = math.floor(game.tick / MINUTE)
  local slot = minute % SLOTS
  local bucket = slots[slot]
  if not bucket or bucket.minute ~= minute then
    bucket = { minute = minute, goods = {}, deliveries = 0 }
    slots[slot] = bucket
  end
  bucket.deliveries = bucket.deliveries + 1
  local sum = 0
  for key, amount in pairs(delivered) do
    if amount > 0 then
      bucket.goods[key] = (bucket.goods[key] or 0) + amount
      sum = sum + amount
    end
  end
  if sum > 0 then
    -- two providers: the second gets its share (at most what was delivered), the first gets the rest
    local second = delivery.second
    if second then
      local part = 0
      for key, amount in pairs(second.manifest) do part = part + math.min(amount, delivered[key] or 0) end
      if part > 0 then add_station(stats, second.unit, "sent", part, minute) end
      if sum - part > 0 then add_station(stats, delivery.provider, "sent", sum - part, minute) end
    else
      add_station(stats, delivery.provider, "sent", sum, minute)
    end
    add_station(stats, delivery.requester, "received", sum, minute)
  end
end

--- Throughput of a station: { sent_ten, sent_hour, received_ten, received_hour } or nil if
--- it has neither sent nor received anything in the last hour.
function Statistics.station(unit)
  local slots = Statistics.data().stations[unit]
  if not slots then return nil end
  local now = math.floor(game.tick / MINUTE)
  local result = { sent_ten = 0, sent_hour = 0, received_ten = 0, received_hour = 0 }
  local any = false
  for _, bucket in pairs(slots) do
    local age = now - bucket.minute
    if age >= 0 and age < SLOTS then
      any = true
      result.sent_hour = result.sent_hour + bucket.sent
      result.received_hour = result.received_hour + bucket.received
      if age < 10 then
        result.sent_ten = result.sent_ten + bucket.sent
        result.received_ten = result.received_ten + bucket.received
      end
    end
  end
  return any and result or nil
end

--- Throughput of a place: { [key] = { ten = amount last 10 min, hour = last hour } } and the
--- number of deliveries in the last hour.
function Statistics.goods(place)
  local stats = Statistics.data()
  local now = math.floor(game.tick / MINUTE)
  local result, deliveries = {}, 0
  for _, bucket in pairs(stats.places[place] or {}) do
    local age = now - bucket.minute
    if age >= 0 and age < SLOTS then
      deliveries = deliveries + bucket.deliveries
      for key, amount in pairs(bucket.goods) do
        local entry = result[key]
        if not entry then
          entry = { ten = 0, hour = 0 }
          result[key] = entry
        end
        entry.hour = entry.hour + amount
        if age < 10 then entry.ten = entry.ten + amount end
      end
    end
  end
  return result, deliveries
end

--- Utilisation of a train (0 … 1): time with a job / time since the first delivery; a running
--- delivery counts up to now. nil as long as the train has not finished a delivery (otherwise
--- it would show 100 % right away with its first trip).
function Statistics.utilization(train_id, running_since)
  local entry = Statistics.data().trains[train_id]
  if not (entry and (entry.deliveries or 0) > 0) then return nil, entry end
  local busy = entry and entry.busy or 0
  local first = entry and entry.first or running_since
  if running_since then busy = busy + (game.tick - running_since) end
  if not first then return 0, entry end
  local span = game.tick - first
  if span <= 0 then return 0, entry end
  return math.min(1, busy / span), entry
end

-- station removed: drop its figures
Registry.on_lost(function(station)
  local stats = storage.statistics
  if stats and stats.stations and not (station.entity and station.entity.valid) then stats.stations[station.unit] = nil end
end)

return Statistics
