-- Self-test R58 (GitHub #25): wire colours chosen at the train stop (Factorio 2.1). Own surface, one provider and one
-- requester, each with 200 plates in a chest on red, 600 on green and a train with 100 plates standing there.
-- All combinations of input and output colours:
--   * only the chests on colours the train stop reads count as stock,
--   * the train contents never count, no matter which colours they are sent to.
local Colours = {}

local W = defines.wire_connector_id
local IRON = "item|iron-plate|normal"
local ON_RED, ON_GREEN, IN_TRAIN, WANTED = 200, 600, 100, 1000
local SELECTIONS = { { red = true, green = true }, { red = true, green = false }, { red = false, green = true }, { red = false, green = false } }

--- Straight line with a train stop, two chests and a train that drives up to the stop and stays there.
local function line(s, force, name, y, changes)
  for x = -31, 31, 2 do s.create_entity({ name = "straight-rail", position = { x, y }, direction = 4, force = force }) end
  local stop = s.create_entity({ name = "utl-train-stop", position = { 20, y + 2 }, direction = 4, force = force,
    raise_built = true }) --[[@as LuaEntity]]
  stop.backer_name = name
  for i, chest in pairs({ { W.circuit_red, ON_RED }, { W.circuit_green, ON_GREEN } }) do
    local e = s.create_entity({ name = "steel-chest", position = { 13.5 + i * 2, y + 5.5 }, force = force }) --[[@as LuaEntity]]
    e.insert({ name = "iron-plate", count = chest[2] })
    e.get_wire_connector(chest[1], true).connect_to(stop.get_wire_connector(chest[1], true))
  end
  stop.get_or_create_control_behavior().read_from_train = true
  changes.network, changes.output = "R58", false
  remote.call("utl", "configure_station", stop.unit_number, changes)
  local loco = s.create_entity({ name = "locomotive", position = { 5, y }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagon = s.create_entity({ name = "cargo-wagon", position = { -2, y }, direction = 4, force = force }) --[[@as LuaEntity]]
  loco.insert({ name = "coal", count = 50 })
  wagon.insert({ name = "iron-plate", count = IN_TRAIN })
  loco.train.schedule = { current = 1, records = { { station = name, wait_conditions = { { type = "time", ticks = 1000000 } } } } }
  loco.train.manual_mode = false
  return stop
end

function Colours.build()
  local s = game.create_surface("utl-selftest-r58")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  local prov = line(s, force, "R58-Anbieter", 1, { mode = "station", provide = true, request = false, provide_threshold = 1 })
  local req = line(s, force, "R58-Abnehmer", 21, { mode = "station", provide = false, request = true, request_threshold = 1 })
  remote.call("utl", "set_request", req.unit_number, 1, { type = "item", name = "iron-plate" }, WANTED)
  return { prov = prov, req = req, step = 0, next = game.tick + 900, wrong = {} }
end

local function station(e) return remote.call("utl", "get_station", e.unit_number) --[[@as table]] end

--- Returns true when R58 is finished.
function Colours.watch(r, check)
  if not r or r.done then return true end
  if game.tick < r.next then return false end
  if r.step == 0 then
    check("R58 züge stehen an den haltestellen", r.prov.get_stopped_train() ~= nil and r.req.get_stopped_train() ~= nil)
  else
    local want = (r.input.red and ON_RED or 0) + (r.input.green and ON_GREEN or 0)
    local offered, asked = station(r.prov).provide[IRON] or 0, station(r.req).request[IRON] or 0
    if offered ~= want or asked ~= WANTED - want then
      r.wrong[#r.wrong + 1] = { input = r.input, output = r.output, want = want, offered = offered, asked = asked }
    end
  end
  if r.step == #SELECTIONS * #SELECTIONS then
    r.done = true
    check("R58 kabelfarben: bestand und bedarf stimmen in allen 16 kombinationen", #r.wrong == 0, serpent.line(r.wrong))
    return true
  end
  r.input = SELECTIONS[math.floor(r.step / #SELECTIONS) + 1]
  r.output = SELECTIONS[r.step % #SELECTIONS + 1]
  r.step = r.step + 1
  r.next = game.tick + 240
  for _, stop in pairs({ r.prov, r.req }) do
    local behavior = stop.get_control_behavior()
    behavior.input_networks, behavior.output_networks = r.input, r.output
  end
  return false
end

return Colours
