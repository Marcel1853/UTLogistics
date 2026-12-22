-- Self-test R48 (GitHub #14 and #16): two trains to the same provider, two items, locked slots.
--   #14: The job output only shows the job of the train that is loading right now, not the sum of both trains.
--   #16: Locked slots apply per item: 40 slots, 2 locked, 2 items → at most 36 slots ordered, and
--        with the ordered amount in the wagon there is still room for every item.
-- Layout: straight line with a signal in front of the provider; the second train waits there, the first one loads.
local Job = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local LINE = 1
local LOCKED = 2

local function stop(s, force, name, x, east)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, LINE + (east and 2 or -2) }, direction = east and 4 or 12,
    force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

local function train(s, force, x, depot)
  local front = s.create_entity({ name = "locomotive", position = { x, LINE }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagon = s.create_entity({ name = "cargo-wagon", position = { x - 7, LINE }, direction = 4, force = force })
  local back = s.create_entity({ name = "locomotive", position = { x - 14, LINE }, direction = 12, force = force }) --[[@as LuaEntity]]
  front.insert({ name = "coal", count = 150 })
  back.insert({ name = "coal", count = 150 })
  local schedule = front.train.get_schedule()
  schedule.add_record({ station = depot, wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  front.train.manual_mode = false
  return { train = front.train, wagon = wagon }
end

--- Items on the job output of a train stop: { [name] = value } (without UTL signals).
local function goods_at(e)
  local found = e.surface.find_entities_filtered({ name = "utl-station-output", position = e.position, radius = 4 })[1]
  if not found then return {} end
  local behavior = found.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
  local section = behavior.get_section(1)
  local out = {}
  for _, filter in pairs(section and section.filters or {}) do
    if filter.value and filter.value.type ~= "virtual" then out[filter.value.name] = filter.min end
  end
  return out
end

function Job.build()
  local s = game.create_surface("utl-selftest-r48")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 5)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  for x = -130, 130, 2 do s.create_entity({ name = "straight-rail", position = { x, LINE }, direction = 4, force = force }) end
  for _, side in ipairs({ { LINE + 1.5, 12 }, { LINE - 1.5, 4 } }) do
    s.create_entity({ name = "rail-signal", position = { 50.5, side[1] }, direction = side[2], force = force })
  end
  local depots = { stop(s, force, "R48-Depot-1", 20, true), stop(s, force, "R48-Depot-2", -20, true) }
  local prov, req = stop(s, force, "R48-Anbieter", 100, true), stop(s, force, "R48-Abnehmer", -100, false)
  local c = s.create_entity({ name = "constant-combinator", position = { 103.5, LINE + 5.5 }, force = force }) --[[@as LuaEntity]]
  local behavior = c.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
  for i, item in ipairs({ "iron-plate", "copper-plate" }) do
    behavior.get_section(1).set_slot(i, { value = { type = "item", name = item, quality = "normal", comparator = "=" }, min = 20000 })
  end
  c.get_wire_connector(W.circuit_green, true).connect_to(prov.get_wire_connector(W.circuit_green, true))
  local function cfg(e, changes) changes.network = "R48"; remote.call("utl", "configure_station", e.unit_number, changes) end
  for _, depot in ipairs(depots) do cfg(depot, { mode = "depot" }) end
  cfg(prov, { mode = "station", provide = true, request = false, locked_slots = LOCKED })
  cfg(req, { mode = "station", provide = false, request = true, request_threshold = 100 })
  return { start = game.tick, prov = prov, req = req,
    trains = { train(s, force, 14, "R48-Depot-1"), train(s, force, -26, "R48-Depot-2") } }
end

local function finish(r)
  r.done = true
  for i = 1, 2 do remote.call("utl", "set_request", r.req.unit_number, i, nil) end
  for _, t in ipairs(r.trains) do if t.train.valid then t.train.manual_mode = true end end
end

--- Returns true when R48 is finished.
function Job.watch(r, check)
  if not r or r.done then return true end
  -- demand only when both trains are in the depot
  if not r.requested and game.tick - r.start > 900 then
    r.requested = true
    remote.call("utl", "set_request", r.req.unit_number, 1, { type = "item", name = "iron-plate" }, 2400)
    remote.call("utl", "set_request", r.req.unit_number, 2, { type = "item", name = "copper-plate" }, 3000)
  end
  local mine, loading = 0, nil
  for _, d in pairs(remote.call("utl", "get_deliveries")) do
    if d.provider == r.prov.unit_number then
      mine = mine + 1
      if d.state == "loading" then loading = d end
      if d.state == "to_provider" and mine == 1 and not r.way then
        r.way = true
        check("R48 ohne zug am bahnsteig keine waren an der ausgabe", next(goods_at(r.prov)) == nil, serpent.line(goods_at(r.prov)))
      end
    end
  end
  if loading and mine == 2 then r.seen = r.seen or game.tick end
  if loading and r.seen and game.tick - r.seen > 120 then
    local out, same, goods, slots = goods_at(r.prov), true, 0, 0
    for key, amount in pairs(loading.manifest) do
      local name = key:match("^item|([^|]+)|")
      goods, slots = goods + 1, slots + math.ceil(amount / 100)
      same = same and out[name] == amount
    end
    for _ in pairs(out) do goods = goods - 1 end
    check("R48 ausgabe = auftrag des ladenden zugs, zweiter zug zählt nicht mit", same and goods == 0,
      serpent.line(out) .. " auftrag " .. serpent.line(loading.manifest))
    check("R48 abnehmer: keine waren, solange kein zug dort entlädt", next(goods_at(r.req)) == nil)
    check("R48 gesperrte slots je ware: 36 von 40 slots bestellt", slots == 36, slots)
    local wagon
    for _, t in ipairs(r.trains) do if t.train.valid and t.train.id == loading.train_id then wagon = t.wagon end end
    local inventory = wagon and wagon.get_inventory(CARGO)
    local room = inventory ~= nil
    for key, amount in pairs(loading.manifest) do
      local name = key:match("^item|([^|]+)|")
      room = room and inventory.insert({ name = name, count = amount }) == amount
    end
    for key in pairs(loading.manifest) do
      local name = key:match("^item|([^|]+)|")
      room = room and inventory.get_insertable_count(name) == LOCKED * 100
    end
    check("R48 volle bestellung im wagen: je ware noch 2 slots für greifarme frei", room)
    finish(r)
  elseif game.tick - r.start > 20000 then
    check("R48 zwei züge zum selben anbieter", false, mine .. " lieferungen, laden " .. tostring(loading ~= nil))
    finish(r)
  end
  return r.done
end

return Job
