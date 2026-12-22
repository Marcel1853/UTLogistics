--- "Refuel until (%)" (map setting utl-fuel-target): a train at a UTL fuel station leaves as soon as
--- its emptiest locomotive reaches this level – instead of waiting until "full". 100 = wait until full (or 30 s
--- without activity, schedule.lua FUEL_WAIT).
---
--- The train is released by changing the condition "fuel full" of its fuel stop to "0 s passed"; so it
--- leaves the stop quite normally, and the other processes of UTL (departure, next job) are not affected.
--- The target is at least "Refuel below" + 10 points: otherwise the train arrives in the depot just below it, UTL reports
--- "could not fill up" and sends it to refuel again right away (idea and measurement: mod "K2SO co-op tweaks", T39).
---
--- Performance: only trains waiting at a UTL fuel station right now (storage.trains.refueling), checked in the heartbeat.
local Config = require("scripts.core.config")
local Fuel = require("scripts.trains.fuel")
local Registry = require("scripts.stations.registry")
local RefuelLock = require("scripts.trains.refuel-lock")

local RefuelTarget = {}

local MARGIN = 10 -- percentage points above "Refuel below"
local FUEL_INACTIVITY = 30 * 60 -- like FUEL_WAIT in schedule.lua

--- Effective target in percent (100 = off).
function RefuelTarget.target()
  local cfg = Config.get()
  local target = cfg and cfg.fuel_target or 100
  if target >= 100 then return 100 end
  return math.min(100, math.max(target, (cfg.fuel_threshold or 0) + MARGIN))
end

--- Index of the UTL fuel stop where the train is waiting right now, and the station; otherwise nil.
local function fuel_wait_index(train)
  if not (train.valid and train.state == defines.train_state.wait_station) then return nil end
  local stop = train.station
  if not (stop and stop.valid) then return nil end
  local unit = storage.stations.by_stop[stop.unit_number]
  local station = unit and Registry.get(unit)
  if not (station and station.config.roles.fuel) then return nil end
  local schedule = train.get_schedule()
  local index = schedule and schedule.current
  local record = index and schedule.get_record({ schedule_index = index })
  if not (record and record.temporary and record.station == stop.backer_name) then return nil end
  local wait = record.wait_conditions
  if not (wait and #wait == 2 and wait[1].type == "fuel_full" and wait[2].type == "inactivity"
    and wait[2].ticks == FUEL_INACTIVITY) then return nil end
  return index, station
end

--- Train state changed (trains/init.lua): remember the arrival at a fuel station, forget it at departure.
function RefuelTarget.state_changed(train)
  local refueling = storage.trains.refueling
  if not refueling then
    refueling = {}
    storage.trains.refueling = refueling
  end
  local _, station = fuel_wait_index(train)
  if station then
    refueling[train.id] = train
    RefuelLock.set(train, station) -- the station provides fuel too: lock the wagons while it refuels
  else
    refueling[train.id] = nil
  end
end

--- Heartbeat: check waiting trains and let them go as soon as the target is reached.
function RefuelTarget.check()
  RefuelLock.sweep()
  local refueling = storage.trains.refueling
  if not (refueling and next(refueling)) then return end
  local target = RefuelTarget.target()
  if target >= 100 then return end
  for id, train in pairs(refueling) do
    local index = train.valid and fuel_wait_index(train)
    if not index then
      refueling[id] = nil
    elseif Fuel.lowest(train) >= target / 100 then
      train.get_schedule().change_wait_condition({ schedule_index = index }, 1, { type = "time", ticks = 0 })
      refueling[id] = nil
    end
  end
end

return RefuelTarget
