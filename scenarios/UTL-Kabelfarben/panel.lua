--- Scenario "UTL-Kabelfarben": window with one button per setting and the measured values next to it, plus a line
--- that shows the current state (also for colours the player sets at the train stop).
local Panel = {}

local NAME = "utl_farben_panel"
local TAG = "utl_farben"

local function wrapped(parent, name, caption)
  local label = parent.add({ type = "label", name = name, caption = caption })
  label.style.single_line = false
  label.style.maximal_width = 440
  return label
end

--- Value in green if it is as expected, otherwise red with the expected one behind it.
local function value(measured, expected)
  if measured == expected then return "[color=green]" .. measured .. "[/color]" end
  return "[color=red]" .. measured .. " ≠ " .. expected .. "[/color]"
end
Panel.value = value

local function colours(networks)
  if networks.red and networks.green then return { "utl-farben.both" } end
  return { networks.red and "utl-farben.red" or networks.green and "utl-farben.green" or "utl-farben.none" }
end

--- Create the window (an existing one is replaced). `rows` = keys of the settings.
function Panel.create(player, rows)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical", caption = { "utl-farben.title" } })
  frame.location = { 20, 120 }
  local box = frame.add({ type = "frame", name = "box", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  local inner = box.add({ type = "flow", name = "inner", direction = "vertical" })
  inner.style.vertical_spacing = 8
  wrapped(inner, "intro", { "utl-farben.intro" })
  local grid = inner.add({ type = "table", name = "grid", column_count = 3 })
  grid.style.horizontal_spacing = 16
  for _, key in ipairs({ "setting", "offers", "requests" }) do
    grid.add({ type = "label", caption = { "utl-farben.column-" .. key } }).style.font = "default-bold"
  end
  for i, key in ipairs(rows) do
    grid.add({ type = "button", caption = { "utl-farben.row-" .. key }, tags = { [TAG] = i } }).style.minimal_width = 270
    grid.add({ type = "label", name = "offers" .. i, caption = "–" })
    grid.add({ type = "label", name = "requests" .. i, caption = "–" })
  end
  wrapped(inner, "now")
  inner.add({ type = "button", caption = { "utl-farben.replay" }, tags = { [TAG] = "replay" } })
  wrapped(inner, "try", { "utl-farben.try" })
end

local function inner_of(player)
  local frame = player.gui.screen[NAME]
  return frame and frame.valid and frame.box.inner or nil
end

--- Enter measured values in row `i`.
function Panel.result(i, m)
  for _, player in pairs(game.connected_players) do
    local inner = inner_of(player)
    if inner then
      inner.grid["offers" .. i].caption = value(m.offers, m.offers_expected)
      inner.grid["requests" .. i].caption = value(m.requests, m.requests_expected)
    end
  end
end

--- Refresh the line "Now".
function Panel.now(reads, sends, m)
  for _, player in pairs(game.connected_players) do
    local inner = inner_of(player)
    if inner then
      inner.now.caption = { "utl-farben.now", colours(reads), colours(sends), value(m.offers, m.offers_expected),
        value(m.requests, m.requests_expected) }
    end
  end
end

--- Evaluate a click: number of the setting, "replay" or nil.
function Panel.on_click(event)
  local element = event.element
  return element and element.valid and element.tags[TAG] or nil
end

return Panel
