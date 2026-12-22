--- Section "Storage" (only in storage mode): minimum and maximum stock per item, below it the checkbox
--- "Accept leftover cargo". Below the minimum the storage requests (up to the maximum), above the minimum it offers.
local Fields = require("scripts.stations.fields")
local Roles = require("scripts.stations.roles")
local Util = require("scripts.lib.util")
local Unlocks = require("scripts.core.unlocks")

local Section = {}

local function number_field(parent, value, action, slot, tooltip, width)
  local field = parent.add({
    -- not numeric: calculating like "10*s" (s = stack size of the item) is allowed
    type = "textfield", text = value and tostring(value) or "",
    lose_focus_on_confirm = true, clear_and_focus_on_right_click = true, tooltip = tooltip,
    tags = { utl_action = action, slot = slot },
  })
  field.style.width = width or 80
  return field
end

function Section.build(parent, station)
  local cfg = station.config
  if cfg.mode ~= "storage" then return nil end
  local st = cfg.storage
  parent.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.section-storage" },
    tooltip = { "utl-gui.section-storage-tooltip" } })
  local frame = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
  frame.style.padding = 6
  -- spacing only allowed on a flow, not on the frame
  local inner = frame.add({ type = "flow", direction = "vertical" })
  inner.style.vertical_spacing = 4

  -- the number of items per storage depends on research (8 … 20); from more than 8 on in two columns
  -- side by side so that the window does not get too long
  local slots = Unlocks.storage_slots(Unlocks.force_of(station))
  local pairs_per_row = slots > 8 and 2 or 1
  -- many items: at most 5 rows visible, the rest scrolls (otherwise the panel gets higher than the screen)
  local list = inner.add({ type = "scroll-pane", horizontal_scroll_policy = "never", style = "flib_naked_scroll_pane_no_padding" })
  list.style.maximal_height = 5 * 42 + 24
  local grid = list.add({ type = "table", column_count = 3 * pairs_per_row })
  grid.style.horizontal_spacing = pairs_per_row > 1 and 4 or 8
  grid.style.vertical_spacing = 2
  grid.style.left_margin = 2 -- otherwise the scroll area cuts off the heading
  grid.style.vertical_align = "center"
  for _ = 1, pairs_per_row do
    grid.add({ type = "label", caption = { "utl-gui.storage-good" } })
    grid.add({ type = "label", caption = { "utl-gui.storage-min" }, tooltip = { "utl-gui.storage-min-tooltip" } })
    grid.add({ type = "label", caption = { "utl-gui.storage-max" }, tooltip = { "utl-gui.storage-max-tooltip" } })
  end
  for slot = 1, slots do
    local limit = st.limits[slot] or {}
    grid.add({
      type = "choose-elem-button", style = "slot_button", elem_type = "signal", signal = limit.signal,
      elem_filters = { { filter = "type", type = "item" }, { filter = "type", type = "fluid" } },
      tooltip = { "utl-gui.storage-good-tooltip" }, tags = { utl_action = "storage_signal", slot = slot },
    })
    -- two columns: narrower fields, otherwise the right column sticks out of the panel
    local width = pairs_per_row > 1 and 56 or 80
    number_field(grid, limit.min, "storage_min", slot, { "", { "utl-gui.storage-min-tooltip" }, "\n", { "utl-gui.expression-tooltip" } }, width)
    number_field(grid, limit.max, "storage_max", slot, { "", { "utl-gui.storage-max-tooltip" }, "\n", { "utl-gui.expression-tooltip" } }, width)
  end
  inner.add({
    type = "checkbox", caption = { "utl-gui.storage-leftover" }, state = st.accept_leftover == true,
    tooltip = { "utl-gui.storage-leftover-tooltip" }, tags = { utl_action = "storage_leftover" },
  })
  return true
end

--- Item of a slot chosen or cleared (nil). For items Factorio leaves out `type` in the SignalID (nil = "item") –
--- do not read that as "no item" (otherwise chosen items are not taken over).
function Section.set_signal(cfg, slot, signal)
  local limits = cfg.storage.limits
  local kind = signal and signal.name and (signal.type or "item")
  if kind == "item" or kind == "fluid" then
    local limit = limits[slot] or { min = 0, max = 0 }
    limit.signal = { type = kind, name = signal.name, quality = signal.quality }
    limits[slot] = limit
  else
    limits[slot] = nil
  end
end

--- Minimum or maximum of a slot (text from the field). Returns true for a valid number.
function Section.set_number(cfg, action, slot, text)
  local limit = cfg.storage.limits[slot]
  if not limit then return false end
  local value = Util.parse_number(text, Util.variables(limit.signal and Util.signal_key(limit.signal)))
  if not value then return false end
  value = math.max(0, math.floor(value))
  if action == "storage_min" then limit.min = value else limit.max = value end
  return true
end

function Section.set_leftover(cfg, state)
  cfg.storage.accept_leftover = state
  Roles.derive(cfg)
end

return Section
