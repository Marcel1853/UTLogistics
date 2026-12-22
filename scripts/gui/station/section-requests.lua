--- Request slots with an amount editor:
--- click a slot → choose an item → enter the amount in stacks or pieces → ✓.
--- A right click on a slot clears it.
local Requests = require("scripts.stations.requests")
local Util = require("scripts.lib.util")
local Pipette = require("scripts.gui.common.pipette")
local flib_format = require("__flib__.format")

local Section = {}

local COLUMNS = 10
local FLUID_DEFAULT = 1000

local function count_caption(count)
  return count and flib_format.number(count, true) or ""
end

--- Mark a slot for the pipette (Q): only filled ones, they are locked and the game skips those.
local function mark_ware(button, request)
  local key = request and Util.signal_key(request.signal) or nil
  local tags = button.tags
  tags.utl_ware = key
  button.tags = tags
  local tooltip = { button.elem_type == "item-with-quality" and "utl-gui.request-slot-fuel-tooltip" or "utl-gui.request-slot-tooltip" }
  button.tooltip = key and { "", tooltip, "\n", Pipette.hint } or tooltip
end

--- `columns` = slots per row (default 10).
function Section.build(parent, station, columns)
  local cfg = station.config
  local refs = { slots = {} }

  -- amount editor: stacks | pieces | ✓ | ✗ (active as soon as a slot is selected)
  local editor = parent.add({ type = "flow", style = "flib_indicator_flow" })
  editor.style.top_margin = 4
  editor.visible = false
  refs.editor = editor
  editor.add({ type = "empty-widget", style = "flib_horizontal_pusher" })
  editor.add({ type = "label", caption = { "utl-gui.label-stacks" } })
  refs.stacks = editor.add({
    type = "textfield", style = "utl_entry_text", -- not numeric: calculating like "2*4" is allowed
    lose_focus_on_confirm = true, clear_and_focus_on_right_click = true, tooltip = { "utl-gui.expression-tooltip" },
    tags = { utl_action = "req_stacks" },
  })
  editor.add({ type = "label", caption = { "utl-gui.label-items" } })
  refs.items = editor.add({
    type = "textfield", style = "utl_entry_text",
    lose_focus_on_confirm = true, clear_and_focus_on_right_click = true, tooltip = { "utl-gui.expression-tooltip" },
    tags = { utl_action = "req_items" },
  })
  refs.confirm = editor.add({
    type = "sprite-button", style = "utl_confirm_button", sprite = "utility/check_mark",
    tooltip = { "utl-gui.confirm-tooltip" }, mouse_button_filter = { "left" },
    tags = { utl_action = "req_confirm" },
  })
  refs.cancel = editor.add({
    type = "sprite-button", style = "utl_cancel_button", sprite = "utility/reset",
    tooltip = { "utl-gui.cancel-tooltip" }, mouse_button_filter = { "left" },
    tags = { utl_action = "req_cancel" },
  })

  parent.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.requests" },
    tooltip = { "utl-gui.requests-tooltip" } })
  local frame = parent.add({ type = "frame", style = "slot_button_deep_frame", direction = "vertical" })
  frame.style.width = (columns or COLUMNS) * 40
  local grid = frame.add({ type = "table", style = "slot_table", column_count = columns or COLUMNS })
  -- fuel station ("Request fuel"): only items with a fuel value can be chosen
  local fuel_only = cfg.mode == "fuel"
  for slot = 1, Requests.slot_count do
    local request = cfg.requests[slot]
    local button = grid.add({
      type = "choose-elem-button",
      style = "flib_slot_button_default",
      elem_type = fuel_only and "item-with-quality" or "signal",
      signal = not fuel_only and request and request.signal or nil,
      elem_filters = fuel_only and Util.locomotive_fuel_filters() or nil,
      tags = { utl_action = "req_slot", slot = slot },
    })
    if fuel_only and request and request.signal and request.signal.type ~= "fluid" then
      button.elem_value = { name = request.signal.name, quality = request.signal.quality or "normal" }
    end
    button.locked = request ~= nil -- filled slots: a click selects for editing instead of opening the item selection
    mark_ware(button, request)
    button.add({ type = "label", style = "utl_slot_count", ignored_by_interaction = true,
      caption = count_caption(request and request.count) })
    refs.slots[slot] = button
  end
  return refs
end

--- Open the editor for a slot (or close it with nil).
function Section.select(refs, cfg, slot)
  refs.edit_slot = slot
  local request = slot and cfg.requests[slot]
  refs.editor.visible = request ~= nil
  if not request then
    refs.stacks.text, refs.items.text = "", ""
    return
  end
  local key = Util.signal_key(request.signal)
  local size = key and Util.stack_size(key)
  refs.items.text = tostring(request.count)
  refs.stacks.text = size and tostring(math.floor(request.count / size * 10 + 0.5) / 10) or ""
  refs.stacks.enabled = size ~= nil
  refs.items.focus()
  refs.items.select_all()
end

--- Convert stacks ↔ pieces into each other while typing (also expressions).
function Section.sync(refs, cfg, from)
  local request = refs.edit_slot and cfg.requests[refs.edit_slot]
  local key = request and Util.signal_key(request.signal)
  local size = key and Util.stack_size(key)
  if not size then return end
  if from == "req_stacks" then
    local stacks = Util.parse_number(refs.stacks.text, Util.variables(key))
    if stacks then refs.items.text = tostring(math.floor(stacks * size + 0.5)) end
  else
    local items = Util.parse_number(refs.items.text, Util.variables(key))
    if items then refs.stacks.text = tostring(math.floor(items / size * 10 + 0.5) / 10) end
  end
end

--- New item chosen in a slot or slot cleared.
function Section.on_elem_changed(refs, cfg, slot, signal)
  -- fuel station: selection "item with quality" ({ name, quality }) → signal
  if type(signal) == "table" and signal.type == nil and signal.name and prototypes.item[signal.name] then
    signal = { type = "item", name = signal.name, quality = signal.quality }
  end
  if not signal or signal.type == "virtual" then
    Requests.set(cfg, slot, nil)
    Section.refresh_slot(refs, cfg, slot)
    Section.select(refs, cfg, nil)
    return
  end
  local key = Util.signal_key(signal)
  local count = key and (Util.stack_size(key) or FLUID_DEFAULT) or FLUID_DEFAULT
  Requests.set(cfg, slot, signal, count)
  Section.refresh_slot(refs, cfg, slot)
  Section.select(refs, cfg, slot)
end

--- Take over the amount from the editor. 0 or empty = clear the slot.
function Section.confirm(refs, cfg)
  local slot = refs.edit_slot
  local request = slot and cfg.requests[slot]
  if not request then return false end
  local count = math.floor(Util.parse_number(refs.items.text, Util.variables(Util.signal_key(request.signal))) or 0)
  if count > 0 then
    Requests.set(cfg, slot, request.signal, count)
  else
    Requests.set(cfg, slot, nil)
  end
  Section.refresh_slot(refs, cfg, slot)
  Section.select(refs, cfg, nil)
  return true
end

function Section.clear(refs, cfg, slot)
  Requests.set(cfg, slot, nil)
  Section.refresh_slot(refs, cfg, slot)
  if refs.edit_slot == slot then Section.select(refs, cfg, nil) end
end

function Section.refresh_slot(refs, cfg, slot)
  local button = refs.slots[slot]
  local request = cfg.requests[slot]
  button.locked = false
  local signal = request and request.signal
  if signal and button.elem_type == "item-with-quality" then
    button.elem_value = { name = signal.name, quality = signal.quality or "normal" } -- fuel station
  else
    button.elem_value = signal or nil
  end
  button.locked = request ~= nil
  mark_ware(button, request)
  button.children[1].caption = count_caption(request and request.count)
end

return Section
