--- „Tanken bis (%)“ (Karteneinstellung utl-fuel-target): Ein Zug an einer UTL-Tankstelle fährt weiter, sobald
--- seine leerste Lok diesen Füllstand erreicht – statt bis „voll“ zu warten. 100 = wie bisher (voll oder 30 s
--- ohne Bewegung, schedule.lua FUEL_WAIT).
---
--- Der Zug wird losgelassen, indem die Bedingung „Treibstoff voll“ seines Tankhalts zu „0 s vergangen“ wird; er
--- verlässt den Halt also ganz normal, und UTLs übrige Abläufe (Abfahrt, nächster Auftrag) bleiben unberührt.
--- Ziel mindestens „Tanken unter“ + 10 Punkte: sonst kommt der Zug knapp darunter im Depot an, UTL meldet
--- „konnte nicht volltanken“ und schickt ihn gleich wieder tanken (Idee und Messung: Mod „K2SO co-op tweaks“, T39).
---
--- Leistung: nur Züge, die gerade an einer UTL-Tankstelle warten (storage.trains.refueling), geprüft im Heartbeat.
local Config = require("scripts.core.config")
local Fuel = require("scripts.trains.fuel")
local Registry = require("scripts.stations.registry")
local RefuelLock = require("scripts.trains.refuel-lock")

local RefuelTarget = {}

local MARGIN = 10 -- Prozentpunkte über „Tanken unter“
local FUEL_INACTIVITY = 30 * 60 -- wie FUEL_WAIT in schedule.lua

--- Wirksames Ziel in Prozent (100 = aus).
function RefuelTarget.target()
  local cfg = Config.get()
  local target = cfg and cfg.fuel_target or 100
  if target >= 100 then return 100 end
  return math.min(100, math.max(target, (cfg.fuel_threshold or 0) + MARGIN))
end

--- Index des UTL-Tankhalts, an dem der Zug gerade wartet, und die Station; sonst nil.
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

--- Zugzustand geändert (trains/init.lua): Ankunft an einer Tankstelle merken, Abfahrt vergessen.
function RefuelTarget.state_changed(train)
  local refueling = storage.trains.refueling
  if not refueling then
    refueling = {}
    storage.trains.refueling = refueling
  end
  local _, station = fuel_wait_index(train)
  if station then
    refueling[train.id] = train
    RefuelLock.set(train, station) -- Station bietet auch Treibstoff an: Wagen sperren, solange er tankt
  else
    refueling[train.id] = nil
  end
end

--- Heartbeat: wartende Züge prüfen und losschicken, sobald das Ziel erreicht ist.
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
