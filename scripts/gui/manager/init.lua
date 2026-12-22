--- Wires the UTL Manager to the shortcut, hotkey, GUI events and the heartbeat.
local Events = require("scripts.core.events")
local Heartbeat = require("scripts.core.heartbeat")
local C = require("scripts.core.constants")
local Manager = require("scripts.gui.manager.window")
local Statistics = require("scripts.deliveries.statistics")
local List = require("scripts.gui.common.list")
local Networks = require("scripts.stations.networks")
local Unlocks = require("scripts.core.unlocks")
local Filter = require("scripts.gui.manager.surface-filter")
local RoleFilter = require("scripts.gui.manager.role-filter")
local TeamConfig = require("scripts.core.team-config")
local Teams = require("scripts.core.teams")
local Config = require("scripts.core.config")
local Elevators = require("scripts.compat.se-elevators")
local Report = require("scripts.gui.report.window")
local Pause = require("scripts.dispatcher.pause")
local Rights = require("scripts.core.rights")

-- player who is changing something in the "Settings" tab right now: do not rewrite their field
local changing = nil

--- Take over a change from the "Settings" tab (remembers the player who makes the change).
local function apply_setting(manager, player, action, tags, element)
  changing = player.index
  local ok = tags and Manager.tab("settings").apply(manager.refs.settings, player, action, tags.id, element)
  changing = nil
  return ok
end

local SHORTCUT = "utl-toggle-manager"

local function toggle(event)
  local player = game.get_player(event.player_index)
  if player then Manager.toggle(player) end
end

Events.on(defines.events.on_lua_shortcut, function(event)
  if event.prototype_name == SHORTCUT then toggle(event) end
  if event.prototype_name == "utl-pause-all" then
    local player = game.get_player(event.player_index)
    if not player then return end
    local force = player.force
    if not Pause.may(player) then
      -- the button stays as it was; only admins and team leaders may do this
      player.set_shortcut_toggled("utl-pause-all", Pause.all(force.index))
      player.print({ "utl-manager.pause-not-allowed" })
      return
    end
    local paused = not Pause.all(force.index)
    Pause.set_all(force.index, paused)
    for _, p in pairs(force.players) do p.set_shortcut_toggled("utl-pause-all", paused) end
    force.print({ paused and "utl-manager.pause-all-on" or "utl-manager.pause-all-off", player.name })
    Manager.refresh_all()
  end
end)

-- new/returning players and team changes: show the button "Pause everything" in the state of their own team
local function sync_pause_shortcut(event)
  local player = game.get_player(event.player_index)
  if player then player.set_shortcut_toggled("utl-pause-all", Pause.all(player.force_index)) end
end
Events.on(defines.events.on_player_joined_game, sync_pause_shortcut)
Events.on(defines.events.on_player_changed_force, sync_pause_shortcut)
Events.on("utl-toggle-manager", toggle)

--- tags + manager of an event from our window.
local function context(event)
  local element = event.element
  if not (element and element.valid) then return nil end
  local tags = element.tags
  local action = tags and tags.utl_mgr
  if not action then return nil end
  local manager = Manager.get(event.player_index)
  if not manager then return nil end
  return action, tags, manager
end

--- Open the remote view without closing the manager window.
local function remote_view(player, manager, surface, position, entity)
  manager.jumping = true
  player.set_controller({ type = defines.controllers.remote, position = position, surface = surface })
  if entity then player.centered_on = entity end
  manager.jumping = nil
  if manager.frame.valid then player.opened = manager.frame end
end

--- Link the selected network in the "Networks" tab with `partner` (limit from research).
local function link_selected(player, manager, partner)
  local net = Manager.tab("networks").selected(manager)
  if not (net and partner and partner ~= "") then return end
  if not Rights.may(player, "links", net.name) then
    player.print({ "utl-manager.links-not-allowed" })
    return
  end
  local ok = Networks.link(Networks.place(net.surface, player.force_index), net.name, partner,
    Unlocks.networks_limit(player.force))
  if ok ~= true then
    player.create_local_flying_text({ text = { "utl-gui." .. ok, partner }, create_at_cursor = true })
  end
  Manager.refresh(player.index)
end

Events.on(defines.events.on_gui_click, function(event)
  local action, tags, manager = context(event)
  if not (action and tags and manager) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  if action == "leader_remove" then
    if Teams.remove_leader(player, tags.player) then Manager.refresh(event.player_index) end
    return
  elseif action == "team_reset" or action == "map_reset" then
    if apply_setting(manager, player, action, tags, event.element) then
      Manager.refresh(event.player_index)
    end
    return
  elseif action == "link_chip" then
    local net = Manager.tab("networks").selected(manager)
    if net and not Rights.may(player, "links", net.name) then
      player.print({ "utl-manager.links-not-allowed" })
    elseif net then
      Networks.unlink(Networks.place(net.surface, player.force_index), net.name, tags.network)
    end
    Manager.refresh(event.player_index)
    return
  elseif action == "link_confirm" then
    local field = manager.refs.networks.field
    link_selected(player, manager, field.text)
    field.text = ""
    return
  end
  if action == "close" then
    Manager.close(event.player_index)
  elseif action == "refresh" then
    Manager.refresh(event.player_index)
  elseif action == "pin" then
    Manager.toggle_pin(manager, player)
  elseif action == "sort" then
    local rows = List.rows_of_header(event.element)
    if rows then
      List.sort_by(rows, tags.column, tags.desc_first)
      Manager.refresh(event.player_index)
    end
  elseif action == "page" then
    local rows = List.rows_of_pager_button(event.element)
    if rows then
      List.turn(rows, tags.delta or 0)
      Manager.refresh(event.player_index)
    end
  elseif action == "toggle_search" then
    Manager.toggle_search(manager)
    Manager.refresh(event.player_index)
  elseif action == "goto" then
    remote_view(player, manager, tags.surface, { x = tags.x, y = tags.y })
  elseif action == "follow" then
    local train = game.train_manager.get_train_by_id(tags.train_id)
    local locomotive = train and train.front_stock
    if locomotive then remote_view(player, manager, locomotive.surface_index, locomotive.position, locomotive) end
  elseif action == "network_pause" then
    local net = Manager.tab("networks").selected(manager)
    if net and not Pause.may(player, net.name) then
      player.print({ "utl-manager.pause-not-allowed" })
    elseif net then
      local place = Networks.place(net.surface, player.force_index)
      Pause.set_network(place, net.name, not Pause.network_only(place, net.name))
    end
    Manager.refresh(event.player_index)
  elseif action == "open_report" then
    Report.open(player)
  elseif action == "ware_pick" then
    -- item clicked: item filter to this item (any quality), as via the filter button
    local kind, name = string.match(tags.key or "", "^([^|]+)|([^|]+)|")
    if kind and manager.ware_button and manager.ware_button.valid then
      manager.ware_button.elem_value = { type = kind, name = name }
      manager.ware_filter = kind .. "|" .. name
      Manager.refresh(event.player_index)
    end
  elseif action == "role_filter" then
    RoleFilter.toggle(event.player_index, tags.role)
    Manager.refresh(event.player_index)
  elseif action == "ware" then
    manager.ware = manager.ware ~= tags.key and tags.key or nil
    Manager.refresh(event.player_index)
  elseif action == "reset_statistics" then
    Statistics.reset()
    Manager.refresh(event.player_index)
  elseif action == "clear_filter" then
    Manager.clear_filter(manager)
    Manager.refresh(event.player_index)
  elseif action == "clear_history" then
    storage.history = {}
    Manager.refresh(event.player_index)
  elseif action == "clear_alerts" then
    storage.alert_log = {}
    Manager.refresh(event.player_index)
  end
end)

Events.on(defines.events.on_gui_text_changed, function(event)
  local action, tags, manager = context(event)
  if not manager then return end
  if action == "team_value" or action == "map_value" then
    -- take over the value immediately (like the station values); do not rewrite the field itself
    local player = game.get_player(event.player_index)
    if player then apply_setting(manager, player, action, tags, event.element) end
    return
  end
  if action ~= "search" then return end
  Manager.set_search(manager, event.element.text)
  Manager.refresh(event.player_index)
end)

-- Item filter in the title bar: "kind|name" (for items `type` is missing in the signal, nil = item)
Events.on(defines.events.on_gui_elem_changed, function(event)
  local action, _, manager = context(event)
  if action ~= "ware_filter" or not manager then return end
  local value = event.element.elem_value
  local name = type(value) == "table" and value.name
  manager.ware_filter = name and (value.type or "item") .. "|" .. name or nil
  Manager.refresh(event.player_index)
end)

-- size changed in the player settings: rebuild an open window in the new size
Events.on(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting ~= "utl-manager-width" and event.setting ~= "utl-manager-height" then return end
  local player = event.player_index and game.get_player(event.player_index)
  if player and Manager.get(player.index) then Manager.open(player) end
end)

Events.on(defines.events.on_gui_selected_tab_changed, function(event)
  local action = context(event)
  if action == "tabs" then Manager.refresh(event.player_index) end
end)

Events.on(defines.events.on_gui_selection_state_changed, function(event)
  local action, tags, manager = context(event)
  if not manager then return end
  if action == "leader_add" then
    local candidates = manager.refs.rights and manager.refs.rights.team.candidates or {}
    local target = candidates[event.element.selected_index]
    local player = game.get_player(event.player_index)
    if target and player and Teams.add_leader(player, target) then
      Manager.refresh(event.player_index)
    end
    return
  elseif manager.refs.rights and Manager.tab("rights").handle(manager.refs.rights, manager,
      game.get_player(event.player_index), action, tags, event.element) then
    Manager.refresh(event.player_index)
    return
  elseif action == "team_choice" or action == "map_choice" then
    local player = game.get_player(event.player_index)
    if player and tags and apply_setting(manager, player, action, tags, event.element) then
      Manager.refresh(event.player_index)
    end
    return
  elseif action == "surface" then
    Filter.choose(manager, event.element.selected_index)
  elseif action == "depot_list" then
    Manager.tab("depots").select(manager.refs.depots, manager, event.element.selected_index)
  elseif action == "network_list" then
    Manager.tab("networks").select(manager.refs.networks, manager, event.element.selected_index)
  elseif action == "link_add" then
    local element = event.element
    local name = element.selected_index > 0 and element.get_item(element.selected_index)
    local player = game.get_player(event.player_index)
    if player and type(name) == "string" then link_selected(player, manager, name) end
    return
  else
    return
  end
  Manager.refresh(event.player_index)
end)

Events.on(defines.events.on_gui_confirmed, function(event)
  local action, _, manager = context(event)
  if (action == "team_value" or action == "map_value") and manager then
    Manager.refresh(event.player_index) -- after Enter show the value taken over (limited)
    return
  end
  if action ~= "link_name" or not manager then return end
  local player = game.get_player(event.player_index)
  if player then
    link_selected(player, manager, event.element.text)
    event.element.text = ""
  end
end)

Events.on(defines.events.on_gui_closed, function(event)
  if not Manager.is_window(event.element) then return end
  local manager = storage.managers[event.player_index]
  if manager and (manager.jumping or manager.pinned) then return end
  Manager.close(event.player_index)
end)

-- checkbox in the "Settings" tab
Events.on(defines.events.on_gui_checked_state_changed, function(event)
  local action, tags, manager = context(event)
  local player = game.get_player(event.player_index)
  if manager and player and action == "elevator_network" then
    local net = Manager.tab("networks").selected(manager)
    if net then Elevators.set_enabled(player.force_index, net.name, event.element.state) end
    Manager.refresh(event.player_index)
    return
  end
  if manager and player and manager.refs.rights
    and Manager.tab("rights").handle(manager.refs.rights, manager, player, action, tags, event.element) then
    Manager.refresh(event.player_index)
    return
  end
  if not (manager and (action == "team_bool" or action == "map_bool")) then return end
  if player and apply_setting(manager, player, action, tags, event.element) then
    Manager.refresh(event.player_index)
  end
end)

-- Map value changed (settings menu or manager): refill open "Settings" tabs of the other
-- players. Not for the player who is typing right now – otherwise their field would jump.
Config.listen(function()
  for player_index in pairs(storage.managers) do
    local manager = Manager.get(player_index)
    if manager and player_index ~= changing and Manager.selected(manager) == "settings" then
      Manager.refresh(player_index)
    end
  end
end)

-- keep teams and team leaders up to date (who may change the team values)
Events.on(defines.events.on_player_created, Teams.on_player_created)
Events.on(defines.events.on_player_changed_force, Teams.on_player_changed_force)
Events.on(defines.events.on_player_removed, Teams.on_player_removed)
-- granted rights ("Rights" tab) expire on a team change, when leaving the game and when the team is dissolved
Events.on(defines.events.on_player_changed_force, function(event) Rights.forget_player(event.player_index, event.force.index) end)
Events.on(defines.events.on_player_removed, function(event) Rights.forget_player(event.player_index) end)
-- removed players: clear their window entries (the windows themselves are gone with the player)
Events.on(defines.events.on_player_removed, function(event)
  local index = event.player_index
  for _, name in pairs({ "guis", "managers", "manager_prefs", "admin_windows", "readout_guis", "debug_windows", "report_windows" }) do
    local tbl = storage[name]
    if tbl then tbl[index] = nil end
  end
end)
Events.on(defines.events.on_player_joined_game, Teams.on_player_joined)
Events.on(defines.events.on_forces_merged, function(event)
  TeamConfig.forget(event.source_index) -- drop the team values of the dissolved force
  Rights.forget_force(event.source_index)
  Teams.on_forces_merged(event)
end)
Events.on_configuration_changed(Teams.rebuild)
-- about every 10 minutes (3600 heartbeats of 10 ticks): replace team leaders who are away for too long
Heartbeat.add_task("team-leaders", 3600, function()
  local cfg = Config.get()
  Teams.check_inactive(cfg and cfg.leader_inactive_days)
end)

-- "Automatic" follows the planet: refresh immediately on a change (also remote view).
Events.on(defines.events.on_player_changed_surface, function(event)
  if Manager.get(event.player_index) and Filter.follows_player(event.player_index) then
    Manager.refresh(event.player_index)
  end
end)

-- Close it after a mod update; it is rebuilt the next time it is opened.
Events.on_configuration_changed(Manager.close_all)

Heartbeat.add_task("manager-refresh", C.gui_refresh_every, Manager.refresh_all, 2)
