--- Fenster „Fehler melden“ (Plan 2026-12-06, B2/B3): Knopf im Manager-Reiter „Alarme“ und /utl-report.
---   1. Erst prüfen – Liste typischer eigener Einstellungsfehler mit „Zeigen“ (checks.lua).
---   2. Bestätigen – erst mit Häkchen „geprüft“ werden Bericht und Link freigeschaltet.
---   3. Bericht (nur Angehaktes, report-text.lua) schon markiert zum Kopieren, Link zum GitHub-Issue, Hinweise zu
---      Log (nach einem Absturz: factorio-previous.log) und Spielstand.
--- Ein Mod kann keinen Browser öffnen und nichts in die Zwischenablage legen – darum markierter Text + Strg + C.
local Checks = require("scripts.gui.report.checks")
local Text = require("scripts.gui.report.report-text")
local TrainLog = require("scripts.gui.report.train-log")

local Report = {}

local NAME = "utl_report"
local TAG = "utl_report"
local WIDTH = 640
local ISSUE_URL = "https://github.com/Marcel1853/UTLogistics/issues/new?template=bug_report.yml"
local DEFAULTS = { mods = true, settings = true, counters = true, waiting = true, alerts = true }

--- storage.report_windows[player_index] = { frame, checks, confirm, report_box, options, text, link }
local function windows()
  storage.report_windows = storage.report_windows or {}
  return storage.report_windows
end

function Report.get(player_index)
  local w = windows()[player_index]
  if w and w.frame.valid then return w end
  return nil
end

function Report.close(player_index)
  local w = windows()[player_index]
  windows()[player_index] = nil
  if w and w.frame.valid then w.frame.destroy() end
end

function Report.close_all()
  for index in pairs(windows()) do Report.close(index) end
end

function Report.is_window(element)
  return element and element.valid and element.name == NAME
end

--- Schließt sich das Fenster gerade nur wegen „Zeigen“ (Fernsicht)? Dann nicht wirklich schließen.
function Report.jumping(player_index)
  local w = windows()[player_index]
  return w ~= nil and w.jumping == true
end

local function heading(parent, caption)
  local label = parent.add({ type = "label", style = "caption_label", caption = caption })
  label.style.top_margin = 6
  return label
end

local function note(parent, caption, color)
  local label = parent.add({ type = "label", caption = caption })
  label.style.single_line = false
  label.style.maximal_width = WIDTH - 24
  if color then label.style.font_color = color end
  return label
end

--- Liste „Erst prüfen“ neu füllen.
local function fill_checks(w, player)
  w.checks.clear()
  local list = Checks.collect(player)
  if #list == 0 then
    note(w.checks, { "utl-report.check-none" }, { 0.6, 0.9, 0.6 })
    return
  end
  for _, entry in ipairs(list) do
    local row = w.checks.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    local label = row.add({ type = "label", caption = entry.text })
    label.style.single_line = false
    label.style.maximal_width = WIDTH - 110
    label.style.horizontally_stretchable = true
    if entry.position then
      row.add({ type = "label", style = "clickable_label", caption = { "utl-manager.alerts-goto" },
        tags = { [TAG] = "goto", surface = entry.surface, x = entry.position.x, y = entry.position.y } })
    end
  end
end

--- Bericht neu schreiben und markieren (zum Kopieren mit Strg + C).
local function fill_text(w, player)
  w.text.text = Text.build(w.options, player.force_index)
  w.text.select_all()
  w.text.focus()
end

function Report.refresh(player_index)
  local w = Report.get(player_index)
  local player = game.get_player(player_index)
  if not (w and player) then return end
  w.report_box.visible = w.confirm.state
  if w.confirm.state then fill_text(w, player) end
end

function Report.open(player)
  Report.close(player.index)
  -- Reste eines nicht fertig gebauten Fensters wegräumen (sonst: „Name schon vorhanden“)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true
  local bar = frame.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.drag_target = frame
  bar.add({ type = "label", style = "frame_title", caption = { "utl-report.title" }, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_titlebar_drag_handle", ignored_by_interaction = true })
  bar.add({ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = { "utl-manager.close" }, mouse_button_filter = { "left" }, tags = { [TAG] = "close" } })

  local inside = frame.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  inside.style.width = WIDTH
  -- Abstände nur in einem Flow erlaubt, nicht im Rahmen selbst
  local body = inside.add({ type = "flow", direction = "vertical" })
  body.style.vertical_spacing = 4

  -- 1. Erst prüfen
  heading(body, { "utl-report.check-heading" })
  note(body, { "utl-report.check-intro" })
  local pane = body.add({ type = "scroll-pane", style = "flib_naked_scroll_pane_no_padding",
    horizontal_scroll_policy = "never" })
  pane.style.maximal_height = 190
  local checks = pane.add({ type = "flow", direction = "vertical" })
  checks.style.vertical_spacing = 2
  note(body, { "utl-report.check-faq" }, { 0.7, 0.7, 0.7 })

  -- 2. Bestätigen
  local confirm = body.add({ type = "checkbox", state = false, caption = { "utl-report.confirm" },
    tags = { [TAG] = "confirm" } })
  confirm.style.top_margin = 6

  -- 3. Bericht und Link (erst nach dem Häkchen)
  local box = body.add({ type = "flow", direction = "vertical", visible = false })
  box.style.vertical_spacing = 4
  heading(box, { "utl-report.report-heading" })
  local opts = box.add({ type = "table", column_count = 3 })
  opts.style.horizontal_spacing = 16
  for _, key in ipairs(Text.OPTIONS) do
    opts.add({ type = "checkbox", state = DEFAULTS[key], caption = { "utl-report.opt-" .. key },
      tags = { [TAG] = "option", option = key } })
  end
  local text = box.add({ type = "text-box" })
  text.read_only = true
  text.word_wrap = true
  text.style.width = WIDTH - 24
  text.style.height = 150
  local copy_row = box.add({ type = "flow", direction = "horizontal" })
  copy_row.style.vertical_align = "center"
  copy_row.add({ type = "button", caption = { "utl-report.select" }, tags = { [TAG] = "select_text" } })
  note(copy_row, { "utl-report.copy-hint" }, { 0.7, 0.7, 0.7 })

  note(box, { "utl-report.link-label" })
  local link_row = box.add({ type = "flow", direction = "horizontal" })
  link_row.style.vertical_align = "center"
  local link = link_row.add({ type = "textfield", text = ISSUE_URL })
  link.style.width = WIDTH - 140
  link_row.add({ type = "button", caption = { "utl-report.select" }, tags = { [TAG] = "select_link" } })

  heading(box, { "utl-report.attach-heading" })
  local log_row = box.add({ type = "flow", direction = "horizontal" })
  log_row.style.vertical_align = "center"
  log_row.add({ type = "button", caption = { "utl-report.write-log" }, tooltip = { "utl-command.log-help" },
    tags = { [TAG] = "write_log" } })
  note(log_row, { "utl-report.write-log-hint" }).style.maximal_width = WIDTH - 220
  note(box, { "utl-report.attach-log" })
  note(box, { "utl-report.attach-save" })
  note(box, { "utl-report.attach-crash" })
  note(box, { "utl-report.attach-folders" }, { 0.7, 0.7, 0.7 })
  note(box, { "utl-report.attach-portal" }, { 0.7, 0.7, 0.7 })

  local options = {}
  for key, value in pairs(DEFAULTS) do options[key] = value end
  local w = { frame = frame, checks = checks, confirm = confirm, report_box = box, options = options, text = text,
    link = link }
  windows()[player.index] = w
  fill_checks(w, player)
  player.opened = frame
end

--- Aktion aus dem Fenster. Liefert true, wenn neu gefüllt werden soll.
function Report.handle(player, action, tags, element)
  local w = Report.get(player.index)
  if not w then return false end
  if action == "close" then
    Report.close(player.index)
  elseif action == "confirm" then
    w.report_box.visible = element.state
    w.frame.force_auto_center() -- aufgeklappt ist es höher: sonst ragt es unten aus dem Bild
    return true
  elseif action == "option" then
    w.options[tags.option] = element.state
    return true
  elseif action == "select_text" then
    w.text.select_all()
    w.text.focus()
  elseif action == "write_log" then
    TrainLog.write(player)
  elseif action == "select_link" then
    w.link.select_all()
    w.link.focus()
  elseif action == "goto" then
    -- Fernsicht öffnen, ohne dass das Fenster dabei zugeht (wie im Manager)
    w.jumping = true
    player.set_controller({ type = defines.controllers.remote, surface = tags.surface,
      position = { x = tags.x, y = tags.y } })
    w.jumping = nil
    if w.frame.valid then player.opened = w.frame end
  end
  return false
end

return Report
