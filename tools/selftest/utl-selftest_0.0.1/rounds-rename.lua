-- Self-test R59: rename a UTL train stop (window, remote "rename_station"). Own surface: a train
-- with a group waits at the stop, its partner waits elsewhere, one is in manual mode, one has no group. With a second stop of
-- the same name the schedules stay.
local Rename = {}

local function stop_at(s, force, name, x, y)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, y + 2 }, direction = 4, force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

local function train_at(s, force, y, name, opts)
  for x = -31, 41, 2 do s.create_entity({ name = "straight-rail", position = { x, y }, direction = 4, force = force }) end
  local loco = s.create_entity({ name = "locomotive", position = { 13, y }, direction = 4, force = force }) --[[@as LuaEntity]]
  loco.insert({ name = "coal", count = 50 })
  local wait = { { type = "time", ticks = 1000000 } }
  local schedule = loco.train.get_schedule()
  if opts.group then schedule.group = opts.group end
  if opts.single then
    schedule.set_records({ { station = name, wait_conditions = wait } })
  elseif (schedule.get_record_count() or 0) == 0 then
    schedule.set_records({ { station = "R59-weit", wait_conditions = wait }, { station = name, wait_conditions = wait } })
  end
  schedule.go_to_station(opts.current)
  if #schedule.get_interrupts() > 0 then return loco.train end -- comes with the group
  schedule.add_interrupt({ name = "R59-" .. y, conditions = { { type = "specific_destination_full", station = name } },
    targets = { { station = name, wait_conditions = wait } }, inside_interrupt = false })
  loco.train.manual_mode = opts.manual == true
  return loco.train
end

function Rename.build()
  local s = game.create_surface("utl-selftest-r59")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  local r = { next = game.tick + 600, step = 0 }
  r.waits = train_at(s, force, 1, "R59-alt", { group = "R59-G", current = 2 })
  r.manual = train_at(s, force, 21, "R59-alt", { group = "R59-H", current = 2, manual = true })
  r.partner = train_at(s, force, 31, "R59-alt", { group = "R59-G", current = 1 })
  local partner = r.partner.get_schedule()
  partner.add_record({ station = "R59-weit", temporary = true, wait_conditions = { { type = "time", ticks = 1000000 } }, index = { schedule_index = 1 } })
  partner.go_to_station(1)
  r.single = train_at(s, force, 11, "R59-einzeln", { single = true, current = 1 })
  r.stop, r.second = stop_at(s, force, "R59-alt", 20, 1), stop_at(s, force, "R59-alt", 20, 21)
  r.single_stop, r.far = stop_at(s, force, "R59-einzeln", 20, 11), stop_at(s, force, "R59-weit", 20, 31)
  return r
end

local function names(train)
  local schedule = train.get_schedule()
  local interrupt = schedule.get_interrupts()[1]
  return schedule.get_records()[2].station .. "/" .. interrupt.targets[1].station .. "/" .. interrupt.conditions[1].station
end

function Rename.watch(r, check)
  if not r or r.done then return true end
  if game.tick < r.next then return false end
  r.next = game.tick + 120
  r.step = r.step + 1
  local rename = function(stop, name) return remote.call("utl", "rename_station", stop.unit_number, name) end
  if r.step == 1 then
    check("R59 zug steht an der haltestelle", r.waits.station == r.stop, tostring(r.waits.state))
    check("R59 leerer name wird abgelehnt", rename(r.stop, "  ") == false and r.stop.backer_name == "R59-alt")
    rename(r.second, "R59-anders")
    check("R59 zweite haltestelle mit dem namen: fahrpläne bleiben", names(r.waits) == "R59-alt/R59-alt/R59-alt", names(r.waits))
  elseif r.step == 2 then
    r.arrived = r.waits.station == r.stop
    rename(r.single_stop, "R59-allein")
    local single = r.single.get_schedule()
    check("R59 zug ohne gruppe wartet ungestört weiter", r.single.station == r.single_stop and single.ticks_in_station > 60
      and single.get_records()[1].station == "R59-allein" and #single.get_interrupts() == 1, single.ticks_in_station)
    rename(r.stop, "R59-neu")
    local partner = r.partner.get_schedule()
    local records = partner.get_records() -- in between there may be a stop that the interrupt has added
    local first, last = records[1], records[#records]
    check("R59 partner in der gruppe: zusätzlicher halt und ziel bleiben", partner.current == 1 and first.temporary
      and last.station == "R59-neu" and partner.group == "R59-G", serpent.line(records))
    for name, train in pairs({ automatik = r.waits, hand = r.manual }) do
      check("R59 fahrplan zieht mit: " .. name, names(train) == "R59-neu/R59-neu/R59-neu", names(train))
      check("R59 zuggruppe bleibt: " .. name, (train.get_schedule().group or ""):find("^R59%-") ~= nil, train.get_schedule().group)
      check("R59 ziel bleibt: " .. name, train.get_schedule().current == 2, train.get_schedule().current)
    end
    check("R59 handbetrieb bleibt", r.manual.manual_mode == true and r.waits.manual_mode == false)
  else
    check("R59 zug steht danach immer noch da", r.arrived and r.waits.station == r.stop
      and r.waits.state == defines.train_state.wait_station, tostring(r.waits.state))
    check("R59 partner steht danach immer noch da", r.partner.station == r.far and r.partner.state == defines.train_state.wait_station)
    r.done = true
    return true
  end
  return false
end

return Rename
