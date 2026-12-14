--- Tab "Trains" of the UTL train stop window: the trains with this stop as in Factorio, one small map per train, below it
--- what the train is doing. Click = open the train. Only kept up to date while the tab is visible.
local Trains = {}

local S = defines.train_state
local CARD_WIDTH = 150 -- at least; as many columns as fit (three, on a small screen two)
local BORDERS, CARD_BORDER = 20, 24 -- frame and scrollbar of the list, frame of a card
local MAX_CARDS = 30 -- every small map costs drawing time

local function locomotive_of(train)
  local movers = train.locomotives
  return movers.front_movers[1] or movers.back_movers[1] or train.front_stock
end

--- Name of the next stop. UTL puts a waypoint on the rail in front of many stops; it has no name, so the one after it counts.
local function next_stop(schedule)
  for i = schedule.current, #schedule.records do
    if schedule.records[i].station then return schedule.records[i].station end
  end
  return "–"
end

local function state_of(train)
  local state = train.state
  if state == S.manual_control then
    return train.speed == 0 and { "gui-train-state.manually-stopped" } or { "gui-train-state.manually-driving" }
  elseif state == S.manual_control_stop then
    return { "gui-train-state.manually-driving" }
  end
  local schedule = train.schedule
  if not (schedule and schedule.records[schedule.current]) then return { "gui-train-state.no-schedule" } end
  local name = next_stop(schedule)
  if state == S.no_path then return { "gui-train-state.no-path-to", name } end
  if state == S.destination_full then return { "gui-train-state.destination-full", name } end
  if state == S.wait_station then return { "gui-train-state.waiting-at", train.station and train.station.backer_name or name } end
  local path = train.path
  local distance = path and path.valid and math.max(0, math.floor(path.total_distance - path.travelled_distance)) or 0
  return { "gui-train-state.heading-to", name, distance }
end

--- All trains with this stop in the schedule, first those on the way to exactly this stop (or standing there).
local function trains_of(stop)
  local way, others = {}, {}
  for _, train in ipairs(stop.get_train_stop_trains()) do
    local list = (train.station == stop or train.path_end_stop == stop) and way or others
    list[#list + 1] = train
  end
  for _, train in ipairs(others) do way[#way + 1] = train end
  return way
end

--- Add the tab to `tabs`. Returns the references for `refresh`; `index` = number of the tab.
function Trains.build(tabs, page_of, width)
  local tab = tabs.add({ type = "tab", caption = { "utl-gui.tab-trains" }, tooltip = { "gui-train-stop.trains-with-this-stop" } })
  local frame = tabs.add({ type = "frame", style = "deep_frame_in_shallow_frame", direction = "vertical" })
  frame.style.width = width
  frame.style.vertically_stretchable = true
  tabs.add_tab(tab, frame)
  local columns = math.max(1, math.floor((width - BORDERS) / (CARD_WIDTH + CARD_BORDER)))
  return { index = #tabs.tabs, tab = tab, page = page_of(frame), labels = {}, columns = columns,
    card = math.floor((width - BORDERS) / columns) - CARD_BORDER }
end

local function build_cards(refs, trains)
  refs.page.clear()
  refs.labels = {}
  if #trains == 0 then
    local frame = refs.page.add({ type = "frame", style = "negative_subheader_frame" })
    frame.style.horizontally_stretchable = true
    frame.style.horizontal_align = "center"
    frame.style.bottom_margin = 0
    frame.add({ type = "label", style = "bold_label",
      caption = { "", "[img=utility/warning_white] ", { "gui-train-stop.no-trains-with-this-stop" } } })
    return
  end
  local grid = refs.page.add({ type = "table", column_count = refs.columns })
  grid.style.horizontal_spacing = 0
  grid.style.vertical_spacing = 0
  for i = 1, math.min(#trains, MAX_CARDS) do
    local loco = locomotive_of(trains[i])
    local card = grid.add({ type = "frame", style = "train_with_minimap_frame", direction = "vertical" })
    local tags = { utl_action = "stop_train", unit = loco.unit_number }
    local button = card.add({ type = "button", style = "locomotive_minimap_button", tooltip = { "gui-trains.open-train" }, tags = tags })
    button.style.size = refs.card
    local map = button.add({ type = "minimap", ignored_by_interaction = true, zoom = 1 })
    map.style.size = refs.card
    map.entity = loco
    refs.labels[i] = card.add({ type = "button", style = "train_status_button", tags = tags })
    refs.labels[i].style.width = refs.card
  end
  if #trains > MAX_CARDS then refs.page.add({ type = "label", caption = "+ " .. (#trains - MAX_CARDS) }) end
end

function Trains.refresh(refs, stop, selected)
  if not (refs and stop and stop.valid) then return end
  local trains = trains_of(stop)
  refs.tab.badge_text = tostring(#trains)
  if selected ~= refs.index then return end
  local ids = { #trains }
  for n = 1, math.min(#trains, MAX_CARDS) do ids[n + 1] = trains[n].id end
  local signature = table.concat(ids, ",")
  if refs.signature ~= signature then
    refs.signature = signature
    build_cards(refs, trains)
  end
  for n, label in ipairs(refs.labels) do
    label.caption = state_of(trains[n])
    label.tooltip = label.caption -- long names do not fit on the card
  end
end

return Trains
