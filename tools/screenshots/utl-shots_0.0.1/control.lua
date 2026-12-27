-- Helper mod (only with graphics, see tools/screenshots.sh): takes the wiki pictures automatically in a scenario.
-- Waits until the scenario is built and deliveries are running, then one picture after the other.
-- Every picture has its wiki file name and a kind (part of the file name, tools/wiki-crop.py reads it):
--   window: only the named windows are visible, the camera looks at empty space (transparent) → cropped to the window
--   world:  the game world without GUI
--   scene:  the screen as the player sees it (scenario overview with its texts)
-- Pictures: script-output/wiki/<name>__<kind>.png
local WAIT = 60 * 75 -- lead time: trains should already have been driving (history, on the way)
local STEP = 90
local R = { 1920, 1080 }
local BLACK = { 1000000, 1000000 } -- far away, nothing generated there: transparent background for windows

local steps, index, next_tick = nil, 0, nil

local function player() return game.get_player(1) end

local function close()
  local p = player()
  remote.call("utl", "close_windows", 1)
  for _, child in pairs(p.gui.screen.children) do
    if string.find(child.name, "^utl_") then child.destroy() end
  end
end

--- Hide everything that is not part of the picture; returns a function that shows it again.
local function hide_others(keep)
  local p = player()
  local hidden = {}
  for _, root in ipairs({ p.gui.screen, p.gui.left, p.gui.top, p.gui.center, p.gui.goal }) do
    for _, child in pairs(root.children) do
      if child.visible and not keep[child.name] then
        child.visible = false
        hidden[#hidden + 1] = child
      end
    end
  end
  local view = p.game_view_settings
  local before = {}
  for _, key in ipairs({ "show_controller_gui", "show_minimap", "show_research_info", "show_entity_info", "show_alert_gui",
    "show_side_menu", "show_map_view_options", "show_quickbar", "show_shortcut_bar", "show_crafting_queue", "show_tool_bar",
    "show_hotkey_suggestions", "show_surface_list" }) do
    before[key] = view[key]
    view[key] = false
  end
  p.game_view_settings = view
  return function()
    for _, child in ipairs(hidden) do if child.valid then child.visible = true end end
    local again = p.game_view_settings
    for key, value in pairs(before) do again[key] = value end
    p.game_view_settings = again
  end
end

local function take(name, kind, extra)
  local p = player()
  local spec = { player = p, by_player = p, path = ("wiki/%s__%s.png"):format(name, kind), resolution = R,
    show_gui = true, show_entity_info = true, anti_alias = true, quality = 95, allow_in_replay = true, zoom = 1 }
  for k, v in pairs(extra or {}) do spec[k] = v end
  game.take_screenshot(spec)
  log("[SHOTS] " .. spec.path)
end

--- Picture of UTL windows: `open` opens them, `keep` = names of the windows on the picture.
local function window(name, open, keep)
  return {
    function() close(); open() end,
    function()
      local set = {}
      for _, n in ipairs(keep or { "utl_station_window" }) do set[n] = true end
      local show = hide_others(set)
      -- to the left edge: in the middle the train stop window touches the minimap, which a picture always shows
      local scale = player().display_scale
      for n in pairs(set) do
        local frame = player().gui.screen[n]
        if frame then frame.location = { 8 * scale, 60 * scale } end
      end
      take(name, "window", { position = BLACK })
      show()
    end,
  }
end

local function world(name, position, zoom, resolution)
  return {
    function() close() end,
    function()
      if position then take(name, "world", { position = position, zoom = zoom or 0.8, show_gui = false, resolution = resolution }) end
    end,
  }
end

--- Comes first in a plan: close() would also remove the info panel of the scenario.
local function scene(name, zoom, surface, position)
  return {
    function() remote.call("utl", "close_windows", 1) end,
    function()
      take(name, "scene", { surface = surface or player().surface, position = position or player().position, zoom = zoom or 0.6 })
    end,
  }
end

-- stations of the player's surface by role and by name
local function stations(surface)
  local found = { provider = {}, requester = {}, depot = {}, fuel = {}, cleanup = {}, storage = {}, active = {},
    by_name = {} }
  for _, e in pairs(surface.find_entities_filtered({ name = { "utl-train-stop", "utl-station-combinator" } })) do
    local st = remote.call("utl", "get_station", e.unit_number) --[[@as table?]]
    if st and st.config then
      local entry = { unit = e.unit_number, entity = e, st = st }
      for role in pairs(found) do
        if role ~= "by_name" and st.config.roles and st.config.roles[role] then table.insert(found[role], entry) end
      end
      if st.config.mode == "storage" then table.insert(found.storage, entry) end
      if st.config.active_provider then table.insert(found.active, entry) end
      -- name: the UTL train stop itself, at a station combinator the train stop next to it
      local stop = e.name == "utl-train-stop" and e
        or surface.find_entities_filtered({ type = "train-stop", position = e.position, radius = 4, limit = 1 })[1]
      if stop then
        entry.name = stop.backer_name
        found.by_name[stop.backer_name] = found.by_name[stop.backer_name] or entry
      end
    end
  end
  return found
end

--- First entry of `list` that is a train stop (`kind`), preferring the name `prefer`.
local function pick(list, kind, prefer)
  local first
  for _, e in ipairs(list) do
    if not kind or e.entity.name == kind then
      if prefer and e.name == prefer then return e end
      first = first or e
    end
  end
  return first
end

local function station(entry, tab)
  return function() if entry then remote.call("utl", "open_station", 1, entry.unit, tab) end end
end

local function manager(tab, select)
  return function() remote.call("utl", "open_manager", 1, tab, select) end
end

--- Scroll all scroll areas in the open windows to the very bottom.
local function scroll_down(element)
  if element.type == "scroll-pane" then element.scroll_to_bottom() end
  for _, child in pairs(element.children) do scroll_down(child) end
end

local function network_of(entry)
  local name = entry and entry.st.config.network
  return (name and name ~= "" and name) or "default"
end

local PLANS = {}

PLANS["beispiele"] = function(surface, s)
  local list = {}
  local function add(pair) for _, f in ipairs(pair) do list[#list + 1] = f end end
  local prov = pick(s.provider, "utl-train-stop", "Mischlager")
  local req = pick(s.requester, "utl-train-stop", "Werkstatt (Eisen + Kupfer)")
  local depot, cleanup = pick(s.depot, "utl-train-stop"), pick(s.cleanup, "utl-train-stop")
  local fuel = pick(s.fuel, "utl-train-stop") or pick(s.fuel)
  log("[SHOTS] Stationen: Anbieter " .. tostring(prov and prov.name) .. ", Abnehmer "
    .. tostring(req and req.name) .. ", Tankstelle " .. tostring(fuel and fuel.name))
  local comb = pick(s.provider, "utl-station-combinator") or pick(s.requester, "utl-station-combinator")
  add(window("station-anbieter", station(prov, 1)))
  add(window("station-werte", station(prov, 2)))
  add(window("station-optionen", station(prov, 3)))
  add(window("station-zuege", station(prov, 4)))
  add(window("station-abnehmer", station(req, 1)))
  add(window("cleanup-werte", station(cleanup, 2)))
  add(window("depot-station", station(depot, 1)))
  add(window("depot-werte", station(depot, 2)))
  add(window("tankstelle-station", station(fuel, 1)))
  add(window("tankstelle-treibstoff", station(fuel, 2)))
  if comb then add(window("combinator-fenster", station(comb, 1))) end
  local readout = surface.find_entities_filtered({ name = "utl-network-combinator", limit = 1 })[1]
  if readout then
    add(window("netz-kombinator", function() remote.call("utl", "open_readout", 1, readout.unit_number) end,
      { "utl_readout_window" }))
  end
  local ware
  if prov then for key in pairs(prov.st.provide or {}) do ware = ware or key end end
  local net = prov and { network = surface.index .. "|" .. network_of(prov) } or nil
  add(window("manager-depots", manager("depots"), { "utl_manager" }))
  add(window("manager-stationen", manager("stations"), { "utl_manager" }))
  add(window("manager-inventar", manager("inventory", ware and { ware = ware } or nil), { "utl_manager" }))
  add(window("manager-verlauf", manager("history"), { "utl_manager" }))
  add(window("manager-statistik", manager("statistics"), { "utl_manager" }))
  add(window("manager-alarme", manager("alerts"), { "utl_manager" }))
  add(window("manager-netzwerke", manager("networks", net), { "utl_manager" }))
  add(window("manager-einstellungen", manager("settings"), { "utl_manager" }))
  add(window("manager-einstellungen-unten", function()
    manager("settings")()
    scroll_down(player().gui.screen)
  end, { "utl_manager" }))
  local cfg = { mode = "station", provide = true, request = true, network = "default" }
  for i, name in ipairs({ "parameter-allgemein", "parameter-waren", "parameter-werte" }) do
    add(window(name, function() remote.call("utl", "open_parameter_window", 1, cfg, i) end, { "utl_param_ask" }))
  end
  local function at(entry) return entry and entry.entity.position end
  add(world("welt-mischlager", at(s.by_name["Mischlager"]), 0.9))
  add(world("welt-werkstatt", at(s.by_name["Werkstatt (Eisen + Kupfer)"] or req), 0.9))
  add(world("welt-tankstelle", at(fuel), 0.9))
  add(world("welt-cleanup", at(cleanup), 0.9))
  add(world("welt-abstellbahnhof", at(depot), 0.6))
  add(world("depot-ausgabe", at(depot), 1.6, { 800, 600 }))
  return list
end

PLANS["lager"] = function(_, s)
  local list = {}
  local function add(pair) for _, f in ipairs(pair) do list[#list + 1] = f end end
  add(window("lager-zwei-spalten", station(pick(s.storage, "utl-train-stop"), 1)))
  return list
end

PLANS["aktiver-anbieter"] = function(_, s)
  local list = {}
  local function add(pair) for _, f in ipairs(pair) do list[#list + 1] = f end end
  add(scene("szenario-aktiver-anbieter"))
  add(window("station-aktiver-anbieter", station(pick(s.active, "utl-train-stop"), 1)))
  return list
end

PLANS["netzverbund"] = function(surface, s)
  local list = {}
  local function add(pair) for _, f in ipairs(pair) do list[#list + 1] = f end end
  local prov = pick(s.provider, "utl-train-stop")
  add(scene("szenario-netzverbund"))
  add(window("netz-verbunden-mit", station(prov, 1)))
  add(window("manager-netzwerke", manager("networks", prov and { network = surface.index .. "|" .. network_of(prov) } or nil),
    { "utl_manager" }))
  return list
end

PLANS["teams"] = function()
  local list = {}
  local function add(pair) for _, f in ipairs(pair) do list[#list + 1] = f end end
  add(scene("szenario-teams"))
  add(window("manager-einstellungen-team", manager("settings"), { "utl_manager" }))
  add(window("admin-fenster", function() remote.call("utl", "open_admin", 1) end, { "utl_admin" }))
  return list
end

PLANS["nachladen-demo"] = function()
  local list = {}
  for _, f in ipairs(scene("szenario-nachladen")) do list[#list + 1] = f end
  return list
end

PLANS["lasttest"] = function()
  local list = {}
  for _, f in ipairs(scene("szenario-lasttest")) do list[#list + 1] = f end
  return list
end

PLANS["planeten-test"] = function()
  local list = {}
  local function add(pair) for _, f in ipairs(pair) do list[#list + 1] = f end end
  local other = game.surfaces["vulcanus"]
  local depot = other and other.find_entities_filtered({ name = "utl-train-stop", limit = 1 })[1]
  if depot then
    add(scene("vulcanus", 0.5, other, depot.position))
    add({ function()
      remote.call("utl", "close_windows", 1)
      local spot = other.find_non_colliding_position("character", depot.position, 30, 1) or depot.position
      log("[SHOTS] auf vulcanus: " .. tostring(player().teleport(spot, other)))
    end })
    add(window("manager-vulcanus", manager("depots"), { "utl_manager" }))
  end
  return list
end

script.on_nth_tick(30, function(e)
  local p = player()
  if not p then return end
  if not steps then
    if e.tick < WAIT then return end
    if game.forces["rot"] and p.force.name ~= "rot" then p.force = game.forces["rot"] end -- teams: show a team
    local surface = p.surface
    -- plan by scenario name (UTL-Beispiele → "beispiele"); the planet test plays on nauvis
    local key = string.lower(string.gsub(script.level.level_name or "", "^UTL%-", ""))
    local plan = PLANS[key]
    if not plan then
      log("[SHOTS] Fehler: kein Plan für " .. key)
      steps = {}
    else
      steps = plan(surface, stations(surface))
    end
    log(("[SHOTS] %s: %d Schritte"):format(surface.name, #steps))
    next_tick = e.tick
  end
  if e.tick < next_tick then return end
  index = index + 1
  local f = steps[index]
  if not f then
    if index == #steps + 1 then
      close()
      log("[SHOTS] fertig")
    end
    return
  end
  local ok, err = pcall(f)
  if not ok then log("[SHOTS] Fehler in Schritt " .. index .. ": " .. tostring(err)) end
  next_tick = e.tick + STEP
end)
