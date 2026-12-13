--- Fenster „Debug-Log“ (/utl-debug, nur Admins): dieselben Blöcke wie /utl-log, aber live im Spiel.
---
--- Leistung (Regel 5): Ohne offenes Fenster passiert nichts. Sonst sieht sich jeder Heartbeat höchstens BUDGET
--- Lieferungen an, für alle Fenster zusammen. Ist eine Runde durch, wird einmal neu angezeigt und mindestens PAUSE
--- Ticks gewartet. Gezeigt werden höchstens SHOW Blöcke, die wichtigsten zuerst.
---
--- Das Fenster wird nicht über `player.opened` geöffnet: es bleibt offen, während man weiterbaut.
local TrainLog = require("scripts.gui.report.train-log")

local Debug = {}

local NAME = "utl_debug"
local TAG = "utl_debug"
local WIDTH = 760
local BUDGET = 5
local PAUSE = 120
local SHOW = 25

local COLORS = { STUCK = { 1, 0.45, 0.35 }, WAIT = { 1, 0.85, 0.4 }, OK = { 0.7, 0.9, 0.7 } }

--- storage.debug_windows[player_index] = { frame, counts, rows, live, only_problems, scan, next_tick }
--- scan = { ids, at, blocks, total, STUCK, WAIT, OK } – die laufende Runde
local function windows()
  storage.debug_windows = storage.debug_windows or {}
  return storage.debug_windows
end

function Debug.get(player_index)
  local w = windows()[player_index]
  if w and w.frame.valid then return w end
  return nil
end

function Debug.close(player_index)
  local w = windows()[player_index]
  windows()[player_index] = nil
  if w and w.frame.valid then w.frame.destroy() end
end

function Debug.close_all()
  for index in pairs(windows()) do Debug.close(index) end
end

function Debug.open(player)
  Debug.close(player.index)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true
  local bar = frame.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.drag_target = frame
  bar.add({ type = "label", style = "frame_title", caption = { "utl-debug.title" }, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_titlebar_drag_handle", ignored_by_interaction = true })
  bar.add({ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = { "utl-manager.close" }, mouse_button_filter = { "left" }, tags = { [TAG] = "close" } })

  local inside = frame.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
  inside.style.width = WIDTH
  local head = inside.add({ type = "frame", style = "subheader_frame" })
  head.style.horizontally_stretchable = true
  local tools = head.add({ type = "flow", direction = "horizontal" })
  tools.style.vertical_align = "center"
  tools.style.horizontal_spacing = 12
  tools.style.left_margin = 8
  tools.add({ type = "checkbox", state = true, caption = { "utl-debug.live" }, tooltip = { "utl-debug.live-tooltip" },
    tags = { [TAG] = "live" } })
  tools.add({ type = "checkbox", state = false, caption = { "utl-debug.only-problems" }, tags = { [TAG] = "only_problems" } })
  local counts = tools.add({ type = "label", caption = { "utl-debug.scanning" } })
  tools.add({ type = "empty-widget", style = "flib_horizontal_pusher" })
  tools.add({ type = "button", caption = { "utl-report.write-log" }, tooltip = { "utl-command.log-help" },
    tags = { [TAG] = "write_log" } })

  local scroll = inside.add({ type = "scroll-pane", style = "flib_naked_scroll_pane_no_padding",
    horizontal_scroll_policy = "never" })
  scroll.style.height = math.max(300, math.floor(player.display_resolution.height / player.display_scale * 0.6))
  scroll.style.horizontally_stretchable = true
  local rows = scroll.add({ type = "flow", direction = "vertical" })
  rows.style.padding = { 8, 12, 8, 12 }
  rows.style.vertical_spacing = 8
  windows()[player.index] = { frame = frame, counts = counts, rows = rows, live = true, only_problems = false }
end

--- Zeile `index` holen oder anlegen. Vorhandene Zeilen werden weiterbenutzt, damit die Liste beim Auffrischen nicht springt.
local function row_at(rows, index)
  local row = rows.children[index]
  if row then return row end
  -- ein Kasten je Zug: farbige Kopfzeile mit „Zeigen“ rechts, darunter die Einzelheiten
  row = rows.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
  row.style.padding = { 4, 8, 6, 8 }
  row.style.horizontally_stretchable = true
  local head = row.add({ type = "flow", direction = "horizontal" })
  head.style.vertical_align = "top"
  local title = head.add({ type = "label", style = "bold_label" })
  title.style.single_line = false
  title.style.maximal_width = WIDTH - 130
  head.add({ type = "empty-widget", style = "flib_horizontal_pusher" })
  head.add({ type = "label", style = "clickable_label", caption = { "utl-manager.alerts-goto" } })
  local text = row.add({ type = "label" })
  text.style.single_line = false
  text.style.maximal_width = WIDTH - 60
  return row
end

local function show(w, scan)
  table.sort(scan.blocks, TrainLog.before)
  w.counts.caption = { "utl-debug.counts", scan.total, scan.STUCK, scan.WAIT }
  local rows, used = w.rows, 0
  for i = 1, math.min(SHOW, #scan.blocks) do
    local block = scan.blocks[i]
    local row = row_at(rows, i)
    local head, text = row.children[1], row.children[2]
    local title, jump = head.children[1], head.children[3]
    local first, rest = block.text:match("^([^\n]*)\n(.*)$")
    if title.caption ~= first then title.caption = first end
    if text.caption ~= rest then text.caption = rest end
    title.style.font_color = COLORS[block.level]
    text.visible = true
    jump.visible = true
    jump.tags = { [TAG] = "goto", delivery = block.id }
    used = i
  end
  -- letzte Zeile: nichts da bzw. wie viele noch fehlen
  local wanted = w.only_problems and scan.STUCK + scan.WAIT or scan.total
  if wanted > used or used == 0 then
    used = used + 1
    local row = row_at(rows, used)
    local head = row.children[1]
    head.children[1].caption = wanted > 0 and { "utl-debug.more", wanted - used + 1 } or { "utl-debug.none" }
    head.children[1].style.font_color = { 0.7, 0.7, 0.7 }
    head.children[3].visible = false
    row.children[2].visible = false
  end
  for i = #rows.children, used + 1, -1 do rows.children[i].destroy() end
end

--- Neue Runde: alle Lieferungen dieses Teams vormerken.
local function start_scan()
  local ids = {}
  for id in pairs(storage.deliveries.active) do ids[#ids + 1] = id end
  return { ids = ids, at = 0, blocks = {}, total = 0, STUCK = 0, WAIT = 0, OK = 0 }
end

--- Bis zu BUDGET Lieferungen ansehen. Liefert true, wenn die Runde fertig ist.
local function advance(w, scan, force_index)
  for _ = 1, BUDGET do
    scan.at = scan.at + 1
    local id = scan.ids[scan.at]
    if not id then return true end
    local delivery = storage.deliveries.active[id]
    local train = delivery and delivery.train
    local front = train and train.valid and train.front_stock
    if front and front.force_index == force_index then
      local block = TrainLog.block(delivery, train)
      scan.total = scan.total + 1
      scan[block.level] = scan[block.level] + 1
      if not (w.only_problems and block.level == "OK") then scan.blocks[#scan.blocks + 1] = block end
      if #scan.blocks >= 2 * SHOW then -- nur die wichtigsten behalten
        table.sort(scan.blocks, TrainLog.before)
        for i = #scan.blocks, SHOW + 1, -1 do scan.blocks[i] = nil end
      end
    end
  end
  return false
end

--- Heartbeat-Aufgabe: ein offenes Fenster weiterführen (mehrere reihum).
function Debug.step()
  local all = storage.debug_windows
  if not all or next(all) == nil then return end
  local index = storage.debug_cursor
  if index and all[index] == nil then index = nil end
  index = next(all, index) or next(all)
  storage.debug_cursor = index
  local w, player = all[index], game.get_player(index)
  if not (player and w.frame.valid and player.admin) then return Debug.close(index) end
  if not (player.connected and w.live) or game.tick < (w.next_tick or 0) then return end
  w.scan = w.scan or start_scan()
  if advance(w, w.scan, player.force_index) then
    show(w, w.scan)
    w.scan, w.next_tick = nil, game.tick + PAUSE
  end
end

function Debug.handle(player, action, element)
  local w = Debug.get(player.index)
  if not w then return end
  if action == "close" then
    Debug.close(player.index)
  elseif action == "live" then
    w.live = element.state
    w.scan, w.next_tick = nil, nil
  elseif action == "only_problems" then
    w.only_problems = element.state
    w.scan, w.next_tick = nil, nil
  elseif action == "write_log" then
    TrainLog.write(player)
  elseif action == "goto" then
    local delivery = storage.deliveries.active[element.tags.delivery]
    local front = delivery and delivery.train.valid and delivery.train.front_stock
    if front then
      player.set_controller({ type = defines.controllers.remote, surface = front.surface, position = front.position })
    end
  end
end

return Debug
