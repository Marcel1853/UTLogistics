--- UTL-Manager (Vorbild LTN Manager): Reiter Depots, Stationen, Netzwerke, Inventar, Verlauf, Alarme.
--- Öffnen über den Shortcut-Knopf oder Strg + Umschalt + U.
--- Aufgefrischt wird nur, solange das Fenster offen ist, und nur der sichtbare Reiter.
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
-- Bei jedem Umbau des Fensters erhöhen (alte Fenster werden dann geschlossen statt aufgefrischt).
local GUI_VERSION = 23 -- 23: Rollen-Filter · 22: Reiter „Rechte“ · 21: Pause-Knopf/Titel · 20: Netz pausieren · 19: Netzwerk-Check · 18: Ware anklicken, Zustand gemerkt · 8: Reiter „Statistik“ · 9: Anheften, Blättern · 10: Spalten sortieren · 11: kleiner Pfeil
-- 12: Aufzug-Häkchen im Reiter „Netzwerke“ · 13: Reiter von Add-ons (register_manager_tab) · 14: Waren-Filter
-- 15: Waren-Filter größer und mit Beschriftung „Filter“ · 16: Fenster größer und einstellbar
-- 17: Einstellungen und Inventar mit Kästen
local ORDER = { "depots", "stations", "networks", "inventory", "history", "statistics", "alerts", "settings", "rights" }
-- Reiter nur für manche Spieler: „Rechte“ nur für Verwalter (Admins, Team-Leiter)
local ONLY_FOR = { rights = Rights.is_manager }
-- Reiter, die sich im Takt selbst auffrischen (Inventar nur auf Klick, sonst springt die Detailliste;
-- Einstellungen nie, sonst überschriebe der Takt das Feld beim Tippen).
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

--- Standardgröße des Inhalts; die Spalten in den Reitern sind für diese Breite ausgelegt.
local BASE_WIDTH, BASE_HEIGHT = 1040, 620

--- Inhaltsgröße aus den Spieler-Einstellungen, höchstens so groß, dass das Fenster auf den Bildschirm passt.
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

--- Reiter, Waren-Filter und Suche für das nächste Öffnen merken.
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

--- Gemerkten Zustand in ein neues Fenster übernehmen (nur, was es noch gibt).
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

local ADDON = "addon:" -- Reiter eines Add-ons: "addon:<mod>"

local function selected_name(manager)
  local order = manager.order or ORDER
  return order[manager.tabs.selected_tab_index or 1] or order[1]
end

--- Reiter eines Add-ons neu befüllen: leeren und das Add-on bauen lassen.
local function refresh_addon(content, manager, name)
  local entry = Addons.data().tabs[name:sub(#ADDON + 1)]
  if not (content and content.valid) then return end
  content.clear()
  if entry then Addons.call(entry.mod, entry.interface, entry.build, content, manager.player_index) end
end

--- Sichtbaren Reiter neu befüllen. `auto` = Aufruf aus dem Takt.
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
  Filter.apply(manager, manager.surface_pick) -- gewählte Oberfläche für diesen Durchlauf
  List.scale = manager.scale or 1
  Tabs[name].refresh(manager.refs[name], manager)
end

function Manager.refresh_all()
  for player_index in pairs(storage.managers) do
    -- angeheftete Manager von Spielern, die nicht verbunden sind, nicht auffrischen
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
  -- alles pausiert (Shortcut-Leiste): deutlich in der Titelleiste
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
  -- Planeten-Auswahl (nur mit Space Age sichtbar)
  local surface_pick = bar.add({ type = "drop-down", visible = false, tooltip = { "utl-manager.surface-tooltip" },
    tags = { utl_mgr = "surface" } })
  surface_pick.style.width = 230
  surface_pick.style.height = 24
  surface_pick.style.top_margin = -2
  local pin = frame_button(bar, "flib_pin_white", { "utl-manager.pin" }, "pin")
  -- Waren-Filter: Gegenstand oder Flüssigkeit wählen, Rechtsklick leert ihn (surface-filter.lua, Filter.ware)
  local ware_label = bar.add({ type = "label", caption = { "utl-manager.ware-filter-label" },
    tooltip = { "utl-manager.ware-filter" } })
  ware_label.style.font = "default-small"
  ware_label.style.left_margin = 4
  local ware_button = bar.add({ type = "choose-elem-button", elem_type = "signal", style = "frame_button",
    elem_filters = { { filter = "type", type = "item" }, { filter = "type", type = "fluid" } },
    tooltip = { "utl-manager.ware-filter" }, tags = { utl_mgr = "ware_filter" } })
  -- gleiche Optik wie die Titelleisten-Knöpfe daneben, aber breiter, damit er auffällt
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
  -- Reiter von Add-ons hinten an (Inhalt baut das Add-on, wenn der Reiter gewählt wird)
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

--- Anheften: das Fenster bleibt offen, auch wenn der Spieler ein anderes öffnet oder E drückt
--- (es ist dann nicht mehr player.opened). Wieder lösen macht es zum geöffneten Fenster.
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

function Manager.set_search(manager, text)
  manager.search = string.lower(text)
end

--- Name des sichtbaren Reiters.
function Manager.selected(manager)
  return selected_name(manager)
end

--- Reiter per Name wählen (z. B. für die Tipps-Szenen).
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

--- Aktion eines Reiters weiterreichen (z. B. Depot-Auswahl).
function Manager.tab(name)
  return Tabs[name]
end

return Manager
