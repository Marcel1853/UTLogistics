--- "Options" tab: switches that are not numbers – job/depot output with its position, station paused.
local Fields = require("scripts.stations.fields")
local Unlocks = require("scripts.core.unlocks")
local Values = require("scripts.gui.station.panel-values")

local Options = {}

-- indentation of the radio buttons: below the label of the switch
local INDENT = 50

--- Radio buttons of a field that belongs to a switch (position of the output).
local function add_choices(parent, station, field)
  local flow = parent.add({ type = "flow", direction = "vertical" })
  flow.style.left_padding = INDENT
  flow.style.bottom_padding = 6
  local tooltip = { "utl-gui.value-" .. field.key .. "-tooltip" }
  flow.add({ type = "label", caption = { "utl-gui.value-" .. field.key }, tooltip = tooltip })
  for value = field.min, field.max do
    flow.add({ type = "radiobutton", state = station.config[field.key] == value, tooltip = tooltip,
      caption = { "utl-gui.value-" .. field.key .. "-" .. value }, tags = { utl_action = "value_pick", key = field.key, value = value } })
  end
  if station.output_blocked then
    local hint = flow.add({ type = "label", caption = { "utl-gui.output-blocked" } })
    hint.style.single_line = false
    hint.style.maximal_width = 320
    hint.style.font_color = { 1, 0.8, 0.3 }
  end
end

function Options.build(parent, station)
  local cfg, force = station.config, Unlocks.force_of(station)
  for _, group in ipairs(Fields.groups) do
    if group.options and group.visible(cfg) then
      local frame = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
      frame.style.padding = 6
      frame.style.horizontally_stretchable = true
      for _, toggle in ipairs(group.toggles) do
        -- e.g. "Unloading as positive numbers": only with the job output on, not at a depot
        local shown = not (toggle.needs and not cfg[toggle.needs]) and not (toggle.no_depot and cfg.roles.depot)
        if shown then
          local grid = frame.add({ type = "table", column_count = 4 })
          grid.style.cell_padding = 2
          Values.add_toggle(grid, cfg, toggle, force)
          local locked = toggle.research and not Unlocks.loading(force)
          for _, field in ipairs(group.fields) do
            if field.below == toggle.key and cfg[toggle.key] and not locked then add_choices(frame, station, field) end
          end
        end
      end
    end
  end
end

--- Take over a radio button. Returns true on a change.
function Options.pick(cfg, key, value)
  local field = Fields.by_key[key]
  if not field or cfg[key] == value then return false end
  cfg[key] = Fields.clamp(field, value)
  return true
end

return Options
