-- Self-test R53 (GitHub #22): fuel station with "offer fuel" and "request fuel". Own surface.
--   * only locomotive fuel above the requested amount (reserve) is offered,
--   * as long as a train refuels there, its wagons are locked, after that free again,
--   * "max. trains" = 1: while it refuels, the second train gets no job there,
--   * a train low on fuel picks up there: no additional refuelling stop before loading,
local FuelRound = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local LINE = 1
local COAL = "item|coal|normal"

local function stop(s, force, name, x, y, east)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, y }, direction = east and 4 or 12,
    force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

local function cfg(e, changes)
  changes.network = "R53"
  remote.call("utl", "configure_station", e.unit_number, changes)
end

local function station_of(e) return remote.call("utl", "get_station", e.unit_number) --[[@as table]] end

--- Train (locomotive, wagon, locomotive) with the front locomotive at `x`, home `depot`, `coal` coal per locomotive.
local function train(s, force, x, depot, coal)
  local l1 = s.create_entity({ name = "locomotive", position = { x, LINE }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagon = s.create_entity({ name = "cargo-wagon", position = { x - 7, LINE }, direction = 4, force = force }) --[[@as LuaEntity]]
  local l2 = s.create_entity({ name = "locomotive", position = { x - 14, LINE }, direction = 12, force = force }) --[[@as LuaEntity]]
  l1.insert({ name = "coal", count = coal })
  l2.insert({ name = "coal", count = coal })
  local schedule = l1.train.get_schedule()
  schedule.add_record({ station = depot, wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  l1.train.manual_mode = false
  return { l1 = l1, wagon = wagon, l2 = l2 }
end

local function set_coal(t, count)
  for _, loco in pairs({ t.l1, t.l2 }) do
    local inventory = loco.get_fuel_inventory()
    inventory.clear()
    inventory.insert({ name = "coal", count = count })
  end
end

local function bar(t) return t.wagon.get_inventory(CARGO).get_bar() end

function FuelRound.build()
  local s = game.create_surface("utl-selftest-r53")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 4)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  for x = -85, 85, 2 do s.create_entity({ name = "straight-rail", position = { x, LINE }, direction = 4, force = force }) end
  local depot = stop(s, force, "R53-Depot", 10, LINE + 2, true)
  local back = stop(s, force, "R53-Depot", -10, LINE - 2, false) -- way back from the east: stop in the opposite direction
  local depot2 = stop(s, force, "R53-Depot 2", -30, LINE + 2, true)
  local fuel = stop(s, force, "R53-Tankstelle", 60, LINE + 2, true)
  local req = stop(s, force, "R53-Abnehmer", -60, LINE - 2, false)
  local chest = s.create_entity({ name = "steel-chest", position = { 55.5, LINE + 5.5 }, force = force }) --[[@as LuaEntity]]
  chest.insert({ name = "coal", count = 1400 })
  chest.insert({ name = "iron-plate", count = 500 })
  chest.get_wire_connector(W.circuit_green, true).connect_to(fuel.get_wire_connector(W.circuit_green, true))
  cfg(depot, { mode = "depot" })
  cfg(back, { mode = "depot" })
  cfg(depot2, { mode = "depot" })
  remote.call("utl", "set_request", fuel.unit_number, 1, { type = "item", name = "coal" }, 400)
  cfg(fuel, { mode = "fuel", fuel_request = true, fuel_provide = true, provide_threshold = 1, max_trains = 1 })
  cfg(req, { mode = "station", provide = false, request = true, request_threshold = 100 })
  return { start = game.tick, fuel = fuel, req = req,
    first = train(s, force, 4, "R53-Depot", 30), second = train(s, force, -36, "R53-Depot 2", 150) }
end

local function delivery_of(r)
  for _, d in pairs(remote.call("utl", "get_deliveries")) do
    if d.requester == r.req.unit_number then return d end
  end
  return nil
end

--- Returns true when R53 is finished.
function FuelRound.watch(r, check)
  if not r or r.done then return true end
  local t = r.first.l1.valid and r.first.l1.train
  local at_fuel = t and t.state == defines.train_state.wait_station and t.station == r.fuel
  if not r.refuel and at_fuel then
    r.refuel = game.tick
    local station = station_of(r.fuel)
    check("R53 angeboten wird nur lok-treibstoff über der reserve",
      station.provide[COAL] == 1000 and table_size(station.provide) == 1 and next(station.request) == nil, serpent.line(station.provide))
    check("R53 wagen beim tanken gesperrt", bar(r.first) == 1, bar(r.first))
    remote.call("utl", "set_request", r.req.unit_number, 1, { type = "item", name = "coal" }, 1000)
  elseif r.refuel and not r.free and game.tick - r.refuel > 600 then
    r.free = game.tick
    check("R53 max. züge zählt den tankenden zug mit", at_fuel and delivery_of(r) == nil)
    remote.call("utl", "set_request", r.req.unit_number, 1, nil, 0)
    for _, e in pairs(r.second) do e.destroy() end -- otherwise in the way of the first train
    set_coal(r.first, 150) -- full: drives on to the depot
  elseif r.free and not r.ordered and t and t.state == defines.train_state.wait_station and not at_fuel then
    check("R53 wagen nach dem tanken wieder frei", bar(r.first) > 1, bar(r.first))
    r.ordered = game.tick
    set_coal(r.first, 30) -- low again: the fuel station is now the provider at the same time
    remote.call("utl", "set_request", r.req.unit_number, 1, { type = "item", name = "coal" }, 1000)
  elseif r.ordered and not r.loading then
    local d = delivery_of(r)
    if d and not r.halts then
      r.halts = 0
      for _, record in pairs(t.get_schedule().get_records()) do
        if record.station == "R53-Tankstelle" then r.halts = r.halts + 1 end
      end
    end
    if d and d.state == "loading" then
      r.loading = true
      check("R53 tankstelle liefert treibstoff", d.provider == r.fuel.unit_number and d.manifest[COAL] == 1000, serpent.line(d.manifest))
      check("R53 kein eigener tankhalt, wenn dort geladen wird", r.halts == 1, r.halts)
      check("R53 wagen beim laden nicht gesperrt", bar(r.first) > 1, bar(r.first))
      r.first.wagon.get_inventory(CARGO).insert({ name = "coal", count = 1000 })
      set_coal(r.first, 150)
    end
  elseif r.loading and delivery_of(r) and delivery_of(r).state == "unloading" then
    check("R53 treibstoff kommt beim abnehmer an", r.first.wagon.get_inventory(CARGO).get_item_count("coal") == 1000)
    r.done = true
    t.manual_mode = true
  end
  if not r.done and game.tick - r.start > 20000 then
    r.done = true
    check("R53 ablauf", false, serpent.line({ refuel = r.refuel, free = r.free, ordered = r.ordered, halts = r.halts, loading = r.loading }))
  end
  return r.done
end

return FuelRound
