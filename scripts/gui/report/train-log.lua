--- /utl-log: snapshot of all trains with a job as a text file for a GitHub issue (English). It is only read
--- when the command is used; nothing changes in the game. No player names, no paths.
---   Header     – the report from report-text.lua
---   Deliveries – assessment (stuck ones first), train, items with stock per wire, schedule, history
---   Others     – trains refuelling, at the cleanup, on their way to the depot; the latest deliveries
local Deliveries = require("scripts.deliveries.deliveries")
local Reservations = require("scripts.deliveries.reservations")
local Shares = require("scripts.deliveries.shares")
local Trail = require("scripts.deliveries.trail")
local Input = require("scripts.stations.input")
local Reader = require("scripts.stations.reader")
local Registry = require("scripts.stations.registry")
local Pause = require("scripts.dispatcher.pause")
local Held = require("scripts.trains.held")
local Text = require("scripts.gui.report.report-text")
local Schedule = require("scripts.gui.report.schedule-text")

local TrainLog = {}

local S = defines.train_state
local STATE = {}
for name, value in pairs(S) do STATE[value] = name end

local RECENT = 20 -- this many finished deliveries
local STUCK_MINUTES = 5 -- if the warning "Train is stuck" is switched off

local function minutes(ticks)
  return ("%.1f min"):format(ticks / 3600)
end

local function force_of(train)
  local front = train and train.valid and train.front_stock
  return front and front.force_index
end

--- Stock of a station without the threshold; for storage the supply read last (Reader.stock would read it again).
local function stock_of(station)
  if not station then return {} end
  if station.config.mode == "storage" then return station.provide end
  return Reader.stock(station)
end

--- Items of a delivery: lines and – while loading/unloading – the sentence about what the train is waiting for.
local function goods(delivery, train, lines)
  local pickup_unit = Reservations.pickup_unit(delivery)
  local pickup = Registry.get(pickup_unit)
  local stock = stock_of(pickup)
  -- the train must be filled up to here before it continues (two providers: at the first only its share)
  local target = delivery.second and delivery.leg ~= 2 and Shares.first(delivery) or delivery.manifest
  local keys = {}
  for key in pairs(delivery.manifest) do keys[#keys + 1] = key end
  table.sort(keys)
  local missing, left, short = {}, {}, false
  for _, key in ipairs(keys) do
    local ordered, loaded = delivery.manifest[key], Deliveries.loaded(train, key)
    local red, green = 0, 0
    if pickup then red, green = Input.per_wire(pickup, key) end
    lines[#lines + 1] = ("    %s: ordered %d, in train %d, provider stock %d (red wire %d, green wire %d), reserved there %d")
      :format(Trail.ware(key), ordered, loaded, stock[key] or 0, red, green, Deliveries.outgoing(pickup_unit, key))
    local lacking = (target[key] or 0) - loaded
    if lacking > 0 then
      local have = math.max(0, stock[key] or 0)
      if have < lacking then short = true end
      missing[#missing + 1] = ("%d %s (provider has %d)"):format(lacking, Trail.ware(key), have)
    end
    if loaded > 0 then left[#left + 1] = loaded .. " " .. Trail.ware(key) end
  end
  return missing, left, short
end

--- Assessment: level ("STUCK" | "WAIT" | "OK") and a sentence for it.
local function verdict(delivery, train, missing, left, short)
  local since = game.tick - (delivery.progress or delivery.started)
  local limit = (storage.cfg.stuck_minutes or 0) > 0 and storage.cfg.stuck_minutes or STUCK_MINUTES
  local long = since >= limit * 3600
  local level = long and "STUCK" or "WAIT"
  local loading = delivery.state == "to_provider" or delivery.state == "loading"
  local target = loading and delivery.from or delivery.to
  if train.manual_mode then return "STUCK", "train is in manual mode" end
  if Held.is(train.id) then return "WAIT", "held by another mod" end
  if train.state == S.no_path then return "STUCK", "no path to " .. target end
  if train.state == S.no_schedule then return "STUCK", "no schedule" end
  if train.state == S.destination_full then return level, "all stops named " .. target .. " are full (train limit)" end
  if train.state == S.wait_signal then return level, "waits at a signal on the way to " .. target end
  if delivery.state == "loading" then
    if #missing > 0 then
      return level, "waits for " .. table.concat(missing, ", ") .. (short and " - NOT ENOUGH IN STOCK" or "")
    end
    return level, "everything is loaded, but the train has not left yet"
  end
  if delivery.state == "unloading" then
    if #left > 0 then return level, "unloading, still in the train: " .. table.concat(left, ", ") end
    return level, "empty, but the train has not left yet"
  end
  return "OK", "on the way to " .. target
end

--- One delivery as a text block: { level, since, id, text }. Also for the window /utl-debug (gui/debug/window.lua).
local function delivery_block(delivery, train)
  local detail = {}
  local missing, left, short = goods(delivery, train, detail)
  local level, text = verdict(delivery, train, missing, left, short)
  local since = game.tick - (delivery.progress or delivery.started)
  local front = train.front_stock
  local lines = {
    ("[%s] Delivery %d, train %d: %s"):format(level, delivery.id, train.id, text),
    ("  %s -> %s, network %s, %s"):format(delivery.from or "?", delivery.to or "?", delivery.network or "default",
      delivery.state),
    ("  train: %s, speed %.2f, no change for %s, started %s ago, %d cars, at %s (%d, %d)"):format(
      STATE[train.state] or "?", train.speed, minutes(since), minutes(game.tick - delivery.started), #train.carriages,
      front.surface.name, math.floor(front.position.x), math.floor(front.position.y)),
  }
  for _, role in ipairs({ "provider", "requester" }) do
    local station = Registry.get(delivery[role])
    if station and Pause.station(station) then lines[#lines + 1] = "  " .. role .. " is paused" end
  end
  if delivery.topped_up and delivery.topped_up > 0 then lines[#lines + 1] = "  topped up: " .. delivery.topped_up .. "x" end
  lines[#lines + 1] = "  goods:"
  for _, line in ipairs(detail) do lines[#lines + 1] = line end
  lines[#lines + 1] = "  schedule: " .. Schedule.build(train)
  lines[#lines + 1] = "  history:"
  for _, step in ipairs(delivery.trail or {}) do
    lines[#lines + 1] = ("    %s ago: %s"):format(minutes(game.tick - step.tick), step.text)
  end
  if not delivery.trail then lines[#lines + 1] = "    (started before this UTL version)" end
  return { level = level, since = since, id = delivery.id, text = table.concat(lines, "\n") }
end

TrainLog.block = delivery_block

local ORDER = { STUCK = 1, WAIT = 2, OK = 3 }

--- Order of the blocks: stuck ones first, then those waiting longest.
function TrainLog.before(a, b)
  if a.level ~= b.level then return ORDER[a.level] < ORDER[b.level] end
  if a.since ~= b.since then return a.since > b.since end
  return a.id < b.id
end

--- All deliveries of the team, stuck ones first, then those waiting longest.
local function deliveries(force_index)
  local blocks, stuck = {}, 0
  for _, delivery in pairs(storage.deliveries.active) do
    local train = delivery.train
    if force_of(train) == force_index then
      local block = delivery_block(delivery, train)
      if block.level == "STUCK" then stuck = stuck + 1 end
      blocks[#blocks + 1] = block
    end
  end
  table.sort(blocks, TrainLog.before)
  return blocks, stuck
end

--- Trains without a delivery that are on the road anyway: refuelling, cleanup, add-on job, way back to the depot.
local function other_trains(force_index, lines)
  local trains = storage.trains
  local tasks = {}
  for id in pairs(trains.home or {}) do tasks[id] = "to the depot" end
  for id, service in pairs(trains.service) do tasks[id] = "service: " .. tostring(service) end
  for _, job in pairs(storage.jobs.active) do tasks[job.train_id] = "job of " .. job.mod end
  local ids = {}
  for id in pairs(tasks) do
    if not trains.by_id[id] and not storage.deliveries.by_train[id] then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local any = false
  for _, id in ipairs(ids) do
    local train = game.train_manager.get_train_by_id(id)
    local front = train and train.front_stock
    if train and front and front.force_index == force_index then
      any = true
      local stop = train.station
      lines[#lines + 1] = ("- train %d, %s: %s%s, at %s (%d, %d), schedule: %s"):format(id, tasks[id],
        STATE[train.state] or "?", stop and " at " .. stop.backer_name or "", front.surface.name,
        math.floor(front.position.x), math.floor(front.position.y), Schedule.build(train))
    end
  end
  if not any then lines[#lines + 1] = "none" end
end

local function recent(force_index, lines)
  local shown = 0
  for _, entry in ipairs(storage.history) do
    if shown >= RECENT then break end
    if entry.force == force_index then
      shown = shown + 1
      local canceled = entry.canceled
      lines[#lines + 1] = ("- %s ago, train %s, %s -> %s: %s%s"):format(minutes(game.tick - entry.finished),
        tostring(entry.train_id), entry.from or "?", entry.to or "?", Trail.goods(entry.manifest),
        canceled and " - CANCELED: " .. (type(canceled) == "table" and tostring(canceled[1]) or tostring(canceled)) or "")
    end
  end
  if shown == 0 then lines[#lines + 1] = "none" end
end

--- Whole text for a team. Returns text, number of deliveries and number of stuck ones.
function TrainLog.build(force_index)
  local options = {}
  for _, key in ipairs(Text.OPTIONS) do options[key] = true end
  local blocks, stuck = deliveries(force_index)
  local lines = { Text.build(options, force_index), "- Tick " .. game.tick, "",
    ("### Deliveries: %d, stuck: %d"):format(#blocks, stuck), "" }
  for _, block in ipairs(blocks) do
    lines[#lines + 1] = block.text
    lines[#lines + 1] = ""
  end
  lines[#lines + 1] = "### Other trains on the way"
  other_trains(force_index, lines)
  lines[#lines + 1] = ""
  lines[#lines + 1] = "### Last finished deliveries"
  recent(force_index, lines)
  return table.concat(lines, "\n") .. "\n", #blocks, stuck
end

--- Write the file only on the computer of this player and tell them where it is.
function TrainLog.write(player)
  local text, count, stuck = TrainLog.build(player.force_index)
  local name = "utl-log-" .. game.tick .. ".txt"
  helpers.write_file(name, text, false, player.index)
  player.print({ "utl-command.log-written", name, count, stuck })
end

return TrainLog
