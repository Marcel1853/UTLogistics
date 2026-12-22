--- Schedule helpers. Deliveries are inserted into the existing schedule as *temporary*
--- stops: the own schedule of the train (depot, group, interrupts) is kept, and
--- the stops disappear by themselves after leaving. Temporary stops only apply to this
--- train, even if it is in a train group (checked headless).
---
--- Two records per stop: a rail waypoint right in front of the train stop (without waiting), so that
--- the train goes to exactly this one if several have the same name, then the station itself.
local Util = require("scripts.lib.util")
local OwnRecords = require("scripts.trains.own-records")

local Schedule = {}

-- Fuel station: until all locomotives are full or nothing has happened for 30 s (an empty chest should not
-- hold the train). Inactivity instead of passed time – like everywhere else: while it is still
-- refuelling, the time does not run.
local FUEL_WAIT = {
  { type = "fuel_full" },
  { type = "inactivity", ticks = 30 * 60, compare_type = "or" },
}

-- Cleanup: until the items this station accepts are gone (per item "= 0", all with AND),
-- at most 30 s without activity in the cargo (full chest). Deliberately not "empty":
-- on a route through several cleanups the rest stays in the train for the next station.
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

--- Only the station record, without a rail waypoint: for the elevator stop and stops behind the
--- elevator. SE deletes all rail records when going through; the waypoint in front of the requester is
--- added after arriving on the other side (compat/space-exploration.lua).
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

--- Append an inactivity condition (seconds without a change of the cargo; 0/nil = none).
--- `mode` "or" = cargo OR inactivity, otherwise "and" = cargo AND inactivity. Inactivity instead of
--- plain time: while inserters/pumps are still working, the time does not run.
local function with_timeout(conditions, seconds, mode)
  if seconds and seconds > 0 then
    conditions[#conditions + 1] = { type = "inactivity", ticks = seconds * 60, compare_type = mode == "or" and "or" or "and" }
  end
  return conditions
end

--- Wait conditions at the provider: every item of the manifest at least in the ordered amount
--- (items: item_count, fluids: fluid_count), all combined with AND.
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

--- Insert (optional fuel station →) provider → requester after the current stop and
--- send the train. `timeouts` = { load = s, unload = s, mode = "and" | "or" } (0 = no time).
--- `via` (Space Exploration): { here, there } = elevator stops; then provider → elevator → requester.
--- The way back through the elevator is set by compat/se-home.lua at departure on the other side.
--- `pickup2` (second provider): { stop, first = share of the first provider }; the first stop loads
--- up to that share, the second up to the total amount `manifest`.
--- Returns true on success.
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

--- Wait conditions for add-ons and for restoring after a rebuild (train-change.lua).
function Schedule.loading_wait(manifest, timeouts)
  timeouts = timeouts or {}
  return with_timeout(loading_conditions(manifest), timeouts.load, timeouts.mode)
end

function Schedule.unloading_wait(timeouts)
  timeouts = timeouts or {}
  return with_timeout({ { type = "empty" } }, timeouts.unload, timeouts.mode)
end

--- Insert one stop at position `index`: `target` = train stop (LuaEntity, with a rail
--- waypoint in front) or { rail = LuaEntity, rail_direction = … } (only the rail). Returns the
--- index after the inserted stop.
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

--- Insert the stops `legs` = list { stop = LuaEntity, wait = wait conditions } after the current stop
--- and send the train (set the schedule of a delivery again after a rebuild).
function Schedule.send_legs(train, legs)
  local schedule = train.get_schedule()
  if not (schedule and legs[1]) then return false end
  local first = (schedule.current or 0) + 1
  local index = first
  for _, leg in ipairs(legs) do index = add_stop(schedule, index, leg.stop, leg.wait) end
  schedule.go_to_station(first)
  return true
end

--- Change the manifest of a running job (top up): replace the wait conditions of the
--- provider stop with those of the new manifest. It looks for the temporary stop with
--- the name of the provider's train stop starting at the current record. First append the new
--- conditions, then remove the old ones – in between both apply, so the train does not
--- leave early (all in the same tick).
--- Returns true if the stop was found and changed.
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
  -- order of the parameters: (record_position, condition_index, …)
  for i, condition in ipairs(wanted) do
    local index = old + i
    schedule.add_wait_condition(position, index, condition.type)
    schedule.change_wait_condition(position, index, condition)
  end
  for i = old, 1, -1 do schedule.remove_wait_condition(position, i) end
  return true
end

--- Service trip: (fuel station →) (cleanup route →) then continue with the own schedule
--- (usually back to the depot). `cleanup_route` = list { stop, wares } from cleanup-route.lua.
--- Returns true on success.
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

--- Only set a rail waypoint in front of `stop`; after that the train continues with its
--- schedule – so with the same station name exactly to this train stop.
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

--- Set a rail waypoint in front of `stop` directly before the schedule stop `index` (the train is
--- already going there): that way it reaches exactly this train stop, even if several have the same name.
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

--- Arrived in the depot: remove all permanent stops except the depot (GitHub #12: stops set by hand would
--- otherwise make the train go back and forth between depot and destination without ever becoming a UTL train
--- again). Interrupts and temporary stops stay. Returns the number of removed stops.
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

--- Remove all temporary stops created by UTL (not those of an add-on or of an
--- interrupt, see own-records.lua).
function Schedule.clear(train)
  OwnRecords.clear(train)
end

return Schedule
