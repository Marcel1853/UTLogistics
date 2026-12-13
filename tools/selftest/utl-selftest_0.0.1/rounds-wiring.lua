-- Selbsttest R57 (13.12.2026, GitHub #25): Verkabelung aus dem Issue. Kisten an Grün, die Haltestelle gibt den Zuginhalt
-- ans rote Kabel, von dort geht es in einen Rechen-Kombinator. Die Kiste füllt sich langsam, während der Zug lädt.
--   * Zu keinem Zeitpunkt darf mehr angeboten werden, als in der Kiste liegt – auch nicht im Tick der Abfahrt,
--   * die nächste Lieferung bestellt nicht mehr, als da ist.
local Wiring = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local LINE = 1
local IRON = "item|iron-plate|normal"

local function stop(s, force, name, x, y, east)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, y }, direction = east and 4 or 12,
    force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

local function connect(a, a_id, b, b_id) a.get_wire_connector(a_id, true).connect_to(b.get_wire_connector(b_id, true)) end

function Wiring.build()
  local s = game.create_surface("utl-selftest-r57")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 4)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  for x = -85, 85, 2 do s.create_entity({ name = "straight-rail", position = { x, LINE }, direction = 4, force = force }) end
  local depot = stop(s, force, "R57-Depot", 10, LINE + 2, true)
  local prov = stop(s, force, "R57-Mine", 60, LINE + 2, true)
  local req = stop(s, force, "R57-Abnehmer", -60, LINE - 2, false)
  local chest = s.create_entity({ name = "steel-chest", position = { 55.5, LINE + 5.5 }, force = force }) --[[@as LuaEntity]]
  chest.insert({ name = "iron-plate", count = 600 })
  local arith = s.create_entity({ name = "arithmetic-combinator", position = { 59.5, LINE + 7 }, force = force }) --[[@as LuaEntity]]
  connect(chest, W.circuit_green, prov, W.circuit_green)
  connect(prov, W.circuit_red, arith, W.combinator_input_red)
  prov.get_or_create_control_behavior().read_from_train = true
  local function cfg(e, changes) changes.network = "R57"; remote.call("utl", "configure_station", e.unit_number, changes) end
  cfg(depot, { mode = "depot" })
  cfg(prov, { mode = "station", provide = true, request = false, provide_threshold = 1, output = true })
  cfg(req, { mode = "station", provide = false, request = true, request_threshold = 100 })
  remote.call("utl", "set_request", req.unit_number, 1, { type = "item", name = "iron-plate" }, 2000)
  local l1 = s.create_entity({ name = "locomotive", position = { 4, LINE }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagon = s.create_entity({ name = "cargo-wagon", position = { -3, LINE }, direction = 4, force = force })
  local l2 = s.create_entity({ name = "locomotive", position = { -10, LINE }, direction = 12, force = force }) --[[@as LuaEntity]]
  l1.insert({ name = "coal", count = 150 })
  l2.insert({ name = "coal", count = 150 })
  local schedule = l1.train.get_schedule()
  schedule.add_record({ station = "R57-Depot", wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  l1.train.manual_mode = false
  storage.r57 = { start = game.tick, loco = l1, wagon = wagon, prov = prov, req = req, chest = chest, arith = arith }
  return storage.r57
end

local function provided(r)
  return (remote.call("utl", "get_station", r.prov.unit_number) --[[@as table]]).provide[IRON] or 0
end

local function in_chest(r) return r.chest.get_item_count({ name = "iron-plate", quality = "normal" }) end

--- UTL-Ereignis „neuer Zustand“: im Tick der Abfahrt hat UTL den Anbieter gerade neu gelesen.
function Wiring.on_state(r, event)
  if not r or r.done or event.provider ~= r.prov.unit_number or event.state ~= "to_requester" or r.left then return end
  r.left = { provided = provided(r), chest = in_chest(r) }
end

--- Liefert true, wenn R57 fertig ist.
function Wiring.watch(r, check)
  if not r or r.done then return true end
  local d = nil
  for _, entry in pairs(remote.call("utl", "get_deliveries")) do
    if entry.requester == r.req.unit_number then d = entry end
  end
  local inv = r.wagon.get_inventory(CARGO)
  if d and d.state == "loading" then
    if not r.first then
      r.first, r.last = d.id, game.tick
      check("R57 erste bestellung", d.manifest[IRON] == 600, serpent.line(d.manifest))
    elseif d.id == r.first and game.tick - r.last >= 60 then
      -- alle 60 Ticks 50 Platten in den Wagen, 10 neue aus der Mine
      r.last = game.tick
      local seen, chest = provided(r), in_chest(r)
      if seen > chest + 50 then r.too_much = r.too_much or serpent.line({ provided = seen, chest = chest }) end
      if inv.get_item_count("iron-plate") >= 300 and not r.wire then
        r.wire = r.arith.get_signal({ type = "item", name = "iron-plate" }, W.combinator_input_red)
      end
      r.chest.remove_item({ name = "iron-plate", count = 50 })
      r.chest.insert({ name = "iron-plate", count = 10 })
      inv.insert({ name = "iron-plate", count = 50 })
    end
  elseif d and d.state == "unloading" then
    inv.clear()
  end
  if r.left and d and d.id ~= r.first and not r.second then
    r.second = d.manifest[IRON]
    r.second_chest = in_chest(r)
  end
  if r.second or game.tick - r.start > 20000 then
    r.done = true
    r.loco.train.manual_mode = true
    check("R57 zuginhalt liegt wirklich am roten kabel", (r.wire or 0) > 0, r.wire)
    check("R57 beim laden nie mehr angeboten als da ist", r.first ~= nil and r.too_much == nil, r.too_much)
    check("R57 im tick der abfahrt nicht mehr angeboten als da ist",
      r.left ~= nil and r.left.provided <= r.left.chest, serpent.line(r.left))
    check("R57 nächste bestellung nicht über dem bestand", r.second ~= nil and r.second <= r.second_chest,
      serpent.line({ r.second, r.second_chest }))
  end
  return r.done
end

return Wiring
