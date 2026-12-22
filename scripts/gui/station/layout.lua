--- Boxes, columns and tab pages of the station window, plus the frame of the UTL train stop window, which is laid out like
--- Factorio's own: on the left name, preview and settings, on the right the tabs, next to it the circuit or logistic
--- connection as an attached window of the same height that the title bar switches on and off.
local StopSection = require("scripts.gui.station.section-stop")
local Circuit = require("scripts.gui.station.panel-circuit")

local Layout = {}

-- widths to match the content (inner border of the box 2 × 12 px):
Layout.WIDTH = 10 * 40 + 24 -- one column: 10 slots
Layout.GAP = 12
local SLOTS, SLOTS_NARROW = 14, 10 -- tabs of the train stop: item slots per row
local WIDE_SCREEN = 1400 -- from this screen width on the wide tabs fit next to the connection window
Layout.WIDE = 2 * Layout.WIDTH + Layout.GAP

local MIN_HEIGHT = 720 -- as high as the circuit connection: the window keeps its size when that is switched on or off
local PANELS = { circuit = "circuit_network_panel", logistic = "logistic_network_panel_white" }

local function screen_height(player)
  return math.floor(player.display_resolution.height / player.display_scale)
end

--- Content of a tab: scrolls instead of getting higher than the screen.
--- `height` = highest the page may get.
function Layout.page(parent, player, height)
  local page = parent.add({ type = "scroll-pane", direction = "vertical", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto", style = "flib_naked_scroll_pane_no_padding" })
  page.style.maximal_height = height or math.max(300, screen_height(player) - 260)
  return page
end

function Layout.box(parent, width)
  local frame = parent.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  frame.style.width = width
  frame.style.vertically_stretchable = true
  local flow = frame.add({ type = "flow", direction = "vertical" })
  flow.style.vertical_spacing = 6
  return flow
end

--- Columns of a tab: one (the same one twice, `width`) or two side by side.
function Layout.columns(page, single, width)
  if single then
    local only = Layout.box(page, width or Layout.WIDTH)
    return only, only
  end
  local flow = page.add({ type = "flow", direction = "horizontal" })
  flow.style.horizontal_spacing = Layout.GAP
  return Layout.box(flow, Layout.WIDTH), Layout.box(flow, Layout.WIDTH)
end

-- ── UTL train stop ────────────────────────────────────────────────────────────────────────────

--- Height the content of the train stop window may have at most: the screen without title bar and a small margin.
local function content_height(player)
  return math.max(300, screen_height(player) - 80)
end

--- Page for a tab of the train stop window: takes the height that is there and scrolls. It never makes the window
--- higher, no matter how many trains or values it holds, so the window keeps its size from tab to tab.
function Layout.stop_page(parent, player)
  local page = Layout.page(parent, player, content_height(player) - 60)
  page.style.natural_height = 200
  page.style.vertically_stretchable = true
  return page
end

--- Item slots per row in the tabs of the train stop window and the width that goes with them.
function Layout.stop_slots(player)
  local slots = player.display_resolution.width / player.display_scale >= WIDE_SCREEN and SLOTS or SLOTS_NARROW
  return slots, slots * 40 + 24
end

--- Which connection window the player has open: { circuit, logistic }. Both share the same place, so at most one is on.
--- Remembered per player.
function Layout.panels(player_index)
  storage.station_panels = storage.station_panels or {}
  local panels = storage.station_panels[player_index]
  if not panels then
    panels = { circuit = true, logistic = false }
    storage.station_panels[player_index] = panels
  end
  return panels
end

function Layout.toggle_panel(player_index, name)
  if not PANELS[name] then return end
  local panels = Layout.panels(player_index)
  local on = not panels[name]
  for other in pairs(PANELS) do panels[other] = false end
  panels[name] = on
end

local function titlebar(frame, root, caption)
  local bar = frame.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.drag_target = root
  bar.add({ type = "label", style = "frame_title", caption = caption, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_titlebar_drag_handle", ignored_by_interaction = true })
  return bar
end

local function title_button(bar, sprite, tooltip, tags, toggled)
  bar.add({ type = "sprite-button", style = "frame_action_button", sprite = sprite, tooltip = tooltip, tags = tags,
    toggled = toggled == true })
end

--- Returns { frame, left, right, header }: the sections go into `left`, the tabs into `right`.
function Layout.train_stop(player, station, name)
  local stop = station.stop
  local panels = Layout.panels(player.index)
  local root = player.gui.screen.add({ type = "frame", name = name, style = "invisible_frame", direction = "horizontal" })
  root.auto_center = true

  local main = root.add({ type = "frame", direction = "vertical" })
  local bar = titlebar(main, root, stop.localised_name)
  title_button(bar, "utility/" .. PANELS.circuit, { "gui-control-behavior.circuit-network" },
    { utl_action = "stop_panel", panel = "circuit" }, panels.circuit)
  title_button(bar, "utility/" .. PANELS.logistic, { "gui-control-behavior.logistic-network" },
    { utl_action = "stop_panel", panel = "logistic" }, panels.logistic)
  title_button(bar, "utility/expand", { "utl-gui.factorio-window" }, { utl_action = "factorio_window" })
  title_button(bar, "utility/close", { "gui.close-instruction" }, { utl_action = "close" })

  local body = main.add({ type = "flow", direction = "horizontal" })
  body.style.horizontal_spacing = Layout.GAP
  local side = body.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
  side.style.width = Layout.WIDTH
  side.style.minimal_height = math.min(MIN_HEIGHT, content_height(player))
  side.style.maximal_height = content_height(player) -- with the colour selection open the rest scrolls
  side.style.vertically_stretchable = true
  local header = StopSection.build_header(side, stop)
  local page = Layout.page(side, player, content_height(player))
  page.style.padding = 12
  local left = page.add({ type = "flow", direction = "vertical" })
  left.style.vertical_spacing = 6
  left.style.horizontally_stretchable = true

  local right = body.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  right.style.vertically_stretchable = true

  for _, entry in ipairs({ { "circuit", "circuit-connection" }, { "logistic", "logistic-connection" } }) do
    if panels[entry[1]] then
      local frame = root.add({ type = "frame", direction = "vertical" })
      frame.style.vertically_stretchable = true -- same height as the main window
      titlebar(frame, root, { "gui-control-behavior." .. entry[2] })
      Circuit["build_" .. entry[1]](Layout.page(frame, player, content_height(player)), station)
    end
  end
  return { frame = root, left = left, right = right, header = header }
end

return Layout
