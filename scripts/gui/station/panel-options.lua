--- Reiter „Optionen“: Schalter, die keine Zahlen sind – Auftrags-/Depot-Ausgabe mit ihrem Platz, Station pausiert.
--- (Beim Stations-Kombinator ohne Reiter steht der Kasten über den Werten.)
local Fields = require("scripts.stations.fields")
local Unlocks = require("scripts.core.unlocks")
local Values = require("scripts.gui.station.panel-values")

local Options = {}

-- Einrückung der Auswahlpunkte: unter der Beschriftung des Schalters
local INDENT = 50

--- Auswahlpunkte eines Feldes, das zu einem Schalter gehört (Platz der Ausgabe).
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

--- `titled`: mit Überschrift (Fenster ohne Reiter).
function Options.build(parent, station, titled)
  local cfg, force = station.config, Unlocks.force_of(station)
  for _, group in ipairs(Fields.groups) do
    if group.options and group.visible(cfg) then
      if titled then parent.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.tab-options" } }) end
      local frame = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
      frame.style.padding = 6
      frame.style.horizontally_stretchable = true
      for _, toggle in ipairs(group.toggles) do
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

--- Auswahlpunkt übernehmen. Liefert true bei Änderung.
function Options.pick(cfg, key, value)
  local field = Fields.by_key[key]
  if not field or cfg[key] == value then return false end
  cfg[key] = Fields.clamp(field, value)
  return true
end

return Options
