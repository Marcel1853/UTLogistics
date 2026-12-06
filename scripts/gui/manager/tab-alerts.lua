--- Reiter „Alarme“ (wie „Alerts“ bei LTN Manager): die letzten Warnungen zum Nachlesen.
--- Zeit | Symbol | Meldung (mit Anzahl bei Wiederholung) | Ort (Klick → Karte).
--- Zeigt alle Warnungen, auch Gruppen, die der Spieler als Factorio-Warnung abgeschaltet hat.
local List = require("scripts.gui.common.list")
local Widgets = require("scripts.gui.common.widgets")
local Filter = require("scripts.gui.manager.surface-filter")
local Alerts = require("scripts.alerts.alerts")

local Tab = {}

local COLUMNS = {
  { caption = { "utl-manager.col-time" }, width = 80, desc_first = true, sort = function(e) return e.tick end },
  { caption = "", width = 32 },
  { caption = { "utl-manager.col-alert" }, width = 690 },
  { caption = { "utl-manager.col-place" }, width = 140 },
}

function Tab.build(parent)
  local bar = parent.add({ type = "flow", direction = "horizontal" })
  bar.style.vertical_align = "center"
  local count = bar.add({ type = "label" })
  bar.add({ type = "empty-widget", style = "flib_horizontal_pusher" })
  bar.add({ type = "button", caption = { "utl-report.button" }, tooltip = { "utl-report.button-tooltip" },
    tags = { utl_mgr = "open_report" } })
  bar.add({
    type = "sprite-button",
    style = "tool_button_red",
    sprite = "utility/trash",
    tooltip = { "utl-manager.alerts-clear" },
    tags = { utl_mgr = "clear_alerts" },
  })
  return { count = count, rows = List.build(parent, COLUMNS) }
end

local function fill(row, entry)
  List.cell(row, COLUMNS[1].width, { type = "label", caption = Widgets.duration(entry.tick) })
  local icon = List.cell(row, COLUMNS[2].width, { type = "sprite", sprite = Alerts.sprite(entry.icon) })
  icon.style.stretch_image_to_widget_size = true
  icon.style.height = 32
  local caption = entry.message
  if entry.count > 1 then caption = { "", caption, "  ", { "utl-manager.alerts-repeat", entry.count } } end
  local text = List.cell(row, COLUMNS[3].width, { type = "label", caption = caption })
  text.style.single_line = false
  -- Ort: „Zeigen“ zum Anklicken, darunter klein die Position
  local cell = List.cell(row, COLUMNS[4].width, { type = "flow", direction = "vertical" })
  cell.style.vertical_spacing = 0
  local place = cell.add({
    type = "label",
    style = "clickable_label",
    caption = { "utl-manager.alerts-goto" },
    tooltip = { "utl-manager.goto-station-at", List.coords(entry.position) },
    tags = { utl_mgr = "goto", surface = entry.surface, x = entry.position.x, y = entry.position.y },
  })
  place.style.font = "default-bold"
  local coords = cell.add({ type = "label", caption = List.coords(entry.position) })
  coords.style.font_color = { 0.7, 0.7, 0.7 }
end

function Tab.refresh(refs, manager)
  local list = {}
  for _, entry in ipairs(storage.alert_log) do
    if Filter.match(manager, entry.surface, entry.force) then list[#list + 1] = entry end
  end
  refs.count.caption = { "utl-manager.alerts-count", #list }
  List.sync(refs.rows, list, fill, COLUMNS, function(entry)
    -- gleiche Warnung wird hochgezählt; Minute dazu, falls die Zeile eine Zeitangabe zeigt
    return (entry.key or "") .. ":" .. (entry.count or 1) .. ":" .. (entry.tick or 0) .. ":" .. math.floor(game.tick / 3600)
  end)
end

return Tab
