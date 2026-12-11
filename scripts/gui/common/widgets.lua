--- Gemeinsame GUI-Bausteine: Slot-Raster mit Waren (wie LTN Manager) und Zeitangaben.
local Util = require("scripts.lib.util")
local Pipette = require("scripts.gui.common.pipette")
local flib_format = require("__flib__.format")

local Widgets = {}

--- Farben der Slots: Angebot, Bedarf, kommt per Zug, für Züge reserviert, Zugladung.
Widgets.colors = {
  provide = "flib_slot_button_green",
  request = "flib_slot_button_red",
  incoming = "flib_slot_button_blue",
  outgoing = "flib_slot_button_yellow",
  cargo = "flib_slot_button_default",
}

--- Name einer Ware (mit Qualität) für Tooltips.
function Widgets.ware_name(key)
  local kind, name, quality = Util.split_key(key)
  local proto = (kind == "fluid" and prototypes.fluid or prototypes.item)[name]
  local quality_part = quality ~= "normal" and { "", " (", { "quality-name." .. quality }, ")" } or ""
  return { "", proto and proto.localised_name or name, quality_part }
end

--- Rahmen mit Slot-Tabelle. `rows` = Mindesthöhe in Zeilen (leere Kästen wie bei LTN Manager).
function Widgets.slot_grid(parent, columns, rows)
  local frame = parent.add({ type = "frame", style = "slot_button_deep_frame" })
  frame.style.width = columns * 40
  frame.style.minimal_height = (rows or 1) * 40
  return frame.add({ type = "table", style = "slot_table", column_count = columns })
end

--- Ein Waren-Slot. `tooltip` = zusätzliche Zeile unter dem Namen; `tags` optional (klickbar). Q nimmt die
--- Ware in die Hand (Tag `utl_ware`, gui/common/pipette.lua).
function Widgets.add_slot(grid, key, count, color, tooltip, tags)
  local kind, name, quality = Util.split_key(key)
  local sprite = kind .. "/" .. name
  if not helpers.is_valid_sprite_path(sprite) then return nil end
  local full_tooltip = tooltip and { "", Widgets.ware_name(key), "\n", tooltip } or Widgets.ware_name(key)
  -- im Manager: Klick setzt den Waren-Filter (Wunsch 06.12.: „Ware anklicken = filtern“)
  if tags and tags.utl_mgr == "ware_pick" then full_tooltip = { "", full_tooltip, "\n", { "utl-manager.pick-ware" } } end
  tags = tags or {}
  tags.utl_ware = key
  local button = grid.add({
    type = "sprite-button",
    style = Widgets.colors[color] or color,
    sprite = sprite,
    number = count,
    tooltip = { "", full_tooltip, "\n", Pipette.hint },
    tags = tags,
  })
  -- Qualität unten links wie im Spiel (GitHub #8: sonst sah man sie nur im Tooltip)
  if kind == "item" and quality and quality ~= "normal" and prototypes.quality[quality] then button.quality = quality end
  return button
end

--- Tags für einen Slot im Manager, der beim Anklicken nach seiner Ware filtert.
function Widgets.pick_tags(key)
  return { utl_mgr = "ware_pick", key = key }
end

--- Alle Waren einer Tabelle [key] = Menge als Slots. `pick` = im Manager: Klick filtert nach der Ware.
function Widgets.add_slots(grid, map, color, tooltip_key, pick)
  if not map then return end
  for key, count in pairs(map) do
    Widgets.add_slot(grid, key, count, color, tooltip_key and { tooltip_key, flib_format.number(count) },
      pick and Widgets.pick_tags(key) or nil)
  end
end

--- Dauer in Ticks als „[h:]mm:ss“.
function Widgets.duration(ticks)
  return flib_format.time(math.max(0, ticks))
end

return Widgets
