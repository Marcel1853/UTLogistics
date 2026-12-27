--- Station window: three tabs "Station", "Values", "Options", two columns.
---   left:  status, preview, network, roles, amount editor, request slots, live items
---   right: sections general / provider / requester / depot with icon rows
--- UTL train stop:  laid out like Factorio's train stop window, which it replaces (layout.lua): name, colour, preview, limit,
---                  priority, network and roles on the left, the tabs in one column on the right plus one with the trains. Factorio does
---                  not let a mod change its own window. A button in the title bar still opens it.
local Builder = require("scripts.gui.common.builder")
local Main = require("scripts.gui.station.panel-main")
local Values = require("scripts.gui.station.panel-values")
local Options = require("scripts.gui.station.panel-options")
local RequestsSection = require("scripts.gui.station.section-requests")
local Goods = require("scripts.gui.station.section-goods")
local CleanupSection = require("scripts.gui.station.section-cleanup")
local StorageSection = require("scripts.gui.station.section-storage")
local StopSection = require("scripts.gui.station.section-stop")
local Layout = require("scripts.gui.station.layout")
local Trains = require("scripts.gui.station.section-trains")
local Addons = require("scripts.api.addons")
local Registry = require("scripts.stations.registry")
local Fields = require("scripts.stations.fields")
local RenamePopup = require("scripts.gui.station.rename-popup")

local Window = {}

local NAME = "utl_station_window"
local OLD_DOCK = "utl_station_dock" -- up to 0.0.35
-- Increase on every change of the window layout: open windows from old saves are then
-- closed instead of being refreshed with the wrong layout.
local GUI_VERSION = 28 -- 28: "Stock" in the goods tab, switch "Unloading as positive numbers" · 27: own window "Change stop name" with the list of stop names · 26: train stop: own window instead of the panel at Factorio's window · 25: tabs for the combinator too · 24: "Options" tab (output, position, paused) · 23: tabs scroll instead of going beyond the screen · 22: switch "paused" · 21: hints and "Why is no train coming?" below the status · 11: network section tidied up · 12: cleanup offer · 13: storage · 14: calculating with s
-- 19: roles and sections of add-ons (interface for other mods)
-- 18: fuel station "Request fuel"
-- 17: role "Active provider", roles in a frame
-- 16: switch "deliver via the space elevator" (only with Space Exploration)
-- 15: depot output

function Window.is_window(element)
  return element and element.valid and element.name == NAME
end

function Window.close(player_index)
  local gui = storage.guis[player_index]
  storage.guis[player_index] = nil
  if gui and gui.frame and gui.frame.valid then gui.frame.destroy() end
  local player = game.get_player(player_index)
  if player then RenamePopup.close(player) end -- "Change stop name" belongs to the window
end

--- Close all UTL windows (after a mod update); also orphaned ones without a storage entry.
function Window.close_all()
  for player_index in pairs(storage.guis) do Window.close(player_index) end
  for _, player in pairs(game.players) do
    RenamePopup.close(player)
    for _, root in ipairs({ player.gui.screen, player.gui.relative }) do
      for _, name in ipairs({ NAME, OLD_DOCK }) do
        if root[name] then root[name].destroy() end
      end
    end
  end
end

local function create_frame(player)
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true
  Builder.titlebar(frame, { "utl-gui.station-title" }, "close")
  return frame
end

--- Open Factorio's own train stop window, without UTL (button in the title bar).
function Window.open_factorio(player, stop)
  storage.factorio_window = storage.factorio_window or {}
  storage.factorio_window[player.index] = stop.unit_number
  player.opened = stop
end

--- Was the window of this train stop opened with `open_factorio`? Then UTL does not replace it. Applies once.
function Window.wants_factorio(player_index, stop)
  local list = storage.factorio_window
  local unit = list and list[player_index]
  if unit then list[player_index] = nil end
  return unit ~= nil and unit == stop.unit_number
end

--- `standalone`: train stop in one narrow column, without the train stop and circuit parts (tips scenes: less room).
function Window.open(player, station, standalone)
  -- rebuild of the same station (Enter, ⟲, role …): keep the tab and the moved position
  local previous = storage.guis[player.index]
  local keep_tab, keep_location = nil, nil
  if previous and previous.unit == station.unit then
    if previous.tabs and previous.tabs.valid then keep_tab = previous.tabs.selected_tab_index end
    local old = previous.frame
    if old and old.valid and old.parent == player.gui.screen then keep_location = old.location end
  end
  Window.close(player.index)
  -- remains of old windows/panels without a storage entry (e.g. from older saves).
  for _, root in ipairs({ player.gui.screen, player.gui.relative }) do
    for _, name in ipairs({ NAME, OLD_DOCK }) do
      if root[name] then root[name].destroy() end
    end
  end

  Fields.fill(station.config) -- add missing values of older stations
  local is_stop = station.kind == "stop"
  local stop_layout = is_stop and not standalone and Layout.train_stop(player, station, NAME) or nil
  local single = is_stop -- train stop: one column, two would be half empty
  local frame = stop_layout and stop_layout.frame or create_frame(player)
  if keep_location then frame.location = keep_location end
  -- Three tabs instead of everything one below the other
  local tabs = (stop_layout and stop_layout.right or frame).add({ type = "tabbed-pane" })
  tabs.style.vertically_stretchable = true
  local pages = {}
  for i, name in ipairs({ "station", "values", "options" }) do
    local tab = tabs.add({ type = "tab", caption = { stop_layout and i == 1 and "utl-param.tab-goods" or "utl-gui.tab-" .. name } })
    pages[i] = (stop_layout and Layout.stop_page or Layout.page)(tabs, player)
    tabs.add_tab(tab, pages[i])
  end

  local slots, width = nil, nil
  if stop_layout then slots, width = Layout.stop_slots(player) end
  local main, left, left2, trains
  if stop_layout then
    main = Main.build(stop_layout.left, station, true, StopSection)
    left, left2 = Layout.columns(pages[1], single, width)
    trains = Trains.build(tabs, function(parent) return Layout.stop_page(parent, player) end, width)
  else
    left, left2 = Layout.columns(pages[1], single)
    main = Main.build(left, station, not single)
    if single then left.add({ type = "line" }) end
    left = left2
  end
  tabs.selected_tab_index = math.min(keep_tab or 1, #tabs.tabs)
  -- storage: minimum/maximum per item instead of request slots
  local requests = nil
  if not StorageSection.build(left, station) then requests = RequestsSection.build(left, station, slots) end
  local goods = Goods.build(left2, station, slots)

  Options.build(Layout.box(pages[3], width or (single and Layout.WIDTH or Layout.WIDE)), station)
  local values, right = Layout.columns(pages[2], single, width)
  Values.build(values, right, station)
  CleanupSection.build(right, station)
  -- sections of add-ons (register_gui_section): hand over an empty flow, the add-on builds in it
  for _, entry in ipairs(Addons.list("sections")) do
    local flow = right.add({ type = "flow", direction = "vertical", tags = { utl_addon = entry.mod } })
    Addons.call(entry.mod, entry.interface, entry.build, flow, station.unit, player.index)
    if flow.valid and #flow.children == 0 then flow.destroy() end
  end

  player.opened = frame -- closes Factorio's window
  storage.guis[player.index] = {
    version = GUI_VERSION, frame = frame, unit = station.unit, main = main, requests = requests, goods = goods,
    tabs = tabs, standalone = standalone, stop = stop_layout and stop_layout.header, trains = trains,
  }
  Window.refresh(player.index)
end

--- Updates status and live items. Closes the window if the station is gone.
function Window.refresh(player_index)
  local gui = storage.guis[player_index]
  if not gui then return end
  if gui.version ~= GUI_VERSION then -- window from an older mod version
    Window.close(player_index)
    return
  end
  local station = Registry.get(gui.unit)
  if not (station and station.entity.valid and gui.frame.valid) then
    Window.close(player_index)
    return
  end
  Main.refresh(gui.main, station, game.get_player(player_index))
  Goods.refresh(gui.goods, station)
  if gui.trains then Trains.refresh(gui.trains, station.stop, gui.tabs.selected_tab_index) end
end

--- Heartbeat task: only refresh open windows.
function Window.refresh_all()
  for player_index in pairs(storage.guis) do
    local player = game.get_player(player_index)
    if player and player.connected then Window.refresh(player_index) end
  end
end

--- Select a tab (1 = Station/Goods, 2 = Values, 3 = Options).
function Window.select_tab(player_index, index)
  local gui = Window.get(player_index)
  if gui and gui.tabs and gui.tabs.valid then gui.tabs.selected_tab_index = index end
end

function Window.get(player_index)
  local gui = storage.guis[player_index]
  if gui and gui.version == GUI_VERSION then return gui end
  return nil
end


return Window
