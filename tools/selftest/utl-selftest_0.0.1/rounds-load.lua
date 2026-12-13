-- Selbsttest R49 und R50 (12.12.2026), eigene Oberfläche, ein Zug mit zwei Wagen. Läuft erst, wenn alle anderen Runden
-- fertig sind (schaltet Kartenwerte um).
--   R49 (GitHub #19): Nachladen, während schon Ware im Wagen liegt. Die zweite Ware ist größer als die erste (Reihenfolge
--       der Filter dreht sich um); trotzdem muss die ganze Bestellung in die Wagen passen. Danach bis zum Rand nachladen.
--   R50 (GitHub #20): Beim Einfahren ist weniger da als bestellt → Ladeliste sinkt; unter der Bedarfs-Schwelle nicht.
--   R54 (GitHub #25): dieselbe Kiste an Rot UND Grün zählt doppelt (Factorio zählt beide Kabel zusammen). „Bestellung bei
--       Ankunft senken“ hilft dagegen nicht, denn es liest denselben doppelten Bestand; das Zug-Log zeigt beide Kabel.
--   R51 (13.12.2026): Zug-Log (/utl-log) ohne Auftrag, beim Laden und mit fehlender Ware beim Anbieter.
local Load = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local LINE = 1
local IRON, COPPER = "item|iron-plate|normal", "item|copper-plate|normal"

local function stop(s, force, name, x, east)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, LINE + (east and 2 or -2) }, direction = east and 4 or 12,
    force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

local function train(s, force, x, depot)
  local front = s.create_entity({ name = "locomotive", position = { x, LINE }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagon = s.create_entity({ name = "cargo-wagon", position = { x - 7, LINE }, direction = 4, force = force })
  local wagon2 = s.create_entity({ name = "cargo-wagon", position = { x - 14, LINE }, direction = 4, force = force })
  local back = s.create_entity({ name = "locomotive", position = { x - 21, LINE }, direction = 12, force = force }) --[[@as LuaEntity]]
  front.insert({ name = "coal", count = 150 })
  back.insert({ name = "coal", count = 150 })
  local schedule = front.train.get_schedule()
  schedule.add_record({ station = depot, wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  front.train.manual_mode = false
  return { train = front.train, wagons = { wagon, wagon2 } }
end

local function supply(r, iron, copper)
  local section = r.source.get_or_create_control_behavior().get_section(1)
  for i, entry in ipairs({ { "iron-plate", iron }, { "copper-plate", copper } }) do
    section.clear_slot(i)
    if entry[2] > 0 then
      section.set_slot(i, { value = { type = "item", name = entry[1], quality = "normal", comparator = "=" }, min = entry[2] })
    end
  end
end

local function request(r, iron, copper)
  for i, entry in ipairs({ { "iron-plate", iron }, { "copper-plate", copper } }) do
    remote.call("utl", "set_request", r.req.unit_number, i, entry[2] > 0 and { type = "item", name = entry[1] } or nil, entry[2] > 0 and entry[2] or nil)
  end
end

local function map(name, value) remote.call("utl", "set_map_config", name, value) end

function Load.build()
  local s = game.create_surface("utl-selftest-r49")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 5)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  for x = -130, 130, 2 do s.create_entity({ name = "straight-rail", position = { x, LINE }, direction = 4, force = force }) end
  local depot = stop(s, force, "R49-Depot", 20, true)
  local prov, req = stop(s, force, "R49-Anbieter", 100, true), stop(s, force, "R49-Abnehmer", -100, false)
  local c = s.create_entity({ name = "constant-combinator", position = { 103.5, LINE + 5.5 }, force = force }) --[[@as LuaEntity]]
  c.get_wire_connector(W.circuit_green, true).connect_to(prov.get_wire_connector(W.circuit_green, true))
  local function cfg(e, changes) changes.network = "R49"; remote.call("utl", "configure_station", e.unit_number, changes) end
  cfg(depot, { mode = "depot" })
  cfg(prov, { mode = "station", provide = true, request = false, locked_slots = 1, provide_threshold = 1 })
  cfg(req, { mode = "station", provide = false, request = true, request_threshold = 300 })
  return { prov = prov, req = req, source = c, train = train(s, force, 14, "R49-Depot"), phase = "start" }
end

local function finish(r)
  r.done = true
  request(r, 0, 0)
  map("utl-top-up", false)
  map("utl-trim-load", false)
  map("utl-load-timeout", settings.global["utl-load-timeout"].value)
  if r.train.train.valid then r.train.train.manual_mode = true end
  return true
end

--- So viel von `name` in die Wagen legen, wie die Filter zulassen (höchstens `count`).
local function fill(r, name, count)
  local left = count
  for _, wagon in ipairs(r.train.wagons) do
    if left > 0 then left = left - wagon.get_inventory(CARGO).insert({ name = name, count = left }) end
  end
  return count - left
end

local function delivery_of(r)
  for _, d in pairs(remote.call("utl", "get_deliveries")) do
    if d.requester == r.req.unit_number then return d end
  end
end

local function has(text, part) return text ~= nil and text:find(part, 1, true) ~= nil end

local function go(r, phase) r.phase, r.since = phase, game.tick end

--- Liefert true, wenn beide Runden fertig sind. `ready` = alle anderen Runden sind fertig.
function Load.watch(r, check, ready)
  if not r or r.done then return true end
  if not ready then return false end
  r.since = r.since or game.tick
  if game.tick - r.since > 6000 then
    check("R49/R50 ablauf", false, "hängt in " .. r.phase .. " " .. serpent.line(delivery_of(r)))
    return finish(r)
  end
  local d = delivery_of(r)
  local waited = game.tick - r.since
  if r.phase == "start" then
    local log = remote.call("utl", "get_train_log", "player") or ""
    check("R51 zug-log ohne auftrag", log:find("### Deliveries: ", 1, true) ~= nil and log:find("R49-Anbieter", 1, true) == nil, log)
    map("utl-load-timeout", 0) -- der Zug soll auf die ganze Bestellung warten
    map("utl-top-up", true)
    supply(r, 20000, 20000)
    request(r, 500, 0)
    go(r, "load")
  elseif r.phase == "load" and d and d.state == "loading" then
    for _, wagon in ipairs(r.train.wagons) do wagon.get_inventory(CARGO).insert({ name = "iron-plate", count = 200 }) end
    local log = remote.call("utl", "get_train_log", "player")
    check("R51 zug-log beim laden", has(log, "R49-Anbieter -> R49-Abnehmer") and has(log, "waits for 100 iron-plate (provider has 20000)")
      and has(log, "iron-plate: ordered 500, in train 400, provider stock 20000 (red wire 0, green wire 20000)")
      and has(log, "ordered 500 iron-plate") and has(log, "arrived, loading") and has(log, "> R49-Anbieter*"), log)
    request(r, 500, 3000)
    go(r, "topped")
  elseif r.phase == "topped" and d and d.manifest[COPPER] then
    check("R49 nachladen: zweite ware ganz auf der ladeliste", d.manifest[COPPER] == 3000 and d.manifest[IRON] == 500, serpent.line(d.manifest))
    -- Ohne Filter und vor der Sperre darf kein leerer Slot liegen (dort nähme jeder Greifarm alles)
    local open = 0
    for _, wagon in ipairs(r.train.wagons) do
      local inventory = wagon.get_inventory(CARGO)
      for slot = 1, inventory.get_bar() - 1 do
        if not inventory[slot].valid_for_read and not inventory.get_filter(slot) then open = open + 1 end
      end
    end
    check("R49 kein offener slot vor der sperre", open == 0, open)
    local room = 0
    for _, wagon in ipairs(r.train.wagons) do room = room + wagon.get_inventory(CARGO).get_insertable_count("copper-plate") end
    check("R49 filter lassen die bestellung und den sperr-slot je wagen zu", room >= 3200, room)
    request(r, 500, 20000)
    go(r, "full")
  elseif r.phase == "full" and d and waited > 300 then
    -- 80 Slots, 4 gesperrt (2 Wagen × 2 Waren), Eisen braucht 6 (aufgerundet je Wagen 3) → 70 Slots Kupfer
    check("R49 nachladen bis zum rand: höchstens was passt", d.manifest[COPPER] == 7000, d.manifest[COPPER])
    request(r, 0, 0)
    local copper, iron = fill(r, "copper-plate", d.manifest[COPPER]), fill(r, "iron-plate", 100)
    check("R49 volle bestellung passt in die wagen", copper == d.manifest[COPPER] and iron == 100, copper .. " / " .. iron)
    go(r, "leave")
  elseif r.phase == "leave" and d and d.state == "unloading" then
    for _, wagon in ipairs(r.train.wagons) do wagon.get_inventory(CARGO).clear() end
    check("R49 zug fährt mit voller ladung ab", true)
    go(r, "trim")
  elseif r.phase == "trim" and not d and waited > 600 then
    map("utl-top-up", false)
    map("utl-trim-load", true)
    supply(r, 2000, 500)
    request(r, 2000, 500)
    go(r, "way")
  elseif r.phase == "way" and d and d.state == "to_provider" then
    check("R50 auftrag vor der ankunft", d.manifest[IRON] == 2000 and d.manifest[COPPER] == 500, serpent.line(d.manifest))
    supply(r, 2000, 100) -- ein Zug davor hat mehr mitgenommen
    go(r, "arrive")
  elseif r.phase == "arrive" and d and d.state == "loading" then
    check("R50 ladeliste auf den bestand gesenkt", d.manifest[IRON] == 2000 and d.manifest[COPPER] == 100, serpent.line(d.manifest))
    fill(r, "iron-plate", 2000)
    fill(r, "copper-plate", 100)
    go(r, "left")
  elseif r.phase == "left" and d and d.state == "unloading" then
    check("R50 zug wartet nicht auf den rest", waited < 3000, waited)
    request(r, 0, 0)
    for _, wagon in ipairs(r.train.wagons) do wagon.get_inventory(CARGO).clear() end
    go(r, "pause")
  elseif r.phase == "pause" and not d and waited > 600 then
    r.source.get_wire_connector(W.circuit_red, true).connect_to(r.prov.get_wire_connector(W.circuit_red, true))
    supply(r, 1000, 0)
    request(r, 2000, 0)
    go(r, "both")
  elseif r.phase == "both" and d and d.state == "loading" then
    check("R54 kiste an beiden kabeln zählt doppelt, senken hilft nicht", d.manifest[IRON] == 2000, serpent.line(d.manifest))
    local log = remote.call("utl", "get_train_log", "player")
    check("R54 zug-log zeigt beide kabel", has(log, "(red wire 1000, green wire 1000)"), log)
    request(r, 0, 0)
    fill(r, "iron-plate", 2000)
    go(r, "left2")
  elseif r.phase == "left2" and d and d.state == "unloading" then
    for _, wagon in ipairs(r.train.wagons) do wagon.get_inventory(CARGO).clear() end
    r.source.get_wire_connector(W.circuit_red, true).disconnect_from(r.prov.get_wire_connector(W.circuit_red, true))
    supply(r, 0, 0)
    go(r, "pause2")
  elseif r.phase == "pause2" and not d and waited > 600 then
    supply(r, 2000, 0)
    request(r, 2000, 0)
    go(r, "way2")
  elseif r.phase == "way2" and d and d.state == "to_provider" then
    supply(r, 200, 0) -- weniger als die Bedarfs-Schwelle (300)
    go(r, "arrive2")
  elseif r.phase == "arrive2" and d and d.state == "loading" then
    check("R50 unter der bedarfs-schwelle wird nicht gesenkt", d.manifest[IRON] == 2000, serpent.line(d.manifest))
    local log = remote.call("utl", "get_train_log", "player")
    check("R51 zug-log: ware fehlt beim anbieter",
      has(log, "waits for 2000 iron-plate (provider has 200) - NOT ENOUGH IN STOCK") and has(log, "### Last finished deliveries\n- "), log)
    return finish(r)
  end
  return false
end

return Load
