--- UTL Manager: tabs Depots, Stations, Networks, Inventory, History, Alerts.
--- Opened with the shortcut button or Ctrl + Shift + U.
--- It is only refreshed while the window is open, and only the visible tab.
local Pause = require("scripts.dispatcher.pause")
local Tabs = {
  depots = require("scripts.gui.manager.tab-depots"),
  stations = require("scripts.gui.manager.tab-stations"),
  networks = require("scripts.gui.manager.tab-networks"),
  inventory = require("scripts.gui.manager.tab-inventory"),
  history = require("scripts.gui.manager.tab-history"),
  statistics = require("scripts.gui.manager.tab-statistics"),
  alerts = require("scripts.gui.manager.tab-alerts"),
  settings = require("scripts.gui.manager.tab-settings"),
  rights = require("scripts.gui.manager.tab-rights"),
}
local Rights = require("scripts.core.rights")
local Filter = require("scripts.gui.manager.surface-filter")
local List = require("scripts.gui.common.list")
local Addons = require("scripts.api.addons")

local Manager = {}

local NAME = "utl_manager"
local SHORTCUT = "utl-toggle-manager"
-- Increase on every change of the window layout (old windows are then closed instead of refreshed).
local GUI_VERSION = 24 -- 24: history filter · 23: role filter · 22: "Rights" tab · 21: pause button/title · 20: pause network · 19: network check · 18: click an item, state remembered · 8: "Statistics" tab · 9: pinning, paging · 10: sort columns · 11: small arrow
-- 12: elevator checkbox in the "Networks" tab · 13: tabs of add-ons (register_manager_tab) · 14: item filter
-- 15: item filter larger and labelled "Filter" · 16: window larger and adjustable
-- 17: settings and inventory with boxes
local ORDER = { "depots", "stations", "networks", "inventory", "history", "statistics", "alerts", "settings", "rights" }
-- tabs only for some players: "Rights" only for managers (admins, team leaders)
local ONLY_FOR = { rights = Rights.is_manager }
-- Tabs that refresh themselves periodically (inventory only on a click, otherwise the detail list jumps;
-- settings never, otherwise the refresh would overwrite the field while typing).
local AUTO_REFRESH = { depots = true, stations = true, networks = true, history = true, statistics = true, alerts = true }

local function frame_button(parent, sprite, tooltip, action)
  return parent.add({
    type = "sprite-button",
    style = "frame_action_button",
    sprite = sprite,
    tooltip = tooltip,
    mouse_button_filter = { "left" },
    tags = { utl_mgr = action },
  })
end

--- Default size of the content; the columns in the tabs are designed for this width.
local BASE_WIDTH, BASE_HEIGHT = 1040, 620

--- Content size from the player settings, at most so large that the window fits on the screen.
local function content_size(player)
  local settings = player.mod_settings
  local width = settings["utl-manager-width"] and settings["utl-manager-width"].value or BASE_WIDTH
  local height = settings["utl-manager-height"] and settings["utl-manager-height"].value or BASE_HEIGHT
  local scale = player.display_scale > 0 and player.display_scale or 1
  local screen = player.display_resolution
  width = math.min(width, math.floor(screen.width / scale) - 60)
  height = math.min(height, math.floor(screen.height / scale) - 140)
  return math.max(width, 600), math.max(height, 400)
end

function Manager.get(player_index)
  local manager = storage.managers[player_index]
  if manager and manager.version == GUI_VERSION and manager.frame.valid then return manager end
  return nil
end

--- Remember tab, item filter and search for the next opening.
local function remember(manager)
  if not (manager.tabs and manager.tabs.valid) then return end
  local p = Filter.prefs(manager.player_index)
  local order = manager.order or ORDER
  p.tab = order[manager.tabs.selected_tab_index or 1]
  p.ware_filter = manager.ware_filter
  p.ware_value = manager.ware_button and manager.ware_button.valid and manager.ware_button.elem_value or nil
  p.search = manager.search_field and manager.search_field.valid and manager.search_field.visible
    and manager.search_field.text or nil
end

--- Take over the remembered state into a new window (only what still exists).
local function restore(manager)
  local p = storage.manager_prefs[manager.player_index]
  if not p then return end
  for i, name in ipairs(manager.order) do
    if name == p.tab then manager.tabs.selected_tab_index = i end
  end
  local value = p.ware_value
  if type(value) == "table" and value.name and p.ware_filter
    and ((value.type == "fluid" and prototypes.fluid[value.name]) or (value.type ~= "fluid" and prototypes.item[value.name])) then
    manager.ware_button.elem_value = value
    manager.ware_filter = p.ware_filter
  end
  if p.search and p.search ~= "" then
    manager.search_field.visible = true
    manager.search_field.text = p.search
    manager.search = string.lower(p.search)
  end
end

function Manager.close(player_index)
  local manager = storage.managers[player_index]
  if manager and manager.version == GUI_VERSION then remember(manager) end
  storage.managers[player_index] = nil
  if manager and manager.frame and manager.frame.valid then manager.frame.destroy() end
  local player = game.get_player(player_index)
  if player then
    local old = player.gui.screen[NAME]
    if old then old.destroy() end
    player.set_shortcut_toggled(SHORTCUT, false)
  end
end

function Manager.close_all()
  for _, player in pairs(game.players) do Manager.close(player.index) end
end

local ADDON = "addon:" -- tab of an add-on: "addon:<mod>"

local function selected_name(manager)
  local order = manager.order or ORDER
  return order[manager.tabs.selected_tab_index or 1] or order[1]
end

--- Refill the tab of an add-on: clear it and let the add-on build it.
local function refresh_addon(content, manager, name)
  local entry = Addons.data().tabs[name:sub(#ADDON + 1)]
  if not (content and content.valid) then return end
  content.clear()
  if entry then Addons.call(entry.mod, entry.interface, entry.build, content, manager.player_index) end
end

--- Refill the visible tab. `auto` = called from the heartbeat.
function Manager.refresh(player_index, auto)
  local manager = Manager.get(player_index)
  if not manager then
    if storage.managers[player_index] then Manager.close(player_index) end
    return
  end
  local name = selected_name(manager)
  if auto and not AUTO_REFRESH[name] then return end
  if name:sub(1, #ADDON) == ADDON then
    if not auto then refresh_addon(manager.refs[name], manager, name) end
    return
  end
  if manager.paused_label and manager.paused_label.valid then manager.paused_label.visible = Pause.all(manager.force) end
  Filter.apply(manager, manager.surface_pick) -- selected surface for this pass
  List.scale = manager.scale or 1
  Tabs[name].refresh(manager.refs[name], manager)
end

function Manager.refresh_all()
  for player_index in pairs(storage.managers) do
    -- do not refresh pinned managers of players who are not connected
    local player = game.get_player(player_index)
    if player and player.connected then Manager.refresh(player_index, true) end
  end
end

function Manager.open(player)
  Manager.close(player.index)
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true

  local bar = frame.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.drag_target = frame
  bar.add({ type = "label", style = "frame_title", caption = { "utl-manager.title" }, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_titlebar_drag_handle", ignored_by_interaction = true })
  -- everything paused (shortcut bar): clearly in the title bar
  local paused_label = bar.add({ type = "label", caption = { "utl-manager.paused-all-title" }, visible = false,
    tooltip = { "utl-manager.paused-all-tooltip" } })
  paused_label.style.font = "default-bold"
  paused_label.style.font_color = { 1, 0.35, 0.3 }
  paused_label.style.right_margin = 8
  local search = bar.add({
    type = "textfield",
    style = "flib_titlebar_search_textfield",
    visible = false,
    lose_focus_on_confirm = true,
    clear_and_focus_on_right_click = true,
    tags = { utl_mgr = "search" },
  })
  -- planet selection (only visible with Space Age)
  local surface_pick = bar.add({ type = "drop-down", visible = false, tooltip = { "utl-manager.surface-tooltip" },
    tags = { utl_mgr = "surface" } })
  surface_pick.style.width = 230
  surface_pick.style.height = 24
  surface_pick.style.top_margin = -2
  local pin = frame_button(bar, "flib_pin_white", { "utl-manager.pin" }, "pin")
  -- item filter: choose an item or fluid, right click clears it (surface-filter.lua, Filter.ware)
  local ware_label = bar.add({ type = "label", caption = { "utl-manager.ware-filter-label" },
    tooltip = { "utl-manager.ware-filter" } })
  ware_label.style.font = "default-small"
  ware_label.style.left_margin = 4
  local ware_button = bar.add({ type = "choose-elem-button", elem_type = "signal", style = "frame_button",
    elem_filters = { { filter = "type", type = "item" }, { filter = "type", type = "fluid" } },
    tooltip = { "utl-manager.ware-filter" }, tags = { utl_mgr = "ware_filter" } })
  -- same look as the title bar buttons next to it, but wider so that it stands out
  ware_button.style.height = 24
  ware_button.style.width = 40
  ware_button.style.padding = 0
  frame_button(bar, "utility/search", { "utl-manager.search" }, "toggle_search")
  frame_button(bar, "utility/refresh", { "utl-manager.refresh" }, "refresh")
  frame_button(bar, "utility/close", { "utl-manager.close" }, "close")

  local width, height = content_size(player)
  List.scale = width / BASE_WIDTH
  local tabs = frame.add({ type = "tabbed-pane", style = "tabbed_pane_with_no_side_padding",
    tags = { utl_mgr = "tabs" } })
  local refs = {}
  local order = {}
  for _, name in ipairs(ORDER) do
    if not ONLY_FOR[name] or ONLY_FOR[name](player) then order[#order + 1] = name end
  end
  -- tabs of add-ons at the end (the add-on builds the content when the tab is selected)
  local captions = {}
  for _, entry in ipairs(Addons.list("tabs")) do
    order[#order + 1] = ADDON .. entry.mod
    captions[ADDON .. entry.mod] = entry.caption or entry.mod
  end
  for _, name in ipairs(order) do
    local tab = tabs.add({ type = "tab", caption = captions[name] or { "utl-manager.tab-" .. name } })
    local content = tabs.add({ type = "flow", direction = "vertical" })
    content.style.width = width
    content.style.height = height
    content.style.padding = 8
    content.style.vertical_spacing = 8
    tabs.add_tab(tab, content)
    refs[name] = captions[name] and content or Tabs[name].build(content)
  end
  tabs.selected_tab_index = 1

  storage.managers[player.index] = {
    version = GUI_VERSION,
    player_index = player.index,
    frame = frame,
    tabs = tabs,
    order = order,
    search_field = search,
    surface_pick = surface_pick,
    ware_button = ware_button,
    paused_label = paused_label,
    scale = width / BASE_WIDTH,
    search = "",
    refs = refs,
    pin_button = pin,
    pinned = false,
  }
  restore(storage.managers[player.index])
  player.opened = frame
  player.set_shortcut_toggled(SHORTCUT, true)
  Manager.refresh(player.index)
end

function Manager.toggle(player)
  if Manager.get(player.index) then Manager.close(player.index) else Manager.open(player) end
end

function Manager.is_window(element)
  return element and element.valid and element.name == NAME
end

--- Pin: the window stays open even if the player opens another one or presses E
--- (it is then no longer player.opened). Unpinning makes it the opened window again.
function Manager.toggle_pin(manager, player)
  manager.pinned = not manager.pinned
  local button = manager.pin_button
  if button and button.valid then
    button.style = manager.pinned and "flib_selected_frame_action_button" or "frame_action_button"
    button.sprite = manager.pinned and "flib_pin_black" or "flib_pin_white"
  end
  if manager.pinned then
    if player.opened == manager.frame then player.opened = nil end
  else
    player.opened = manager.frame
  end
end

function Manager.toggle_search(manager)
  local field = manager.search_field
  field.visible = not field.visible
  if field.visible then
    field.focus()
  else
    field.text = ""
    manager.search = ""
  end
end

--- Clear the item filter and the search (button in the "History" tab).
function Manager.clear_filter(manager)
  manager.ware_filter = nil
  manager.ware_button.elem_value = nil
  manager.search = ""
  manager.search_field.text = ""
  manager.search_field.visible = false
end

function Manager.set_search(manager, text)
  manager.search = string.lower(text)
end

--- Name of the visible tab.
function Manager.selected(manager)
  return selected_name(manager)
end

--- Select a tab by name (e.g. for the tips scenes).
function Manager.select(player_index, name)
  local manager = Manager.get(player_index)
  if not manager then return end
  for index, tab in ipairs(manager.order or ORDER) do
    if tab == name then
      manager.tabs.selected_tab_index = index
      Manager.refresh(player_index)
    end
  end
end

--- Pass on an action of a tab (e.g. depot selection).
function Manager.tab(name)
  return Tabs[name]
end

return Manager
