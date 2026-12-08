--- Fahrplan-Helfer. Lieferungen werden als *temporäre* Halte in den vorhandenen Fahrplan
--- eingefügt: Der eigene Fahrplan des Zugs (Depot, Gruppe, Interrupts) bleibt erhalten, und
--- die Halte verschwinden nach dem Abfahren von selbst. Temporäre Halte gelten nur für diesen
--- Zug, auch wenn er in einer Zuggruppe ist (headless geprüft).
---
--- Pro Halt zwei Einträge: ein Schienen-Wegpunkt direkt vor der Haltestelle (ohne Warten), damit
--- der Zug bei gleichnamigen Haltestellen genau diese anfährt, danach die Station selbst.
local Util = require("scripts.lib.util")
local OwnRecords = require("scripts.trains.own-records")

local Schedule = {}

-- Tankstelle: bis alle Loks voll sind oder sich 30 s nichts mehr tut (leere Kiste soll den Zug nicht
-- festhalten). Inaktivität statt vergangener Zeit – wie überall sonst (Wunsch Marcel): solange noch
-- getankt wird, läuft die Zeit nicht.
local FUEL_WAIT = {
  { type = "fuel_full" },
  { type = "inactivity", ticks = 30 * 60, compare_type = "or" },
}

-- Cleanup: bis die Waren, die diese Station annimmt, weg sind (je Ware „= 0“, alle mit UND),
-- höchstens 30 s ohne Bewegung in der Ladung (volle Kiste). Wie bei LTN Cleanup nicht „leer“:
-- auf einer Route über mehrere Cleanups bleibt der Rest für die nächste Station im Zug.
local function cleanup_conditions(wares)
  local conditions = {}
  for _, ware in ipairs(wares) do
    local fluid = ware.kind == "fluid"
    conditions[#conditions + 1] = {
      type = fluid and "fluid_count" or "item_count",
      condition = {
        first_signal = fluid and { type = "fluid", name = ware.name } or { type = "item", name = ware.name, quality = ware.quality },
        comparator = "=",
        constant = 0,
      },
    }
  end
  conditions[#conditions + 1] = { type = "inactivity", ticks = 30 * 60, compare_type = "or" }
  return conditions
end

--- Nur der Stations-Eintrag, ohne Schienen-Wegpunkt: für den Aufzug-Halt und Halte hinter dem
--- Aufzug. SE löscht beim Durchfahren alle Schienen-Einträge; der Wegpunkt vor dem Abnehmer kommt
--- nach der Ankunft drüben dazu (compat/space-exploration.lua).
local function add_station(schedule, index, stop, wait_conditions)
  OwnRecords.add(schedule, {
    station = stop.backer_name,
    temporary = true,
    wait_conditions = wait_conditions,
    index = { schedule_index = index },
  })
  return index + 1
end

local function add_stop(schedule, index, stop, wait_conditions)
  local rail = stop.connected_rail
  if rail then
    OwnRecords.add(schedule, {
      rail = rail,
      rail_direction = stop.connected_rail_direction,
      temporary = true,
      wait_conditions = {},
      index = { schedule_index = index },
    })
    index = index + 1
  end
  OwnRecords.add(schedule, {
    station = stop.backer_name,
    temporary = true,
    wait_conditions = wait_conditions,
    index = { schedule_index = index },
  })
  return index + 1
end

--- Inaktivitäts-Bedingung anhängen (Sekunden ohne Änderung an der Ladung; 0/nil = keine).
--- `mode` „or“ = Fracht ODER Inaktivität, sonst „and“ = Fracht UND Inaktivität. Inaktivität statt
--- reiner Zeit (Wunsch Marcel): solange Greifarme/Pumpen noch arbeiten, läuft die Zeit nicht.
local function with_timeout(conditions, seconds, mode)
  if seconds and seconds > 0 then
    conditions[#conditions + 1] = { type = "inactivity", ticks = seconds * 60, compare_type = mode == "or" and "or" or "and" }
  end
  return conditions
end

--- Wartebedingungen beim Anbieter: jede Ware der Ladeliste mindestens in bestellter Menge
--- (Items: item_count, Flüssigkeiten: fluid_count), alle mit UND verknüpft.
local function loading_conditions(manifest)
  local conditions = {}
  for key, amount in pairs(manifest) do
    local kind, name, quality = Util.split_key(key)
    local signal = kind == "fluid" and { type = "fluid", name = name } or { type = "item", name = name, quality = quality }
    conditions[#conditions + 1] = {
      type = kind == "fluid" and "fluid_count" or "item_count",
      condition = { first_signal = signal, comparator = "≥", constant = amount },
    }
  end
  return conditions
end

--- (Optional Tankstelle →) Anbieter → Abnehmer hinter dem aktuellen Halt einfügen und
--- losschicken. `timeouts` = { load = s, unload = s, mode = "and" | "or" } (0 = keine Zeit).
--- `via` (Space Exploration): { here, there } = Aufzug-Halte; dann Anbieter → Aufzug → Abnehmer.
--- Den Rückweg durch den Aufzug setzt compat/se-home.lua bei der Abfahrt drüben.
--- `pickup2` (zweiter Anbieter): { stop, first = Anteil des ersten Anbieters }; am ersten Halt wird
--- bis zu dessen Anteil geladen, am zweiten bis zur Gesamtmenge `manifest`.
--- Liefert true bei Erfolg.
function Schedule.send(train, provider_stop, requester_stop, manifest, fuel_stop, timeouts, via, pickup2)
  local schedule = train.get_schedule()
  if not schedule then return false end
  local first = (schedule.current or 0) + 1
  local index = first
  if fuel_stop then index = add_stop(schedule, index, fuel_stop, FUEL_WAIT) end
  timeouts = timeouts or {}
  index = add_stop(schedule, index, provider_stop,
    with_timeout(loading_conditions(pickup2 and pickup2.first or manifest), timeouts.load, timeouts.mode))
  if pickup2 then
    index = add_stop(schedule, index, pickup2.stop, with_timeout(loading_conditions(manifest), timeouts.load, timeouts.mode))
  end
  local unload = with_timeout({ { type = "empty" } }, timeouts.unload, timeouts.mode)
  if via then
    index = add_station(schedule, index, via.here, {})
    add_station(schedule, index, requester_stop, unload)
  else
    add_stop(schedule, index, requester_stop, unload)
  end
  schedule.go_to_station(first)
  return true
end

--- Wartebedingungen für Add-ons und das Wiederherstellen nach einem Umbau (train-change.lua).
function Schedule.loading_wait(manifest, timeouts)
  timeouts = timeouts or {}
  return with_timeout(loading_conditions(manifest), timeouts.load, timeouts.mode)
end

function Schedule.unloading_wait(timeouts)
  timeouts = timeouts or {}
  return with_timeout({ { type = "empty" } }, timeouts.unload, timeouts.mode)
end

--- Einen Halt an Position `index` einfügen: `target` = Haltestelle (LuaEntity, mit Schienen-
--- Wegpunkt davor) oder { rail = LuaEntity, rail_direction = … } (nur das Gleis). Liefert den
--- Index hinter dem eingefügten Halt.
function Schedule.insert(schedule, index, target, wait_conditions)
  if target.object_name == "LuaEntity" then return add_stop(schedule, index, target, wait_conditions or {}) end
  OwnRecords.add(schedule, {
    rail = target.rail,
    rail_direction = target.rail_direction,
    temporary = true,
    wait_conditions = wait_conditions or {},
    index = { schedule_index = index },
  })
  return index + 1
end

--- Halte `legs` = Liste { stop = LuaEntity, wait = Wartebedingungen } hinter dem aktuellen Halt
--- einfügen und losschicken (Fahrplan einer Lieferung nach einem Umbau neu setzen).
function Schedule.send_legs(train, legs)
  local schedule = train.get_schedule()
  if not (schedule and legs[1]) then return false end
  local first = (schedule.current or 0) + 1
  local index = first
  for _, leg in ipairs(legs) do index = add_stop(schedule, index, leg.stop, leg.wait) end
  schedule.go_to_station(first)
  return true
end

--- Ladeliste eines laufenden Auftrags ändern (Nachladen): die Wartebedingungen des
--- Anbieter-Halts durch die der neuen Ladeliste ersetzen. Gesucht wird der temporäre Halt mit
--- dem Namen der Anbieter-Haltestelle ab dem aktuellen Eintrag. Erst die neuen Bedingungen
--- anhängen, dann die alten entfernen – dazwischen gilt beides, der Zug fährt also nicht
--- vorzeitig los (alles im selben Tick).
--- Liefert true, wenn der Halt gefunden und geändert wurde.
function Schedule.update_loading(train, provider_stop, manifest, timeouts)
  if not (train.valid and provider_stop and provider_stop.valid) then return false end
  local schedule = train.get_schedule()
  if not schedule then return false end
  local name = provider_stop.backer_name
  local count = schedule.get_record_count() or 0
  local position = nil
  for i = math.max(schedule.current or 1, 1), count do
    local record = schedule.get_record({ schedule_index = i })
    if record and record.temporary and record.station == name then
      position = { schedule_index = i }
      break
    end
  end
  if not position then return false end

  timeouts = timeouts or {}
  local wanted = with_timeout(loading_conditions(manifest), timeouts.load, timeouts.mode)
  local old = schedule.get_wait_condition_count(position) or 0
  -- Reihenfolge der Parameter: (record_position, condition_index, …)
  for i, condition in ipairs(wanted) do
    local index = old + i
    schedule.add_wait_condition(position, index, condition.type)
    schedule.change_wait_condition(position, index, condition)
  end
  for i = old, 1, -1 do schedule.remove_wait_condition(position, i) end
  return true
end

--- Dienstfahrt: (Tankstelle →) (Cleanup-Route →) danach weiter mit dem eigenen Fahrplan
--- (in der Regel zurück ins Depot). `cleanup_route` = Liste { stop, wares } aus cleanup-route.lua.
--- Liefert true bei Erfolg.
function Schedule.send_service(train, fuel_stop, cleanup_route)
  local schedule = train.get_schedule()
  if not schedule or not (fuel_stop or cleanup_route) then return false end
  local first = (schedule.current or 0) + 1
  local index = first
  if fuel_stop then index = add_stop(schedule, index, fuel_stop, FUEL_WAIT) end
  for _, leg in ipairs(cleanup_route or {}) do index = add_stop(schedule, index, leg.stop, cleanup_conditions(leg.wares)) end
  schedule.go_to_station(first)
  return true
end

--- Nur einen Schienen-Wegpunkt vor `stop` setzen; danach fährt der Zug mit seinem Fahrplan
--- weiter – bei gleichem Stationsnamen also genau zu dieser Haltestelle.
function Schedule.send_waypoint(train, stop)
  local schedule = train.get_schedule()
  local rail = stop.connected_rail
  if not (schedule and rail) then return false end
  local index = (schedule.current or 0) + 1
  OwnRecords.add(schedule, {
    rail = rail,
    rail_direction = stop.connected_rail_direction,
    temporary = true,
    wait_conditions = {},
    index = { schedule_index = index },
  })
  schedule.go_to_station(index)
  return true
end

--- Schienen-Wegpunkt vor `stop` direkt vor den Fahrplan-Halt `index` setzen (der Zug fährt
--- schon dorthin): er erreicht so genau diese Haltestelle, auch wenn mehrere gleich heißen.
function Schedule.waypoint_before(train, stop, index)
  local schedule = train.get_schedule()
  local rail = stop.connected_rail
  if not (schedule and rail) then return false end
  OwnRecords.add(schedule, {
    rail = rail,
    rail_direction = stop.connected_rail_direction,
    temporary = true,
    wait_conditions = {},
    index = { schedule_index = index },
  })
  schedule.go_to_station(index)
  return true
end

--- Im Depot angekommen: alle festen Halte außer dem Depot entfernen (GitHub #12: von Hand gesetzte Halte ließen
--- den Zug sonst zwischen Depot und Ziel pendeln, ohne je wieder ein UTL-Zug zu werden). Interrupts und
--- temporäre Halte bleiben. Liefert die Zahl der entfernten Halte.
function Schedule.depot_only(train, depot_name)
  local schedule = train.get_schedule()
  if not schedule then return 0 end
  local removed = 0
  for i = schedule.get_record_count() or 0, 1, -1 do
    local record = schedule.get_record({ schedule_index = i })
    if record and not record.temporary and record.station ~= depot_name then
      schedule.remove_record({ schedule_index = i })
      removed = removed + 1
    end
  end
  return removed
end

--- Alle von UTL angelegten temporären Halte entfernen (nicht die eines Add-ons oder einer
--- Unterbrechung, siehe own-records.lua).
function Schedule.clear(train)
  OwnRecords.clear(train)
end

return Schedule
