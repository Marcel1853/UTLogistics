--- Circuit connection of the UTL train stop: replaces that part of Factorio's window. Input and output each with the wire
--- colours (R/G) and the same switches as in Factorio. Everything is stored in the control behavior of the train stop, so
--- blueprints and copied settings carry it as usual. The texts come from Factorio.
local Util = require("scripts.lib.util")

local Circuit = {}

local W = defines.wire_connector_id
local COMPARATORS = { ">", "<", "=", "≥", "≤", "≠" }
local WIDTH = 320
local MODES = "gui-control-behavior-modes."
local GUIS = "gui-control-behavior-modes-guis."

-- switches: `signal` = signal that belongs to it, `example` = UTL adds an example to the tooltip of Factorio
local INPUT = {
  { key = "send_to_train", caption = "send-to-train", example = true },
  { key = "set_trains_limit", caption = "set-trains-limit", signal = "trains_limit_signal", label = "trains-limit" },
  { key = "set_priority", caption = "set-priority", signal = "priority_signal", label = "priority" },
}
local OUTPUT = {
  { key = "read_from_train", caption = "read-train-contents", example = true },
  { key = "read_stopped_train", caption = "read-stopped-train", signal = "stopped_train_signal", label = "train-id" },
  { key = "read_trains_count", caption = "read-trains-count", signal = "trains_count_signal", label = "trains-count" },
}
-- what the window may change: switches and signals by name (tags come from the elements)
local SWITCHES = { circuit_enable_disable = true, connect_to_logistic_network = true }
local SIGNALS = {}
for _, list in ipairs({ INPUT, OUTPUT }) do
  for _, mode in ipairs(list) do
    SWITCHES[mode.key] = true
    if mode.signal then SIGNALS[mode.signal] = true end
  end
end
local CONDITIONS = { circuit_condition = true, logistic_condition = true }
local SIDES = { input_networks = true, output_networks = true }

--- Section as in Factorio: dark header, content below. `help` = what the section is for. Returns the content.
local function section(parent, caption, help)
  local frame = parent.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
  frame.style.width = WIDTH
  local bar = frame.add({ type = "frame", style = "subheader_frame" })
  bar.style.horizontally_stretchable = true
  bar.add({ type = "label", style = "subheader_caption_label", caption = caption })
  bar.add({ type = "empty-widget" }).style.horizontally_stretchable = true
  local content = frame.add({ type = "flow", direction = "vertical" })
  content.style.padding = 12
  content.style.top_padding = 8
  if help then
    local label = content.add({ type = "label", caption = help })
    label.style.single_line = false
    label.style.maximal_width = WIDTH - 24
    label.style.bottom_margin = 4
  end
  return content
end

local WIRES = { { "red", "R", "1,0.35,0.3" }, { "green", "G", "0.35,0.9,0.35" } }

--- "R  Red wire: counts as stock" – says what the wire does right now, so it changes with the checkbox.
local function wire_caption(wire, side, on)
  return { "", "[color=" .. wire[3] .. "]" .. wire[2] .. "  ", { "utl-gui.circuit-" .. wire[1] }, "[/color]: ",
    { "utl-gui.circuit-" .. side .. (on and "-on" or "-off") } }
end

--- Wire colours as labelled rows at the top of a section. Factorio hides them as a small "R G" in the header.
local function colours(content, behavior, side)
  local networks = behavior[side]
  if not networks then return end
  for _, wire in ipairs(WIRES) do
    local on = networks[wire[1]] ~= false
    content.add({ type = "checkbox", state = on, caption = wire_caption(wire, side, on),
      tooltip = { "utl-gui.circuit-" .. side, { "item-name." .. wire[1] .. "-wire" } },
      tags = { utl_action = "circuit_colour", side = side, color = wire[1] } })
  end
  if side == "input_networks" then content.add({ type = "line" }) end -- the output switches start with a line themselves
end

--- One row per switch, its signal on the right in the same row (Factorio needs a second row for it).
local function switches(frame, behavior, list)
  for _, mode in ipairs(list) do
    if #frame.children > 0 then frame.add({ type = "line" }) end
    local tooltip = { MODES .. mode.caption .. "-description" }
    if mode.example then tooltip = { "", tooltip, "\n\n", { "utl-gui.circuit-" .. mode.key } } end
    local row = frame.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.add({ type = "checkbox", style = "caption_checkbox", state = behavior[mode.key],
      caption = { "", { MODES .. mode.caption }, " [img=info]" }, tooltip = tooltip,
      tags = { utl_action = "circuit_switch", key = mode.key } })
    if mode.signal then
      row.add({ type = "empty-widget" }).style.horizontally_stretchable = true
      local button = row.add({ type = "choose-elem-button", style = "slot_button_in_shallow_frame", elem_type = "signal",
        tooltip = { "", { GUIS .. mode.label }, "\n", { GUIS .. mode.label .. "-description" } },
        tags = { utl_action = "circuit_signal", key = mode.signal } })
      button.elem_value = behavior[mode.signal]
      button.enabled = behavior[mode.key]
    end
  end
end

--- Condition: signal, comparison, signal or number.
local function condition(frame, behavior, key, enabled)
  local value = behavior[key] or {}
  local row = frame.add({ type = "flow", direction = "horizontal" })
  row.style.vertical_align = "center"
  local function pick(part)
    local button = row.add({ type = "choose-elem-button", style = "slot_button_in_shallow_frame", elem_type = "signal",
      tags = { utl_action = "circuit_condition_signal", key = key, part = part } })
    button.elem_value = value[part]
    button.enabled = enabled
  end
  pick("first_signal")
  local index = 2
  for i, comparator in ipairs(COMPARATORS) do
    if comparator == value.comparator then index = i end
  end
  local compare = row.add({ type = "drop-down", items = COMPARATORS, selected_index = index, enabled = enabled,
    tags = { utl_action = "circuit_comparator", key = key } })
  compare.style.width = 60
  pick("second_signal")
  -- a signal on the right takes the place of the number
  row.add({ type = "textfield", style = "utl_entry_text", text = tostring(value.constant or 0), lose_focus_on_confirm = true,
    enabled = enabled and not value.second_signal, tags = { utl_action = "circuit_constant", key = key } })
end

local function enable_if(frame, behavior)
  frame.add({ type = "checkbox", style = "caption_checkbox", state = behavior.circuit_enable_disable, caption = { MODES .. "enable-if" },
    tooltip = { MODES .. "enable-if-train-stop-description" }, tags = { utl_action = "circuit_switch", key = "circuit_enable_disable" } })
  condition(frame, behavior, "circuit_condition", behavior.circuit_enable_disable)
end

--- Networks the train stop is connected to, as in Factorio.
local function connection(parent, stop)
  local row = parent.add({ type = "flow", direction = "horizontal" })
  local red, green = stop.get_circuit_network(W.circuit_red), stop.get_circuit_network(W.circuit_green)
  if not (red or green) then
    row.add({ type = "label", caption = { "gui-control-behavior.not-connected" } })
    return
  end
  row.add({ type = "label", caption = { "gui-control-behavior.connected-to-network" } })
  if red then row.add({ type = "label", caption = { "gui-control-behavior.red-network-id", red.network_id } }) end
  if green then row.add({ type = "label", caption = { "gui-control-behavior.green-network-id", green.network_id } }) end
end

local function column_of(parent)
  local column = parent.add({ type = "flow", direction = "vertical" })
  column.style.vertical_spacing = 8
  return column
end

--- Content of the window "Circuit connection".
function Circuit.build_circuit(parent, station)
  local stop = station.stop
  local behavior = stop.get_or_create_control_behavior() --[[@as LuaTrainStopControlBehavior]]
  local column = column_of(parent)
  local frame = section(column, { "gui-arithmetic.input" }, { "utl-gui.circuit-input-help" })
  colours(frame, behavior, "input_networks")
  enable_if(frame, behavior)
  switches(frame, behavior, INPUT)
  frame = section(column, { "gui-arithmetic.output" }, { "utl-gui.circuit-output-help" })
  colours(frame, behavior, "output_networks")
  switches(frame, behavior, OUTPUT)
  connection(column, stop)
end

--- Content of the window "Logistic connection".
function Circuit.build_logistic(parent, station)
  local behavior = station.stop.get_or_create_control_behavior() --[[@as LuaTrainStopControlBehavior]]
  local frame = section(column_of(parent), { "gui-control-behavior.logistic-network" })
  frame.add({ type = "checkbox", style = "caption_checkbox", state = behavior.connect_to_logistic_network,
    caption = { MODES .. "enable-if" }, tags = { utl_action = "circuit_switch", key = "connect_to_logistic_network" } })
  condition(frame, behavior, "logistic_condition", behavior.connect_to_logistic_network)
end

-- ── Changes (stop, tags of the element, new value) ────────────────────────────────────────────

local function behavior_of(stop)
  return stop.get_or_create_control_behavior() --[[@as LuaTrainStopControlBehavior]]
end

function Circuit.set_colour(stop, side, color, state)
  if not SIDES[side] then return end
  local behavior = behavior_of(stop)
  local networks = behavior[side]
  behavior[side] = { red = networks.red ~= false, green = networks.green ~= false, [color] = state }
end

function Circuit.set_switch(stop, key, state)
  if SWITCHES[key] then behavior_of(stop)[key] = state end
end

function Circuit.set_signal(stop, key, signal)
  if SIGNALS[key] then behavior_of(stop)[key] = signal end
end

--- Change one part of a condition: first_signal, second_signal, comparator, constant.
function Circuit.set_condition(stop, key, part, value)
  if not CONDITIONS[key] then return end
  local behavior = behavior_of(stop)
  local old = behavior[key] or {}
  local new = { first_signal = old.first_signal, second_signal = old.second_signal, comparator = old.comparator, constant = old.constant }
  new[part] = value
  if part == "second_signal" and value == nil then new.constant = new.constant or 0 end
  behavior[key] = new
end

function Circuit.set_comparator(stop, key, index)
  Circuit.set_condition(stop, key, "comparator", COMPARATORS[index])
end

--- Returns false if the text is not a number (yet).
function Circuit.set_constant(stop, key, text)
  local value = text == "" and 0 or Util.parse_number(text)
  if not value then return false end
  Circuit.set_condition(stop, key, "constant", math.floor(value))
  return true
end

return Circuit
