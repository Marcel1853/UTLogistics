--- Rechter Kasten (wie LTN Combinator): Abschnitte „Allgemein“, „Anbieter“, „Abnehmer“,
--- „Depot“. Jede Zeile: Reset-Knopf | Symbol | Beschriftung | … | Zahlenfeld.
local Fields = require("scripts.stations.fields")
local Util = require("scripts.lib.util")
local Unlocks = require("scripts.core.unlocks")
local Roles = require("scripts.stations.roles")

local Values = {}

local function add_row(grid, cfg, field)
  local value = cfg[field.key]
  local is_default = value == Fields.default(field)
  local tooltip = { "utl-gui.value-" .. field.key .. "-tooltip" }

  grid.add({
    type = "sprite-button",
    style = "utl_reset_button",
    sprite = "utility/reset",
    tooltip = { "utl-gui.reset-tooltip" },
    enabled = not is_default,
    mouse_button_filter = { "left" },
    tags = { utl_action = "reset", key = field.key },
  })
  grid.add({ type = "sprite", style = "utl_entry_sprite", sprite = "virtual-signal/" .. field.signal, tooltip = tooltip })
  grid.add({ type = "label", style = "utl_entry_label", caption = { "utl-gui.value-" .. field.key }, tooltip = tooltip })
  grid.add({
    type = "textfield",
    style = "utl_entry_text",
    text = tostring(value),
    -- nicht numeric: Rechenausdrücke wie „4000*2“ erlaubt (Util.parse_number)
    lose_focus_on_confirm = true,
    clear_and_focus_on_right_click = true,
    tooltip = tooltip,
    tags = { utl_action = "value", key = field.key },
  })
end

--- Schalterzeile (ja/nein) im selben Raster wie die Zahlen.
function Values.add_toggle(grid, cfg, toggle, force)
  local locked = toggle.research and not Unlocks.loading(force)
  local variant = cfg.roles.depot and toggle.depot or nil -- z. B. „Depot-Ausgabe“ statt „Auftrags-Ausgabe“
  local label = variant and variant.label or toggle.key
  local tooltip = locked and { "utl-gui.research-needed", { "technology-name." .. toggle.research } }
    or { "utl-gui.value-" .. label .. "-tooltip" }
  grid.add({ type = "empty-widget" })
  grid.add({ type = "sprite", style = "utl_entry_sprite", sprite = "virtual-signal/" .. (variant and variant.signal or toggle.signal),
    tooltip = tooltip })
  grid.add({ type = "label", style = "utl_entry_label", caption = { "utl-gui.value-" .. label }, tooltip = tooltip })
  grid.add({
    type = "checkbox",
    state = cfg[toggle.key] == true and not locked,
    enabled = not locked,
    tooltip = tooltip,
    tags = { utl_action = "toggle", key = toggle.key },
  })
end

--- Abschnitte aufbauen: „Allgemein“ und „Anbieter“ in `left`, alle anderen in `right` (darf derselbe Kasten sein).
function Values.build(left, right, station)
  local cfg = station.config
  for _, group in ipairs(Fields.groups) do
    if not group.options and group.visible(cfg) then
      local parent = (group.name == "common" or group.name == "provider") and left or right
      local flow = parent.add({ type = "flow", direction = "vertical" })
      flow.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.section-" .. group.name } })
      local frame = flow.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
      frame.style.padding = 6
      local grid = frame.add({ type = "table", column_count = 4 })
      grid.style.cell_padding = 2
      grid.style.column_alignments[1] = "center"
      for _, field in ipairs(group.fields) do add_row(grid, cfg, field) end
      for _, toggle in ipairs(group.toggles or {}) do Values.add_toggle(grid, cfg, toggle, Unlocks.force_of(station)) end
    end
  end
end

--- Neuen Wert übernehmen. Liefert true bei Änderung.
function Values.apply(cfg, key, text)
  local field = Fields.by_key[key]
  local value = field and Util.parse_number(text)
  if not value then return false end
  cfg[key] = Fields.clamp(field, value)
  return true
end

function Values.reset(cfg, key)
  local field = Fields.by_key[key]
  if not field then return false end
  cfg[key] = Fields.default(field)
  return true
end

--- Schalter umlegen. Liefert true bei Änderung.
function Values.toggle(cfg, key, state)
  if not Fields.toggles[key] then return false end
  cfg[key] = state
  Roles.derive(cfg) -- z. B. „Treibstoff anfordern“ macht die Tankstelle zum Abnehmer
  return true
end

return Values
