--- Small window "Change stop name" as in Factorio: name field with confirm button, below it the names of all train stops
--- of the team. Typing filters the list; Enter or the button takes the typed name, a click on the list takes that name.
--- It belongs to the open train stop window and is closed together with it.
local RenamePopup = {}

local NAME = "utl_stop_rename"
local MAX_NAMES = 200 -- entries in the list at most (it is filtered while typing)
local OFFSET = { x = 100, y = 60 } -- next to the pencil of the train stop window

function RenamePopup.close(player)
  local frame = player.gui.screen[NAME]
  if frame then frame.destroy() end
end

--- Fill the list: names of all train stops of the team (all surfaces), sorted, with the number of stops if there are
--- several. Only names that contain `filter` (case does not matter).
function RenamePopup.fill(refs, stop, filter)
  local list = refs.names
  list.clear()
  local count = {}
  for _, other in pairs(game.train_manager.get_train_stops({ force = stop.force })) do
    count[other.backer_name] = (count[other.backer_name] or 0) + 1
  end
  local names = {}
  local find = filter and filter ~= "" and string.lower(filter) or nil
  for name in pairs(count) do
    if not find or string.find(string.lower(name), find, 1, true) then names[#names + 1] = name end
  end
  table.sort(names, function(a, b) return string.lower(a) < string.lower(b) end)
  for i = 1, math.min(#names, MAX_NAMES) do
    local name = names[i]
    local button = list.add({ type = "button", style = "list_box_item", caption = name,
      tags = { utl_action = "stop_name_pick", name = name } })
    button.style.horizontally_stretchable = true
    if count[name] > 1 then
      button.tooltip = { "gui-train-stop.train-stops-with-this-name" }
      local flow = button.add({ type = "flow", ignored_by_interaction = true })
      flow.style.horizontally_stretchable = true
      flow.style.horizontal_align = "right"
      flow.add({ type = "label", caption = tostring(count[name]) })
    end
  end
  refs.list_frame.visible = #names > 0
end

--- Open the window next to `anchor` (the train stop window). Returns the elements for the events.
function RenamePopup.open(player, stop, anchor)
  RenamePopup.close(player)
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  local bar = frame.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.drag_target = frame
  bar.add({ type = "label", style = "frame_title", caption = { "gui-rename.rename-stop" }, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_titlebar_drag_handle", ignored_by_interaction = true })
  bar.add({ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = { "gui.close-instruction" }, tags = { utl_action = "stop_name_close" } })

  local inner = frame.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  local row = inner.add({ type = "frame", style = "subheader_frame" })
  row.style.horizontally_stretchable = true
  local name = row.add({ type = "textfield", text = stop.backer_name, icon_selector = true, tags = { utl_action = "stop_name" } })
  name.style.width = 260
  row.add({ type = "sprite-button", style = "item_and_count_select_confirm", sprite = "utility/enter",
    tooltip = { "gui.confirm-instruction" }, tags = { utl_action = "stop_name_ok" } })
  local list_frame = inner.add({ type = "frame", style = "deep_frame_in_shallow_frame", direction = "vertical" })
  local names = list_frame.add({ type = "scroll-pane", style = "list_box_scroll_pane", horizontal_scroll_policy = "never" })
  names.style.maximal_height = 400
  names.style.horizontally_stretchable = true

  if anchor and anchor.valid and anchor.parent == player.gui.screen then
    local scale = player.display_scale
    frame.location = { x = anchor.location.x + OFFSET.x * scale, y = anchor.location.y + OFFSET.y * scale }
  else
    frame.auto_center = true
  end
  local refs = { frame = frame, name = name, names = names, list_frame = list_frame }
  RenamePopup.fill(refs, stop)
  name.focus()
  name.select_all()
  return refs
end

return RenamePopup
