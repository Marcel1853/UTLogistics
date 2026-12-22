--- List of rows for table tabs: header + scroll area with one
--- light box per row. A refresh only refills the rows, the scroll area
--- stays – so the list does not jump to the top every second.
local List = {}

List.MAX_ROWS = 200
--- Note "(paused)" at a station, orange so that it stands out.
List.PAUSED = { "", "[color=1,0.6,0.2]", { "utl-manager.network-paused" }, "[/color]" }

--- Scale for all widths: window size of the player ÷ default size. The manager sets it before
--- every build and refresh (setting "Width of the UTL Manager").
List.scale = 1

--- Width `n` (meant for the default size) in the current scale.
function List.w(n)
  return math.floor(n * List.scale + 0.5)
end

--- Columns: { { caption = LocalisedString, width = n, tooltip = LocalisedString, sort = fn, desc_first = bool }, ... }.
--- With `sort` (returns a number or text per row) a click on the heading sorts
--- by this column, a second click reverses the direction. `desc_first`: first click
--- descending (for numbers: largest first). Returns the row container.
function List.build(parent, columns)
  local outer = parent.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  outer.style.horizontally_stretchable = true
  outer.style.vertically_stretchable = true
  local header = outer.add({ type = "frame", style = "subheader_frame" })
  header.style.horizontally_stretchable = true
  local header_flow = header.add({ type = "flow", direction = "horizontal" })
  header_flow.style.horizontal_spacing = 8
  header_flow.style.left_padding = 8
  for i, column in ipairs(columns) do
    -- column name always at the top of the tooltip in case it is cut off in a narrow column
    local parts = { "", "[font=default-bold]", column.caption, "[/font]" }
    if column.tooltip then parts[#parts + 1] = "\n"; parts[#parts + 1] = column.tooltip end
    if column.sort then parts[#parts + 1] = "\n"; parts[#parts + 1] = { "utl-manager.sort-tooltip" } end
    local tooltip = column.caption ~= "" and parts or column.tooltip
    local width = List.w(column.width)
    if column.sort then
      -- sortable: text + small arrow (12 px, only visible at the sorted column)
      local tags = { utl_mgr = "sort", column = i, desc_first = column.desc_first == true }
      local box = header_flow.add({ type = "flow", name = "col_" .. i, direction = "horizontal" })
      box.style.width = width
      box.style.horizontal_spacing = 2
      box.style.vertical_align = "center"
      box.add({ type = "label", name = "label", style = "subheader_caption_label", caption = column.caption,
        tooltip = tooltip, tags = tags }).style.maximal_width = width - 14
      local arrow = box.add({ type = "sprite", name = "arrow", sprite = "utility/collapse", tooltip = tooltip, tags = tags,
        visible = false })
      arrow.style.size = 12
      arrow.style.stretch_image_to_widget_size = true
    else
      local label = header_flow.add({ type = "label", name = "col_" .. i, style = "subheader_caption_label",
        caption = column.caption, tooltip = tooltip })
      label.style.width = width
    end
  end
  local scroll = outer.add({ type = "scroll-pane", style = "flib_naked_scroll_pane_no_padding",
    horizontal_scroll_policy = "never" })
  scroll.style.vertically_stretchable = true
  local rows = scroll.add({ type = "flow", direction = "vertical" })
  rows.style.vertical_spacing = 0
  rows.style.padding = 4
  -- paging (only visible with more than one page)
  local pager = outer.add({ type = "flow", name = "utl_pager", direction = "horizontal", visible = false })
  pager.style.horizontal_align = "center"
  pager.style.horizontally_stretchable = true
  pager.style.vertical_align = "center"
  pager.add({ type = "sprite-button", style = "tool_button", sprite = "utility/left_arrow",
    tooltip = { "utl-manager.page-previous" }, tags = { utl_mgr = "page", delta = -1 } })
  pager.add({ type = "label", name = "page_label" })
  pager.add({ type = "sprite-button", style = "tool_button", sprite = "utility/right_arrow",
    tooltip = { "utl-manager.page-next" }, tags = { utl_mgr = "page", delta = 1 } })
  return rows
end

local function rows_in(outer)
  if not outer then return nil end
  for _, child in pairs(outer.children) do
    if child.type == "scroll-pane" then return child.children[1] end
  end
  return nil
end

--- Row container for a paging button (for the click handler).
function List.rows_of_pager_button(button)
  return rows_in(button.parent and button.parent.parent)
end

--- Row container for a column heading (text or arrow → column → flow → header → frame).
function List.rows_of_header(element)
  local outer = element
  for _ = 1, 5 do
    outer = outer and outer.parent
    local rows = outer and outer.valid and rows_in(outer)
    if rows then return rows end
  end
  return nil
end

--- Click on a column heading: sort by it or reverse the direction.
function List.sort_by(rows, column, desc_first)
  local tags = rows.tags or {}
  if tags.sort == column then
    tags.desc = not tags.desc
  else
    tags.sort, tags.desc = column, desc_first == true
  end
  tags.page = 1
  rows.tags = tags
end

--- Apply the chosen sorting (stable: with equal values the order of the tab stays)
--- and set the arrow in the heading.
local function apply_sort(rows, items, columns)
  local tags = rows.tags or {}
  local column = tags.sort and columns[tags.sort]
  if column and column.sort then
    local value, index = {}, {}
    for i, item in ipairs(items) do value[item], index[item] = column.sort(item), i end
    local desc = tags.desc
    table.sort(items, function(a, b)
      local va, vb = value[a], value[b]
      if va ~= vb then
        if desc then return va > vb end
        return va < vb
      end
      return index[a] < index[b]
    end)
  end
  local shown = column and column.sort and (tags.sort * 2 + (tags.desc and 1 or 0)) or 0
  if tags.shown == shown then return end
  tags.shown = shown
  rows.tags = tags
  local outer = rows.parent and rows.parent.parent
  local header = outer and outer.children[1] and outer.children[1].children[1]
  if not header then return end
  for i, col in ipairs(columns) do
    local box = header["col_" .. i]
    local arrow = box and box.type == "flow" and box.arrow
    if arrow then
      arrow.visible = col.sort ~= nil and tags.sort == i
      arrow.sprite = tags.desc and "utility/expand" or "utility/collapse"
    end
  end
end

--- Change the page (`delta` = -1 / 1); List.sync checks the limits.
function List.turn(rows, delta)
  local tags = rows.tags or {}
  tags.page = math.max(1, (tags.page or 1) + delta)
  rows.tags = tags
end

--- Fill rows. `fill(row, item)` builds the cells of a row (horizontal flow).
--- Surplus rows are removed, missing ones appended. `columns` (as in List.build)
--- enables sorting by a click on the heading. `sig(item)` (optional): signature
--- of the row content – same signature as last time, then the row stays as it is
--- (performance: only rebuild changed rows). `per_page` (optional): rows per page instead of MAX_ROWS.
function List.sync(rows, items, fill, columns, sig, per_page)
  if columns then apply_sort(rows, items, columns) end
  local children = rows.children
  local per = per_page or List.MAX_ROWS
  local pages = math.max(1, math.ceil(#items / per))
  local tags = rows.tags or {}
  local page = math.min(math.max(1, tags.page or 1), pages)
  if tags.page ~= page then
    tags.page = page
    rows.tags = tags
  end
  local offset = (page - 1) * per
  local count = math.min(per, #items - offset)
  local outer = rows.parent and rows.parent.parent
  local pager = outer and outer.utl_pager
  if pager then
    pager.visible = pages > 1
    pager.page_label.caption = { "utl-manager.page", page, pages }
  end
  for i = 1, count do
    local box = children[i]
    if not box then
      box = rows.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame" })
      box.style.horizontally_stretchable = true
      box.style.padding = 4
      box.add({ type = "flow", direction = "horizontal" }).style.vertical_align = "center"
    end
    local item = items[offset + i]
    local key = sig and sig(item) or nil
    if not (key and box.tags.sig == key) then
      local row = box.children[1]
      row.clear()
      row.style.horizontal_spacing = 8
      fill(row, item)
      box.tags = key and { sig = key } or {}
    end
  end
  for i = #children, count + 1, -1 do children[i].destroy() end
end

--- Signature of a table { [key] = value } for `List.sync` (order does not matter: in the
--- worst case a row is rebuilt once too often).
function List.map_sig(map)
  if not map then return "" end
  local parts = {}
  for key, value in pairs(map) do parts[#parts + 1] = tostring(key) .. "=" .. tostring(value) end
  return table.concat(parts, ",")
end

--- Set a fixed width for a cell and return it.
function List.cell(row, width, element)
  local cell = row.add(element)
  cell.style.width = List.w(width)
  return cell
end

--- Map position as a short text "x, y" (whole tiles), e.g. for tooltips and locations.
function List.coords(position)
  return math.floor(position.x) .. ", " .. math.floor(position.y)
end

--- Clickable station name (shows the station in remote view); the position is in the tooltip.
function List.station_label(row, width, name, stop)
  local tags = nil
  if stop and stop.valid then
    tags = { utl_mgr = "goto", surface = stop.surface_index, x = stop.position.x, y = stop.position.y }
  end
  local label = row.add({
    type = "label",
    style = tags and "clickable_label" or "label",
    caption = name or "?",
    tooltip = tags and { "utl-manager.goto-station-at", List.coords(stop.position) } or nil,
    tags = tags,
  })
  label.style.font = "default-bold"
  if width then label.style.width = List.w(width) end
  return label
end

return List
