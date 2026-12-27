-- Self-test R52 (GitHub #25): a provider must never be promised for more than is in the chest.
-- Real chest with two qualities, own surface, one train:
--   * only the normal item is ordered, the rare one is not counted,
--   * the job output is on the wire of the chest: its job must not count as stock,
--   * at the requester its own job does not raise the demand,
--   * the train stop puts the train contents on the wire (vanilla switch): that is not stock either,
--   * switch "Unloading as positive numbers": the job output turns positive and is still not counted as stock.
local Stock = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local LINE = 1
local IRON, RARE = "item|iron-plate|normal", "item|iron-plate|rare"

local function stop(s, force, name, x, y, east)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, y }, direction = east and 4 or 12,
    force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

function Stock.build()
  local s = game.create_surface("utl-selftest-r52")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 4)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  for x = -85, 85, 2 do s.create_entity({ name = "straight-rail", position = { x, LINE }, direction = 4, force = force }) end
  local depot = stop(s, force, "R52-Depot", 10, LINE + 2, true)
  local prov = stop(s, force, "R52-Anbieter", 60, LINE + 2, true)
  local req = stop(s, force, "R52-Abnehmer", -60, LINE - 2, false)
  local chest = s.create_entity({ name = "steel-chest", position = { 55.5, LINE + 5.5 }, force = force }) --[[@as LuaEntity]]
  chest.insert({ name = "iron-plate", count = 600 })
  chest.insert({ name = "iron-plate", count = 900, quality = "rare" })
  chest.get_wire_connector(W.circuit_green, true).connect_to(prov.get_wire_connector(W.circuit_green, true))
  local function cfg(e, changes) changes.network = "R52"; remote.call("utl", "configure_station", e.unit_number, changes) end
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
  schedule.add_record({ station = "R52-Depot", wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  l1.train.manual_mode = false
  return { start = game.tick, loco = l1, wagon = wagon, prov = prov, req = req, chest = chest }
end

local function station_of(entity) return remote.call("utl", "get_station", entity.unit_number) --[[@as table]] end

--- Iron on the job output of a train stop (nil if none).
local function iron_out(e)
  local found = e.surface.find_entities_filtered({ name = "utl-station-output", position = e.position, radius = 4 })[1]
  local section = found and found.get_or_create_control_behavior().get_section(1)
  for _, filter in pairs(section and section.filters or {}) do
    if filter.value and filter.value.name == "iron-plate" then return filter.min end
  end
  return nil
end

local function provided(r, key) return station_of(r.prov).provide[key] or 0 end

--- Returns true when R52 is finished.
function Stock.watch(r, check)
  if not r or r.done then return true end
  local d = nil
  for _, entry in pairs(remote.call("utl", "get_deliveries")) do
    if entry.requester == r.req.unit_number then d = entry end
  end
  if d and not r.ordered then
    r.ordered = true
    check("R52 bestellt wird nur die normale ware", d.manifest[IRON] == 600 and d.manifest[RARE] == nil, serpent.line(d.manifest))
    check("R52 angebot je qualität getrennt", provided(r, IRON) == 600 and provided(r, RARE) == 900)
    local output = r.prov.surface.find_entities_filtered({ name = "utl-station-output", position = r.prov.position, radius = 4 })[1]
    check("R52 auftrags-ausgabe da", output ~= nil)
    if output then
      output.get_wire_connector(W.circuit_green, true).connect_to(r.chest.get_wire_connector(W.circuit_green, true))
    end
  elseif d and d.state == "loading" and not r.loading then
    r.loading = game.tick
  elseif r.loading and not r.half and game.tick - r.loading > 200 then
    check("R52 eigener auftrag am kistenkabel zählt nicht als bestand", provided(r, IRON) == 600, provided(r, IRON))
    r.half = game.tick
    r.prov.get_or_create_control_behavior().read_from_train = true
    r.chest.remove_item({ name = "iron-plate", count = 300 })
    r.wagon.get_inventory(CARGO).insert({ name = "iron-plate", count = 300 })
  elseif r.half and not r.full and game.tick - r.half > 200 then
    r.full = true
    check("R52 zuginhalt am kabel zählt nicht als bestand", provided(r, IRON) == 300, provided(r, IRON))
    r.wagon.get_inventory(CARGO).insert({ name = "iron-plate", count = 300 }) -- full: on to the requester
    -- connect output and input at the requester
    local output = r.req.surface.find_entities_filtered({ name = "utl-station-output", position = r.req.position, radius = 4 })[1]
    if output then output.get_wire_connector(W.circuit_green, true).connect_to(r.req.get_wire_connector(W.circuit_green, true)) end
  elseif r.full and d and d.state == "unloading" then
    r.unloading = r.unloading or game.tick
    if not r.flip and game.tick - r.unloading > 200 then
      local wanted = station_of(r.req).request[IRON]
      check("R52 eigener auftrag erhöht den bedarf beim entladen nicht", wanted == 2000, wanted)
      local out = iron_out(r.req)
      check("R52 ausgabe beim entladen negativ", out ~= nil and out < 0, out)
      r.unload_amount = out
      -- switch "Unloading as positive numbers": same amount, positive; still not counted as stock
      remote.call("utl", "configure_station", r.req.unit_number, { output_positive = true })
      r.flip = game.tick
    elseif r.flip and game.tick - r.flip > 120 then
      local out = iron_out(r.req)
      check("R52 schalter positiv: ausgabe positiv, gleiche menge", r.unload_amount ~= nil and out == -r.unload_amount, out)
      local wanted = station_of(r.req).request[IRON]
      check("R52 positive ausgabe zählt nicht als bestand", wanted == 2000, wanted)
      r.done = true
      r.loco.train.manual_mode = true
    end
  end
  if not r.done and game.tick - r.start > 20000 then
    r.done = true
    check("R52 ablauf", false, serpent.line({ ordered = r.ordered, loading = r.loading, half = r.half }))
  end
  return r.done
end

return Stock
