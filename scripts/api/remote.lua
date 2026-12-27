--- Remote interface "utl" for other mods, tests and the console.
--- Example: /c game.print(serpent.line(remote.call("utl", "get_station", 123)))
local Registry = require("scripts.stations.registry")
local Why = require("scripts.dispatcher.why")
local Report = require("scripts.gui.report.window")
local C = require("scripts.core.constants")
local Networks = require("scripts.stations.networks")
local Unlocks = require("scripts.core.unlocks")
local TeamConfig = require("scripts.core.team-config")
local Config = require("scripts.core.config")
local Pending = require("scripts.trains.pending")
local Reader = require("scripts.stations.reader")
local Roles = require("scripts.stations.roles")
local Fields = require("scripts.stations.fields")
local Requests = require("scripts.stations.requests")
local Paste = require("scripts.stations.settings-paste")
local Blueprint = require("scripts.stations.blueprint")
local Perf = require("scripts.core.perf")
local RenameStop = require("scripts.trains.rename-stop")
local Window = require("scripts.gui.station.window")
local Pipette = require("scripts.gui.common.pipette")
local Manager = require("scripts.gui.manager.window")
local Readouts = require("scripts.readout.readouts")
local ReadoutOutput = require("scripts.readout.output")
local ReadoutWindow = require("scripts.gui.readout.window")
local Statistics = require("scripts.deliveries.statistics")
local Water = require("scripts.compat.cargo-ships")
local RecipeNotice = require("scripts.gui.notice.recipe-notice")
local Rekey = require("scripts.trains.rekey")
local Elevators = require("scripts.compat.se-elevators")
local PublicEvents = require("scripts.api.public-events")
local util = require("util")

local function copy(t)
  return util.table.deepcopy(t)
end

local interface = {
  station_count = function()
    return storage.stations.count
  end,

  --- Network combinator: settings and the signals output last, nil if unknown.
  --- mode: "stock", "storage", "demand", "shortage", "trains".
  --- { config = { network, mode, star, transit }, values = { [key] = amount } }
  get_readout = function(unit)
    local entry = Readouts.get(unit)
    if not entry then return nil end
    return { config = copy(entry.config), values = copy(ReadoutOutput.compute(entry)) }
  end,

  --- Statistics (manager tab "Statistics"): { since, deliveries, goods = { [key] = { ten, hour } },
  --- trains = { [train] = { deliveries, utilization (nil until the first finished delivery) } },
  --- stations = { [station] = { sent_ten, sent_hour,
  --- received_ten, received_hour } } } over all surfaces and teams.
  get_statistics = function()
    local stats = Statistics.data()
    local goods, deliveries = {}, 0
    for place in pairs(stats.places) do
      local by_key, count = Statistics.goods(place)
      deliveries = deliveries + count
      for key, entry in pairs(by_key) do
        local sum = goods[key] or { ten = 0, hour = 0 }
        sum.ten, sum.hour = sum.ten + entry.ten, sum.hour + entry.hour
        goods[key] = sum
      end
    end
    local trains = {}
    for id, entry in pairs(stats.trains) do
      trains[id] = { deliveries = entry.deliveries, utilization = (Statistics.utilization(id)) }
    end
    local stations = {}
    for unit in pairs(stats.stations) do stations[unit] = Statistics.station(unit) end
    return { since = stats.since, deliveries = deliveries, goods = goods, trains = trains, stations = stations }
  end,

  --- Open the window of a network combinator (without reach, e.g. for tips scenes).
  open_readout = function(player_index, unit)
    local player = game.get_player(player_index)
    local entry = Readouts.get(unit)
    if not (player and entry and entry.entity.valid) then return false end
    ReadoutWindow.open(player, entry)
    return true
  end,

  --- Configure a network combinator, e.g. { network = "Iron", mode = "shortage", star = true }.
  --- Returns false if the combinator does not exist.
  configure_readout = function(unit, changes)
    local entry = Readouts.get(unit)
    if not entry then return false end
    Readouts.configure(entry, changes)
    ReadoutOutput.write(entry)
    return true
  end,

  --- Cargo Ships: swap rails ↔ waterways, signals ↔ buoys, train stops ↔ ports in a blueprint
  --- (LuaItemStack/LuaRecord) (like the button). Returns the number of swapped parts or nil.
  convert_blueprint_water = function(blueprint)
    return Water.convert(blueprint)
  end,

  --- Show the notice window "Recipes changed" (otherwise it only appears once after the update to 0.0.9).
  --- Console: /c remote.call("utl", "show_recipe_notice", game.player.index)
  show_recipe_notice = function(player_index)
    RecipeNotice.show(game.get_player(player_index))
  end,

  --- For mods that move trains and rebuild them in the process (like the SE space elevator, which UTL
  --- detects itself): before `train_transfer_started(old_id)`, afterwards `train_transfer_finished(old_id, train)`.
  --- In between UTL does not abort the delivery as "train rebuilt"; at the end all entries
  --- move to the new ID.
  train_transfer_started = function(old_id)
    Rekey.start(old_id)
  end,
  train_transfer_finished = function(old_id, train)
    Rekey.move(old_id, train)
  end,

  --- Switch "deliver via the space elevator" for a network of a team (only has an effect with SE).
  set_elevator_network = function(force_name, network, on)
    local force = game.forces[force_name or "player"]
    if not (force and network) then return false end
    Elevators.set_enabled(force.index, network, on ~= false)
    return true
  end,
  --- Known elevator sides: list { unit, stop, opposite, surface, ok }.
  get_elevators = function()
    local list = {}
    for unit, entry in pairs(storage.elevators and storage.elevators.by_unit or {}) do
      if entry.main.valid then
        list[#list + 1] = { unit = unit, stop = entry.stop, opposite = entry.opposite,
          surface = entry.main.surface_index, ok = entry.ok }
      end
    end
    return list
  end,

  --- Number of free trains in the depot and of running deliveries.
  idle_train_count = function()
    return storage.trains.count
  end,
  delivery_count = function()
    return storage.deliveries.count
  end,
  --- How many deliveries were given out directly as a follow-up (without the depot).
  chained_count = function()
    return storage.deliveries.chained or 0
  end,

  --- Time measurement for the next `heartbeats` heartbeats (result in factorio-current.log).
  perf = function(heartbeats)
    Perf.start(tonumber(heartbeats) or 60)
  end,

  --- Latest warnings (newest first): { key, group, icon, count, tick }.
  get_alerts = function()
    local list = {}
    for i, entry in ipairs(storage.alert_log) do
      list[i] = { key = entry.key, group = entry.group, icon = entry.icon, count = entry.count, tick = entry.tick }
    end
    return list
  end,

  --- Running deliveries as a list (without entity references).
  get_deliveries = function()
    local list = {}
    for _, d in pairs(storage.deliveries.active) do
      local info = PublicEvents.info(d) -- same view as the events, without an entity reference
      info.train = nil
      list[#list + 1] = info
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
  end,

  --- Copy of the station data (without entity references), nil if unknown.
  --- Reasons why requests of this requester are waiting right now (as in the station window): { { key, reason, ... } }
  get_waiting_reasons = function(unit)
    local station = Registry.get(unit)
    return station and Why.list(station) or {}
  end,

  get_station = function(unit)
    local station = Registry.get(unit)
    if not station then return nil end
    local stop = station.stop
    return {
      unit = station.unit,
      kind = station.kind,
      stop_name = stop and stop.valid and stop.backer_name or nil,
      config = copy(station.config),
      provide = copy(station.provide),
      request = copy(station.request),
      provide_rank = copy(station.provide_rank or {}), -- storage: [key] = 0 reserve / 1 normal
      version = station.version,
    }
  end,

  --- Apply settings, e.g. { mode = "station", provide = true, request = false, priority = 5 }.
  configure_station = function(unit, changes)
    local station = Registry.get(unit)
    if not station or type(changes) ~= "table" then return false end
    -- an unknown mode would silently take all roles away from the station
    local mode = changes.mode
    if mode ~= nil and mode ~= "storage" then
      local ok = false
      for _, known in ipairs(C.modes) do ok = ok or known == mode end
      if not ok then return false end
    end
    local cfg = station.config
    for key, value in pairs(changes) do
      if key ~= "roles" and cfg[key] ~= nil and type(cfg[key]) == type(value) then
        if type(value) == "table" and key ~= "requests" and key ~= "request_map" then
          -- merge nested settings (cleanup, storage) instead of replacing them –
          -- otherwise { cleanup = { offer = … } } would lose the item list
          for sub, v in pairs(value) do cfg[key][sub] = v end
        else
          local field = Fields.by_key[key]
          cfg[key] = field and Fields.clamp(field, value) or value
        end
      end
    end
    Fields.fill(cfg)
    Roles.derive(cfg)
    Reader.read(station)
    Registry.config_changed(station)
    return true
  end,

  --- Link networks to a star: `partner` helps `center` and vice versa (per surface and
  --- team; `force` = name, default "player"). Limit as in the game from the research of the force.
  --- Returns true or the reason as text.
  link_networks = function(surface_index, center, partner, force)
    local f = game.forces[force or "player"]
    if not f then return "link-limit" end
    return Networks.link(Networks.place(surface_index, f.index), center, partner, Unlocks.networks_limit(f))
  end,

  --- Set a team value (e.g. "load_timeout", "unload_timeout" in seconds); nil = map value.
  set_team_config = function(force_name, key, value)
    local force = game.forces[force_name]
    if not force then return false end
    -- only known team values, type as the matching map value (otherwise the time limit code would
    -- later crash on a text instead of a number); nil = back to the map value
    local setting = nil
    for _, entry in ipairs(TeamConfig.KEYS) do
      if entry.key == key then setting = entry.setting end
    end
    local proto = setting and prototypes.mod_setting[setting]
    if not proto then return false end
    if value ~= nil then
      if proto.allowed_values then
        local ok = false
        for _, allowed in ipairs(proto.allowed_values) do ok = ok or allowed == value end
        if not ok then return false end
      elseif type(value) ~= "number" then
        return false
      end
    end
    TeamConfig.set(force, key, value)
    return true
  end,

  --- How many trains are on their way to this train stop via a waypoint (depot, refuelling, cleanup)?
  --- Together with `stop.trains_count` that gives the occupancy against the train limit.
  pending_trains = function(stop_unit)
    return Pending.counts()[stop_unit] or 0
  end,

  --- Set a map value as in the UTL Manager (setting name, e.g. "utl-load-timeout";
  --- nil = back to the value from the mod settings). Checks type and limits.
  set_map_config = function(name, value)
    local proto = prototypes.mod_setting[name]
    if not (proto and settings.global[name] and string.sub(name, 1, 4) == "utl-") then return false end
    if value ~= nil then
      if proto.type == "bool-setting" then
        if type(value) ~= "boolean" then return false end
      elseif proto.allowed_values then
        local ok = false
        for _, allowed in ipairs(proto.allowed_values) do ok = ok or allowed == value end
        if not ok then return false end
      else
        if type(value) ~= "number" then return false end
        if proto.type == "int-setting" then value = math.floor(value + 0.5) end
        if proto.minimum_value and value < proto.minimum_value then return false end
        if proto.maximum_value and value > proto.maximum_value then return false end
      end
    end
    Config.set(name, value)
    return true
  end,

  --- Effective team value (own value or map value).
  get_team_config = function(force_name, key)
    return TeamConfig.get(game.forces[force_name], key)
  end,

  --- Remove the link between two networks (`force` as in link_networks).
  unlink_networks = function(surface_index, a, b, force)
    local f = game.forces[force or "player"]
    return f ~= nil and Networks.unlink(Networks.place(surface_index, f.index), a, b)
  end,

  --- Star of a network: { role, center, partners } (`force` as in link_networks).
  get_network_star = function(surface_index, name, force)
    local f = game.forces[force or "player"]
    if not f then return nil end
    return Networks.star(Networks.place(surface_index, f.index), name)
  end,

  --- Copy all settings of a station to another one (like Shift click).
  copy_settings = function(from_unit, to_unit)
    local source, destination = Registry.get(from_unit), Registry.get(to_unit)
    if not (source and destination) then return false end
    return Paste.copy(source, destination)
  end,

  --- Write UTL settings into a blueprint created by script.
  --- Example: local map = stack.create_blueprint{...}; remote.call("utl", "tag_blueprint", stack, map)
  tag_blueprint = function(blueprint, mapping, surface)
    return Blueprint.tag(blueprint, mapping, surface)
  end,

  --- Set a request slot, e.g. set_request(unit, 1, { type = "item", name = "iron-plate" }, 400).
  --- signal = nil clears the slot.
  set_request = function(unit, slot, signal, count)
    local station = Registry.get(unit)
    if not station or type(slot) ~= "number" or slot < 1 or slot > Requests.slot_count then return false end
    Requests.set(station.config, slot, signal, count or 0)
    Reader.read(station)
    Registry.config_changed(station) -- among other things update the settings combinator
    return true
  end,

  --- Rename the train stop of a station. If it was the last one with the old name, the schedules of the trains get the
  --- new name as well (writing `backer_name` does not do that). Returns true on a change.
  rename_station = function(unit, name)
    local station = Registry.get(unit)
    if not (station and station.stop and station.stop.valid and type(name) == "string") then return false end
    return RenameStop.rename(station.stop, name)
  end,

  --- Open the station window for a player (tips scenes, tests). `tab` 2 = tab "Values"
  --- With `standalone` a train stop opens in one narrow column, without the circuit connection.
  open_station = function(player_index, unit, tab, standalone)
    local player = game.get_player(player_index)
    local station = Registry.get(unit)
    if not (player and station and station.entity.valid) then return false end
    local gui = Window.get(player_index)
    if not (gui and gui.unit == unit and gui.standalone == standalone) then Window.open(player, station, standalone) end
    if tab then Window.select_tab(player_index, tab) end
    return true
  end,

  --- Open the UTL Manager, optionally with a tab: depots, stations, networks, inventory, history,
  --- alerts. `select` selects something like a click (tips scenes): { network = "<surface>|<name>" }
  --- in the "Networks" tab, { ware = "item|iron-plate|normal" } in the "Inventory" tab.
  open_manager = function(player_index, tab, select)
    local player = game.get_player(player_index)
    if not player then return false end
    if not Manager.get(player_index) then Manager.open(player) end
    local manager = Manager.get(player_index)
    if manager and select then
      if select.network then manager.network = select.network end
      if select.ware then manager.ware = select.ware end
    end
    if tab then Manager.select(player_index, tab) else Manager.refresh(player_index) end
    return true
  end,

  --- Open the "Report a bug" window (tips scenes, tests); `confirmed` = set the checkbox "checked" right away.
  open_report = function(player_index, confirmed)
    local player = game.get_player(player_index)
    if not player then return false end
    Report.open(player)
    local w = Report.get(player_index)
    if w and confirmed then
      w.confirm.state = true
      Report.refresh(player_index)
    end
    return true
  end,

  --- Test: pipette (Q) over a request slot of the open station window, like the key press
  --- (the same handler). Returns true if something was put into the hand.
  pipette_request_slot = function(player_index, slot)
    local gui = Window.get(player_index)
    local button = gui and gui.requests and gui.requests.slots[slot]
    if not button then return false end
    return Pipette.on_key({ player_index = player_index, element = button })
  end,

  --- Close the UTL windows of a player.
  close_windows = function(player_index)
    local player = game.get_player(player_index)
    if player then player.opened = nil end
    Window.close(player_index)
    Manager.close(player_index)
    ReadoutWindow.close(player_index)
    Report.close(player_index)
  end,
}

-- further functions (0.0.10): events, single delivery/train, lists, aborting
for name, fn in pairs(require("scripts.api.remote-more")) do interface[name] = fn end
for name, fn in pairs(require("scripts.api.remote-windows")) do interface[name] = fn end
-- for add-ons (API beta): rebuilding, holding, additional stops, trains at a station
for name, fn in pairs(require("scripts.api.remote-addons")) do interface[name] = fn end

-- Every function can be called before UTL's on_init (the scenario script starts first):
-- then create the storage first and pick up train stops that are already built.
for name, fn in pairs(interface) do
  interface[name] = function(...)
    if not Registry.started then Registry.scan() end
    return fn(...)
  end
end

remote.add_interface("utl", interface)
