--- "History" tab: depot | route | duration | finished | cargo.
--- Aborted deliveries are shown in red with the reason.
local List = require("scripts.gui.common.list")
local Widgets = require("scripts.gui.common.widgets")
local Filter = require("scripts.gui.manager.surface-filter")
local History = require("scripts.deliveries.history")

local Tab = {}

local PER_PAGE = 100 -- rows at once; the rest is on further pages

--- Sum of the amounts of a list of items (for sorting).
local function total(...)
  local sum = 0
  for i = 1, select("#", ...) do
    for _, amount in pairs(select(i, ...) or {}) do sum = sum + amount end
  end
  return sum
end

local COLUMNS = {
  { caption = { "utl-manager.col-depot" }, width = 140, sort = function(e) return string.lower(e.depot or "") end },
  { caption = { "utl-manager.col-route" }, width = 330, sort = function(e) return string.lower(e.from or "") end },
  { caption = { "utl-manager.col-runtime" }, width = 110, desc_first = true,
    sort = function(e) return e.finished - e.started end },
  { caption = { "utl-manager.col-finished" }, width = 100, desc_first = true, sort = function(e) return e.finished end },
  { caption = { "utl-manager.col-cargo" }, width = 200, desc_first = true,
    sort = function(e) return total(History.manifest(e)) end },
}

function Tab.build(parent)
  local bar = parent.add({ type = "flow", direction = "horizontal" })
  bar.style.vertical_align = "center"
  bar.style.horizontal_spacing = 8
  local count = bar.add({ type = "label" })
  -- only visible while the item filter or the search (title bar) hides entries
  local active = bar.add({ type = "label", visible = false })
  active.style.font = "default-bold"
  active.style.font_color = { 1, 0.6, 0.2 }
  local clear = bar.add({ type = "button", caption = { "utl-manager.filter-clear" }, visible = false,
    tooltip = { "utl-manager.filter-clear-tooltip" }, tags = { utl_mgr = "clear_filter" } })
  clear.style.height = 28
  bar.add({ type = "empty-widget", style = "flib_horizontal_pusher" })
  bar.add({
    type = "sprite-button",
    style = "tool_button_red",
    sprite = "utility/trash",
    tooltip = { "utl-manager.history-clear" },
    tags = { utl_mgr = "clear_history" },
  })
  return { count = count, active = active, clear = clear, rows = List.build(parent, COLUMNS) }
end

-- manager of the current refresh (fill only gets row and entry)
local current = nil

local function fill(row, entry)
  local depot = current and Filter.name(current, entry.depot or "", entry.surface) or entry.depot or ""
  List.cell(row, COLUMNS[1].width, { type = "label", caption = depot }).style.font = "default-bold"
  local route = List.cell(row, COLUMNS[2].width, { type = "flow", direction = "vertical" })
  route.style.vertical_spacing = 0
  route.add({ type = "label", caption = entry.from or "?" }).style.font = "default-bold"
  route.add({ type = "label", caption = { "utl-manager.route-to", entry.to or "?" } })
  if entry.canceled then
    local reason = route.add({ type = "label", caption = { "utl-manager.canceled", entry.canceled } })
    reason.style.font_color = { 1, 0.3, 0.3 }
  end
  List.cell(row, COLUMNS[3].width, { type = "label", caption = Widgets.duration(entry.finished - entry.started) })
  List.cell(row, COLUMNS[4].width, { type = "label", caption = Widgets.duration(entry.finished) })
  local grid = Widgets.slot_grid(row, 4)
  Widgets.add_slots(grid, History.manifest(entry), entry.canceled and "request" or "cargo", nil, true)
end

--- Name the active filters: the item as an icon, the search text in quotation marks.
local function show_filters(refs, manager)
  local ware, search = manager.ware_filter, manager.search
  local parts = { "" }
  if ware then parts[#parts + 1] = "[" .. string.gsub(ware, "|", "=", 1) .. "]" end
  if search ~= "" then parts[#parts + 1] = (ware and " " or "") .. "“" .. search .. "”" end
  local any = #parts > 1
  refs.active.visible, refs.clear.visible = any, any
  if any then refs.active.caption = { "utl-manager.filter-active", parts } end
  return any
end

function Tab.refresh(refs, manager)
  local search = manager.search
  local items, total_count = {}, 0
  for _, entry in ipairs(storage.history) do
    -- older entries without a surface only appear under "All"
    if Filter.match(manager, entry.surface, entry.force) then
      total_count = total_count + 1
      if History.matches(entry, search) and Filter.ware(manager, History.manifest(entry)) then items[#items + 1] = entry end
    end
  end
  refs.count.caption = show_filters(refs, manager) and { "utl-manager.history-filtered", #items, total_count }
    or { "utl-manager.history-count", #items, History.SIZE }
  current = manager
  List.sync(refs.rows, items, fill, COLUMNS, function(entry)
    -- history entries do not change any more
    return (entry.started or 0) .. ":" .. (entry.finished or 0) .. ":" .. (entry.train_id or 0)
  end, PER_PAGE)
  current = nil
end

return Tab
