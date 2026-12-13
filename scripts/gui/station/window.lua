--- Station window: three tabs "Station", "Values", "Options".
---   left:  status, preview, network, roles, amount editor, request slots, live items
---   right: sections general / provider / requester / depot with icon rows
--- UTL combinator:  own window, both boxes side by side.
--- UTL train stop:  panel on the left of the vanilla train stop window (the circuit panel is on the right), boxes one
---                  below the other, without a preview (vanilla already shows it).
local C = require("scripts.core.constants")
local Builder = require("scripts.gui.common.builder")
local Main = require("scripts.gui.station.panel-main")
local Values = require("scripts.gui.station.panel-values")
local Options = require("scripts.gui.station.panel-options")
local RequestsSection = require("scripts.gui.station.section-requests")
local Goods = require("scripts.gui.station.section-goods")
local CleanupSection = require("scripts.gui.station.section-cleanup")
local StorageSection = require("scripts.gui.station.section-storage")
local Addons = require("scripts.api.addons")
local Registry = require("scripts.stations.registry")
local Fields = require("scripts.stations.fields")

local Window = {}

local NAME = "utl_station_window"
-- In free mode: small panel at the vanilla train stop window with only the position buttons. After opening, the free
-- window is behind the train stop window (Factorio puts the one opened/clicked last in front)
-- – without this panel it would be impossible to dock it again.
local DOCK = "utl_station_dock"
-- Increase on every change of the window layout: open windows from old saves are then
-- closed instead of being refreshed with the wrong layout.
local GUI_VERSION = 25 -- 25: tabs for the combinator too · 24: "Options" tab (output, position, paused) · 23: tabs scroll instead of going beyond the screen · 22: switch "paused" · 21: hints and "Why is no train coming?" below the status · 11: network section tidied up · 12: cleanup offer · 13: storage · 14: calculating with s
-- 20: docking panel in free mode (buttons left/right/free at the train stop window)
-- 19: roles and sections of add-ons (interface for other mods)
-- 18: position of the panel can be chosen (left/right/free), fuel station "Request fuel"
-- 17: role "Active provider", roles in a frame
-- 16: switch "deliver via the space elevator" (only with Space Exploration)
-- 15: depot output, panel at the UTL port too

--- Names of the UTL train stops to whose window the panel is attached – only those that exist as a
--- prototype (the UTL port only with Cargo Ships).
local function anchor_names()
  local names = {}
  for name in pairs(C.utl_stops) do
    if prototypes.entity[name] then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end
-- widths to match the content (inner border of the box 2 × 12 px):
local WIDTH = 10 * 40 + 24 -- one column: 10 slots
local COLUMN_GAP = 12

function Window.is_window(element)
  return element and element.valid and element.name == NAME
end

--- Where the panel sits at the UTL train stop (per player): "left" (default),
--- "right" or "free" (own movable window).
local POSITIONS = { "left", "right", "free" }
function Window.position(player_index)
  local p = storage.station_window_pos and storage.station_window_pos[player_index]
  return p and p.side or "left"
end

function Window.set_position(player_index, side)
  storage.station_window_pos = storage.station_window_pos or {}
  local p = storage.station_window_pos[player_index] or {}
  p.side = side
  storage.station_window_pos[player_index] = p
end

function Window.close(player_index)
  local gui = storage.guis[player_index]
  storage.guis[player_index] = nil
  local frame = gui and gui.frame
  if frame and frame.valid then
    -- free window: remember the position
    if gui.free and frame.parent and frame.parent.name == "screen" then
      storage.station_window_pos = storage.station_window_pos or {}
      local p = storage.station_window_pos[player_index] or { side = "free" }
      p.location = frame.location
      storage.station_window_pos[player_index] = p
    end
    frame.destroy()
  end
  if gui and gui.dock and gui.dock.valid then gui.dock.destroy() end
end

--- Close all UTL windows (after a mod update); also orphaned ones without a storage entry.
function Window.close_all()
  for player_index in pairs(storage.guis) do Window.close(player_index) end
  for _, player in pairs(game.players) do
    for _, root in ipairs({ player.gui.screen, player.gui.relative }) do
      for _, name in ipairs({ NAME, DOCK }) do
        if root[name] then root[name].destroy() end
      end
    end
  end
end

--- Arrows "left / right / free" in the title bar of the train stop panel (like vanilla
--- "back/forward"); the active position is pressed.
local function position_buttons(bar, player)
  local side = Window.position(player.index)
  local sprites = { left = "utility/backward_arrow", right = "utility/forward_arrow", free = "utility/expand" }
  for _, p in ipairs(POSITIONS) do
    bar.add({ type = "sprite-button", style = "frame_action_button", sprite = sprites[p], toggled = p == side,
      tooltip = { "utl-gui.window-position-" .. p }, tags = { utl_action = "window_pos", side = p } })
  end
end

--- Docking panel at the vanilla train stop window (only in free mode): title and the buttons left/right/free.
local function dock_panel(player)
  local panel = player.gui.relative.add({
    type = "frame",
    name = DOCK,
    direction = "vertical",
    anchor = { gui = defines.relative_gui_type.train_stop_gui, position = defines.relative_gui_position.left,
      names = anchor_names() },
  })
  local bar = panel.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.add({ type = "label", style = "frame_title", caption = { "utl-gui.station-title" }, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_horizontal_pusher", ignored_by_interaction = true })
  position_buttons(bar, player)
  return panel
end

--- `standalone`: train stop panel as a window of its own instead of at the vanilla train stop window (tips
--- scenes: there the circuit window of the train stop would push the panel out of the picture).
local function create_frame(player, station, standalone)
  local side = Window.position(player.index)
  if station.kind == "stop" and not standalone and side ~= "free" then
    local panel = player.gui.relative.add({
      type = "frame",
      name = NAME,
      direction = "vertical",
      anchor = {
        gui = defines.relative_gui_type.train_stop_gui,
        -- left by default (the circuit panel is on the right); can be chosen with the buttons at the top of the panel
        position = side == "right" and defines.relative_gui_position.right or defines.relative_gui_position.left,
        names = anchor_names(), -- UTL train stop and (with Cargo Ships) UTL port
      },
    })
    -- own title bar (instead of caption): room for the position arrows like vanilla "back/forward"
    local bar = panel.add({ type = "flow", style = "flib_titlebar_flow" })
    bar.add({ type = "label", style = "frame_title", caption = { "utl-gui.station-title" }, ignored_by_interaction = true })
    bar.add({ type = "empty-widget", style = "flib_horizontal_pusher", ignored_by_interaction = true })
    position_buttons(bar, player)
    return panel
  end
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  local saved = storage.station_window_pos and storage.station_window_pos[player.index]
  if station.kind == "stop" and side == "free" and saved and saved.location then
    frame.location = saved.location
  elseif station.kind == "stop" and side == "free" and not standalone then
    -- first free window at the top left instead of centred: that way it does not cover the train stop window
    frame.location = { x = math.floor(24 * player.display_scale), y = math.floor(player.display_resolution.height * 0.12) }
  else
    frame.auto_center = true
  end
  local bar = Builder.titlebar(frame, { "utl-gui.station-title" }, "close")
  frame.bring_to_front() -- free window: in front of the train stop window if possible
  if station.kind == "stop" and not standalone then
    -- position arrows before the close button
    local close = bar.children[#bar.children]
    position_buttons(bar, player)
    close.destroy()
    bar.add({ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
      tooltip = { "gui.close-instruction" }, tags = { utl_action = "close" } })
  end
  return frame
end


--- Content of a tab: scrolls instead of getting higher than the screen. Otherwise Factorio would push the
--- train stop window down (storage with 20 items plus hints).
local function tab_page(tabs, player)
  local page = tabs.add({ type = "scroll-pane", direction = "vertical", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto", style = "flib_naked_scroll_pane_no_padding" })
  page.style.maximal_height = math.max(300, math.floor(player.display_resolution.height / player.display_scale) - 260)
  return page
end

local function box(parent, width)
  local frame = parent.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  frame.style.width = width
  frame.style.vertically_stretchable = true
  local flow = frame.add({ type = "flow", direction = "vertical" })
  flow.style.vertical_spacing = 6
  return flow
end

--- Columns of a tab: one (the same one twice) or two side by side.
local function columns(page, single)
  if single then
    local only = box(page, WIDTH)
    return only, only
  end
  local flow = page.add({ type = "flow", direction = "horizontal" })
  flow.style.horizontal_spacing = COLUMN_GAP
  return box(flow, WIDTH), box(flow, WIDTH)
end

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
    for _, name in ipairs({ NAME, DOCK }) do
      if root[name] then root[name].destroy() end
    end
  end

  Fields.fill(station.config) -- add missing values of older stations
  local is_stop = station.kind == "stop"
  local frame = create_frame(player, station, standalone)
  if keep_location and frame.parent == player.gui.screen then frame.location = keep_location end
  -- Three tabs instead of everything one below the other. The panel at the train stop is narrow (one column); the own
  -- window of the combinator has room for two columns.
  local tabs = frame.add({ type = "tabbed-pane" })
  local pages = {}
  for i, name in ipairs({ "station", "values", "options" }) do
    local tab = tabs.add({ type = "tab", caption = { "utl-gui.tab-" .. name } })
    pages[i] = tab_page(tabs, player)
    tabs.add_tab(tab, pages[i])
  end
  tabs.selected_tab_index = keep_tab or 1

  local left, left2 = columns(pages[1], is_stop)
  local main = Main.build(left, station, not is_stop)
  if is_stop then left.add({ type = "line" }) end
  -- storage: minimum/maximum per item instead of request slots
  local requests = nil
  if not StorageSection.build(left2, station) then requests = RequestsSection.build(left2, station) end
  local goods = Goods.build(left2, station)

  Options.build(box(pages[3], is_stop and WIDTH or 2 * WIDTH + COLUMN_GAP), station)
  local values, right = columns(pages[2], is_stop)
  Values.build(values, right, station)
  CleanupSection.build(right, station)
  -- sections of add-ons (register_gui_section): hand over an empty flow, the add-on builds in it
  for _, entry in ipairs(Addons.list("sections")) do
    local flow = right.add({ type = "flow", direction = "vertical", tags = { utl_addon = entry.mod } })
    Addons.call(entry.mod, entry.interface, entry.build, flow, station.unit, player.index)
    if flow.valid and #flow.children == 0 then flow.destroy() end
  end

  -- For the combinator our window replaces the vanilla window.
  if standalone or not is_stop then player.opened = frame end
  local free = station.kind == "stop" and not standalone and Window.position(player.index) == "free"
  storage.guis[player.index] = {
    version = GUI_VERSION, frame = frame, unit = station.unit, main = main, requests = requests, goods = goods,
    tabs = tabs, standalone = standalone, free = free, dock = free and dock_panel(player) or nil,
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
end

--- Heartbeat task: only refresh open windows.
function Window.refresh_all()
  for player_index in pairs(storage.guis) do
    local player = game.get_player(player_index)
    if player and player.connected then Window.refresh(player_index) end
  end
end

--- Select a tab (1 = Station, 2 = Values, 3 = Options).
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
