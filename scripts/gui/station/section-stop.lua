--- Train stop part of the UTL train stop window, in the look of Factorio's window: header with name (pencil = rename) and
--- colour, below the preview train limit and priority. The texts come from Factorio.
local Util = require("scripts.lib.util")

local StopSection = {}

local NO_LIMIT = 4294967295 -- trains_limit with the train limit switched off (highest uint32)
local PRIORITY_MAX = 255
local SLIDER_MAX = { stop_limit = 8, stop_priority = 100 } -- as in Factorio; the number field goes further
local CHANNELS = { { "r", "red_slider" }, { "g", "green_slider" }, { "b", "blue_slider" } }
local PRESETS = {
  { 1, 0, 0 }, { 1, 0.45, 0 }, { 1, 0.85, 0 }, { 0.35, 0.85, 0.1 }, { 0, 0.55, 0.2 }, { 0.1, 0.85, 0.85 },
  { 0.1, 0.5, 1 }, { 0.1, 0.1, 0.8 }, { 0.55, 0.2, 0.9 }, { 1, 0.35, 0.7 }, { 1, 1, 1 }, { 0.15, 0.15, 0.15 },
}

--- Colour of the train stop as a new table; as long as nobody has chosen one, the colour of the prototype.
local function color_of(stop)
  local color = stop.color or stop.prototype.color or { r = 1, g = 0, b = 0 }
  return { r = color.r, g = color.g, b = color.b, a = 1 }
end

local function swatch(parent, color, tooltip, tags)
  local button = parent.add({ type = "button", style = "utl_color_button", tooltip = tooltip, tags = tags })
  local fill = button.add({ type = "progressbar", style = "utl_color_swatch", value = 1, ignored_by_interaction = true })
  fill.style.color = color
  return fill
end

local function to_byte(value) return math.floor(value * 255 + 0.5) end

--- Colour selection below the header: ready-made colours, then one slider per colour channel.
local function color_panel(parent, color)
  local panel = parent.add({ type = "frame", style = "deep_frame_in_shallow_frame", direction = "vertical", visible = false })
  panel.style.padding = 12
  panel.style.horizontally_stretchable = true
  local presets = panel.add({ type = "table", column_count = #PRESETS })
  presets.style.horizontal_spacing = 4
  presets.style.bottom_margin = 8
  for i, preset in ipairs(PRESETS) do
    swatch(presets, preset, { "gui-train.color" }, { utl_action = "stop_color_preset", index = i })
  end
  local channels = {}
  local grid = panel.add({ type = "table", column_count = 2 })
  grid.style.horizontal_spacing = 12
  for _, channel in ipairs(CHANNELS) do
    local key = channel[1]
    local slider = grid.add({ type = "slider", style = channel[2], maximum_value = 255, value = to_byte(color[key]),
      tags = { utl_action = "stop_color_value", channel = key } })
    slider.style.width = 330
    local text = grid.add({ type = "textfield", style = "short_slider_value_textfield", text = tostring(to_byte(color[key])),
      numeric = true, lose_focus_on_confirm = true, tags = { utl_action = "stop_color_text", channel = key } })
    channels[key] = { slider = slider, text = text }
  end
  return panel, channels
end

--- Header of the left side, as in Factorio: name with pencil, map, colour. Returns the elements for the events.
function StopSection.build_header(parent, stop)
  local color = color_of(stop)
  local bar = parent.add({ type = "frame", style = "subheader_frame" })
  bar.style.horizontally_stretchable = true

  local view = bar.add({ type = "flow", direction = "horizontal" })
  view.style.vertical_align = "center"
  view.add({ type = "label", style = "train_stop_subheader", caption = stop.backer_name })
  view.add({ type = "sprite-button", style = "mini_button_aligned_to_text_vertically_when_centered", sprite = "utility/rename_icon",
    tooltip = { "gui-train-stop.rename-stop" }, tags = { utl_action = "stop_name_edit" } })

  local edit = bar.add({ type = "flow", direction = "horizontal", visible = false })
  edit.style.vertical_align = "center"
  local name = edit.add({ type = "textfield", text = stop.backer_name, icon_selector = true, tags = { utl_action = "stop_name" } })
  name.style.width = 300
  edit.add({ type = "sprite-button", style = "item_and_count_select_confirm", sprite = "utility/check_mark",
    tooltip = { "gui.confirm-instruction" }, tags = { utl_action = "stop_name_ok" } })

  bar.add({ type = "empty-widget" }).style.horizontally_stretchable = true
  bar.add({ type = "sprite-button", style = "tool_button", sprite = "utility/map", tooltip = { "gui-train.open-in-map" },
    tags = { utl_action = "stop_map" } })
  local fill = swatch(bar, color, { "gui-train.color" }, { utl_action = "stop_color" })
  local panel, channels = color_panel(parent, color)
  return { view = view, edit = edit, name = name, swatch = fill, panel = panel, channels = channels }
end

--- Show or hide the text field for the name.
function StopSection.edit_name(refs, on)
  refs.view.visible, refs.edit.visible = not on, on
  if on then
    refs.name.focus()
    refs.name.select_all()
  end
end

-- slider and number field side by side; they are found by name when one of them changes
local function slider_row(grid, action, value, enabled)
  local row = grid.add({ type = "flow", direction = "horizontal" })
  row.style.vertical_align = "center"
  local slider = row.add({ type = "slider", name = "value_slider", style = "notched_slider", maximum_value = SLIDER_MAX[action],
    value = math.min(value, SLIDER_MAX[action]), value_step = action == "stop_priority" and 10 or 1, tags = { utl_action = action } })
  slider.style.width = 128 -- leaves room for a scrollbar next to it
  slider.enabled = enabled
  row.add({ type = "textfield", name = "value_text", style = "short_slider_value_textfield", text = tostring(value), enabled = enabled,
    lose_focus_on_confirm = true, clear_and_focus_on_right_click = true, tags = { utl_action = action } }).style.width = 48
end

--- Train limit and priority. A value that comes from the circuit network cannot be changed by hand.
function StopSection.build_limits(parent, station)
  local stop = station.stop
  local behavior = stop.get_control_behavior()
  local grid = parent.add({ type = "table", column_count = 2 })
  grid.style.horizontal_spacing = 8
  local limited = stop.trains_limit < NO_LIMIT
  local by_hand = not (behavior and behavior.set_trains_limit)
  local check = grid.add({ type = "checkbox", state = limited, enabled = by_hand, caption = { "gui-train-stop.enable-trains-limit" },
    tooltip = { "gui-control-behavior-modes-guis.trains-limit-description" }, tags = { utl_action = "stop_limit_on" } })
  check.style.width = 198
  slider_row(grid, "stop_limit", limited and stop.trains_limit or 0, limited and by_hand)
  grid.add({ type = "label", caption = { "", { "gui-train-stop.train-stop-priority" }, " [img=info]" },
    tooltip = { "gui-train-stop.train-stop-priority-tooltip" } })
  slider_row(grid, "stop_priority", stop.train_stop_priority, not (behavior and behavior.set_priority))
end

-- ── Changes ───────────────────────────────────────────────────────────────────────────────────

local function apply_color(refs, stop, color)
  stop.color = color
  refs.swatch.style.color = color
end

--- One channel (0–255); `from` = element that changed, the other one follows.
function StopSection.set_channel(refs, stop, channel, value, from)
  value = math.max(0, math.min(255, math.floor(value)))
  local color = color_of(stop)
  color[channel] = value / 255
  apply_color(refs, stop, color)
  local row = refs.channels[channel]
  if from ~= "slider" then row.slider.slider_value = value end
  if from ~= "text" then row.text.text = tostring(value) end
end

function StopSection.set_preset(refs, stop, index)
  local preset = PRESETS[index]
  for i, channel in ipairs(CHANNELS) do StopSection.set_channel(refs, stop, channel[1], to_byte(preset[i])) end
end

function StopSection.set_limit_on(stop, on)
  stop.trains_limit = on and 1 or nil
end

local function set_number(stop, action, value)
  if action == "stop_limit" then
    if stop.trains_limit < NO_LIMIT then stop.trains_limit = value end
  else
    stop.train_stop_priority = math.min(value, PRIORITY_MAX)
  end
end

--- Slider moved: the number field follows.
function StopSection.slide(stop, action, slider)
  local value = math.floor(slider.slider_value + 0.5)
  set_number(stop, action, value)
  slider.parent.value_text.text = tostring(value)
end

--- Number typed: the slider follows. An invalid text changes nothing.
function StopSection.type(stop, action, field)
  local value = Util.parse_integer(field.text, nil)
  if not value then return end
  set_number(stop, action, value)
  field.parent.value_slider.slider_value = math.min(value, SLIDER_MAX[action])
end

return StopSection
