--- Job output: next to every station there is a small constant combinator
--- (`utl-station-output`) that outputs the job of the train standing here right now:
---   * positive at the provider – this much it should load here,
---   * negative at the requester – this much it unloads here (positive with the switch `output_positive`),
---     (only this train: the sum of several trains does not match its wait condition, GitHub #14)
---   * "Trains on the way here": delivery trains on their way to this station,
---   * at the depot there is the depot output instead (`utl-depot-output`, stations/depot-output.lua).
--- It can be used to control filter inserters, pumps and displays. With fluids it is the
--- only way to open the right pump (fluid wagons have no filters).
---
--- It is only written when something has changed for a station (`output_dirty`), and
--- only a few stations per heartbeat – no polling.
local C = require("scripts.core.constants")
local Config = require("scripts.core.config")
local Registry = require("scripts.stations.registry")
local Util = require("scripts.lib.util")
local Unlocks = require("scripts.core.unlocks")
local DepotOutput = require("scripts.stations.depot-output")
local Pause = require("scripts.dispatcher.pause")
local Shares = require("scripts.deliveries.shares")
local Place = require("scripts.stations.output-place")

local Output = {}

-- Stations per interval: the output only changes when deliveries are created and finished.
local PER_TICK = 20

--- Get or create the output of a station. nil if the station has no train stop or the output is
--- switched off. Depots get the depot output; if the role changes, the entity is
--- swapped (wires connected to it are lost).
function Output.ensure(station)
  local name = station.config.roles.depot and C.depot_output or C.station_output
  local other = name == C.depot_output and C.station_output or C.depot_output
  local existing = station.output
  if existing and existing.valid then
    if existing.name == name then return existing end
    existing.destroy()
  end
  station.output = nil
  local stop = station.stop
  if not (stop and stop.valid and station.config.output) then return nil end

  local surface = stop.surface
  local output
  -- position behind the train stop chosen: try there first, if it is occupied use the usual one (with a hint in the window)
  local place = station.config.output_place or 1
  local spots = {}
  if place ~= 1 and not Place.ghost_waits(stop, place, name) then
    spots[1] = { at = Place.spots(stop, place)[1], place = place }
  end
  for _, position in ipairs(Place.spots(stop, 1)) do spots[#spots + 1] = { at = position, place = 1 } end
  for _, spot in ipairs(spots) do
    local position = spot.at
    local area = Place.area(position)
    -- Already there (save, clone) or as a ghost from a blueprint? Do not take the output of a
    -- neighbouring station (dense rows of train stops) – rare, so without an index.
    output = surface.find_entities_filtered({ area = area, name = name })[1]
    if output then
      for _, other in pairs(storage.stations.by_unit) do
        if other ~= station and other.output == output then
          output = nil
          break
        end
      end
    end
    if not output then
      for _, ghost in pairs(surface.find_entities_filtered({ area = area, ghost_name = { name, other } })) do
        if ghost.ghost_name == name then
          local _, revived = ghost.revive({ raise_revive = false })
          output = revived or output
        else
          ghost.destroy() -- ghost of the other output (role changed since the blueprint)
        end
      end
    end
    if not output and (spot.place == 1 or Place.free(stop, position)) then
      output = surface.create_entity({ name = name, position = position, force = stop.force, raise_built = false })
    end
    if output then
      station.output_place = spot.place
      station.output_blocked = spot.place ~= place or nil
      break
    end
  end
  if not output then return nil end
  output.operable = false   -- the signals are set by UTL
  output.minable_flag = false
  output.destructible = false
  station.output = output
  return output
end

--- Remove the output (station gone or switched off).
function Output.destroy(station)
  local output = station.output
  station.output, station.output_place, station.output_blocked = nil, nil, nil
  if output and output.valid then output.destroy() end
end

--- Delivery trains on their way to a station right now: { [station] = count } – to the provider while
--- approaching, to the requester after loading. One pass per heartbeat, only if there is something to
--- write.
local function heading_counts()
  local counts = {}
  for _, delivery in pairs(storage.deliveries.active) do
    -- to the second provider: count there (deliveries/reservations.lua, pickup_unit)
    local pickup = delivery.leg == 2 and delivery.second and delivery.second.unit or delivery.provider
    local unit = delivery.state == "to_provider" and pickup
      or delivery.state == "to_requester" and delivery.requester
    if unit then counts[unit] = (counts[unit] or 0) + 1 end
  end
  return counts
end

--- Job of the delivery train standing at the station right now: items and sign (+ load, − unload).
local function job_here(unit)
  local deliveries = storage.deliveries
  local at = deliveries.at_station[unit]
  local id = at and deliveries.by_train[at.id]
  local delivery = id and deliveries.active[id]
  if not delivery then return {}, 1 end
  if at.mode == "unload" then return delivery.manifest, -1 end
  return Shares.current(delivery), 1
end

--- Write the job of a station as signals. `heading` = heading_counts(), `depots` =
--- DepotOutput.cache() (otherwise counted again).
function Output.write(station, heading, depots)
  local output = Output.ensure(station)
  if not output then return end

  -- collect first, then only write on a change (depots are marked again every 2 s)
  local slots, parts = {}, {}
  local function put(key, amount)
    if amount == 0 then return end
    local kind, name, quality = Util.split_key(key)
    slots[#slots + 1] = { value = { type = kind, name = name, quality = quality, comparator = "=" }, min = amount }
    parts[#parts + 1] = key .. "=" .. amount
  end
  --- Set an own signal (train number, length, wagons).
  local function put_signal(name, amount)
    if amount == 0 then return end
    slots[#slots + 1] = { value = { type = "virtual", name = name, quality = "normal", comparator = "=" }, min = amount }
    parts[#parts + 1] = name .. "=" .. amount
  end

  local deliveries = storage.deliveries
  local goods, sign = job_here(station.unit)
  if sign < 0 and station.config.output_positive then sign = 1 end -- switch "Unloading as positive numbers"
  local sent = {}
  for key, amount in pairs(goods) do
    put(key, sign * amount)
    sent[key] = sign * amount
  end
  if station.config.roles.depot then
    DepotOutput.write(station, put_signal, depots)
  else
    put_signal("utl-trains-incoming", (heading or heading_counts())[station.unit] or 0)
    -- As long as a delivery train is standing here: its key figures as well.
    local train = deliveries.at_station[station.unit]
    if train then
      put_signal("utl-train-id", train.id)
      put_signal("utl-train-length", train.length)
      put_signal("utl-train-locos", train.locos)
      put_signal("utl-train-wagons", train.wagons)
      -- for own circuits (e.g. loading and unloading inserters at a storage): is it loading or
      -- unloading here right now?
      put_signal("utl-loading", train.mode == "load" and 1 or 0)
      put_signal("utl-unloading", train.mode == "unload" and 1 or 0)
    end
  end

  -- paused (station, network or everything): to control own displays, lamps, inserters
  put_signal("utl-paused", Pause.station(station) and 1 or 0)

  local sig = output.unit_number .. "|" .. table.concat(parts, ";")
  if station.output_sig == sig and station.output_goods then return end
  local behavior = output.get_or_create_control_behavior()
  local section = behavior.get_section(1) or behavior.add_section()
  if not section then return end
  section.filters = {}
  for i, slot in ipairs(slots) do section.set_slot(i, slot) end
  station.output_sig = sig
  -- remember the items sent: the reader subtracts them if they arrive at its own input (own-signals.lua)
  station.output_before, station.output_goods, station.output_tick = station.output_goods, sent, game.tick
end

--- Mark a station for rewriting (from deliveries.lua on every reservation).
function Output.mark(unit)
  local dirty = storage.deliveries.output_dirty
  if dirty then dirty[unit] = true end
end

--- Heartbeat: process marked stations, at most PER_TICK per run.
function Output.step()
  if not Config.get().station_output then return end
  local dirty = storage.deliveries.output_dirty
  DepotOutput.scan(Output.mark)
  if next(dirty) == nil then return end
  -- only count both when needed (depots do not need `heading`, others do not need `depots`;
  -- the depot output marks all depots every 2 s)
  local heading, depots = nil, nil
  local done = 0
  for unit in pairs(dirty) do
    dirty[unit] = nil
    local station = Registry.get(unit)
    if station and Unlocks.loading(Unlocks.force_of(station)) then
      if station.config.roles.depot then
        depots = depots or DepotOutput.cache()
      else
        heading = heading or heading_counts()
      end
      Output.write(station, heading, depots)
    end
    done = done + 1
    if done >= PER_TICK then return end
  end
end

--- Setting changed or train stop connected again: create or remove the output.
function Output.refresh(station)
  if station.config.output and Config.get().station_output and Unlocks.loading(Unlocks.force_of(station)) then
    if not Place.move(station) then Output.destroy(station) end -- a ghost is waiting there: Output.ensure takes it
    Output.write(station)
  else
    Output.destroy(station)
  end
end

return Output
