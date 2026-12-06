--- Reiter „Depots“ (wie LTN Manager): links die Depots (gleichnamige Haltestellen zusammengefasst)
--- mit freien/gesamten Zügen, rechts die Züge des gewählten Depots. Gleichnamige Depots auf
--- verschiedenen Oberflächen bleiben getrennt (Schlüssel „<oberfläche>|<name>“).
local List = require("scripts.gui.common.list")
local Widgets = require("scripts.gui.common.widgets")
local Info = require("scripts.gui.manager.train-info")
local Filter = require("scripts.gui.manager.surface-filter")

local Tab = {}

--- Summe der Mengen einer Warenliste (zum Sortieren).
local function total(...)
  local sum = 0
  for i = 1, select("#", ...) do
    for _, amount in pairs(select(i, ...) or {}) do sum = sum + amount end
  end
  return sum
end

local COLUMNS = {
  { caption = { "utl-manager.col-composition" }, width = 150, desc_first = true,
    sort = function(train) return train.valid and #train.carriages or 0 end },
  { caption = { "utl-manager.col-status" }, width = 320 },
  { caption = { "utl-manager.col-cargo" }, width = 200, desc_first = true,
    sort = function(train) return train.valid and total((Info.cargo(train))) or 0 end },
}

function Tab.build(parent)
  local flow = parent.add({ type = "flow", direction = "horizontal" })
  flow.style.horizontal_spacing = 8
  flow.style.vertically_stretchable = true
  local left = flow.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  left.style.width = List.w(250)
  left.style.vertically_stretchable = true
  local list = left.add({ type = "list-box", tags = { utl_mgr = "depot_list" } })
  list.style.horizontally_stretchable = true
  list.style.vertically_stretchable = true
  local right = flow.add({ type = "flow", direction = "vertical" })
  right.style.horizontally_stretchable = true
  right.style.vertically_stretchable = true
  return { list = list, rows = List.build(right, COLUMNS), names = {} }
end

--- Depots nach Oberfläche und Namen gruppiert, mit ihren Zügen (Heimat-Depot = zuletzt geparkt).
local function collect(manager)
  local search = manager.search
  local groups, order = {}, {}
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if station.config.roles.depot and stop and stop.valid and Filter.match(manager, stop.surface_index, stop.force_index) then
      local name = stop.backer_name
      local key = stop.surface_index .. "|" .. name
      if not groups[key] and (search == "" or string.find(string.lower(name), search, 1, true)) then
        groups[key] = { key = key, name = name, surface = stop.surface_index, trains = {}, idle = 0 }
        order[#order + 1] = key
      end
    end
  end
  local home = storage.trains.home
  for id, entry in pairs(home) do
    if not entry.train.valid then
      home[id] = nil
    elseif Filter.train(manager, entry.train) then -- nur Züge des eigenen Teams (gleiche Depotnamen!)
      -- Oberfläche des Depots; ist die Haltestelle weg, die der Lok
      local stop, front = entry.stop, entry.train.front_stock
      local surface = stop and stop.valid and stop.surface_index or front and front.surface_index
      local group = surface and groups[surface .. "|" .. entry.depot]
      if group then
        group.trains[#group.trains + 1] = entry.train
        if storage.trains.by_id[id] then group.idle = group.idle + 1 end
      end
    end
  end
  table.sort(order, function(a, b)
    local ga, gb = groups[a], groups[b]
    if ga.name ~= gb.name then return ga.name < gb.name end
    return ga.surface < gb.surface
  end)
  return groups, order
end

local function fill(row, train)
  local composition = List.cell(row, COLUMNS[1].width, {
    type = "label",
    style = "clickable_label",
    caption = Info.composition(train),
    tooltip = { "utl-manager.goto-train", train.id },
    tags = { utl_mgr = "follow", train_id = train.id },
  })
  composition.style.font = "default-bold"

  local heading, place = Info.status(train)
  local status = List.cell(row, COLUMNS[2].width, { type = "flow", direction = "vertical" })
  status.style.vertical_spacing = 0
  status.add({ type = "label", caption = heading })
  if place then List.station_label(status, COLUMNS[2].width, place, nil) end

  local cargo, planned = Info.cargo(train)
  local grid = Widgets.slot_grid(row, 4)
  Widgets.add_slots(grid, cargo, planned and "outgoing" or "cargo", planned and "utl-manager.cargo-planned" or nil, true)
end

function Tab.refresh(refs, manager)
  local groups, order = collect(manager)
  local list = refs.list
  local items = {}
  for i, key in ipairs(order) do
    local group = groups[key]
    items[i] = { "utl-manager.depot-entry", Filter.name(manager, group.name, group.surface), group.idle, #group.trains }
  end
  list.items = items
  refs.names = order
  if #order == 0 then
    manager.depot = nil
  elseif not groups[manager.depot or ""] then
    manager.depot = order[1]
  end
  for i, key in ipairs(order) do
    if key == manager.depot then list.selected_index = i end
  end

  local trains = {}
  for _, train in ipairs(manager.depot and groups[manager.depot].trains or {}) do
    -- Waren-Filter: nur Züge, die die Ware geladen oder geplant haben
    if not manager.ware_filter or (train.valid and Filter.ware(manager, (Info.cargo(train)))) then
      trains[#trains + 1] = train
    end
  end
  table.sort(trains, function(a, b) return a.id < b.id end)
  List.sync(refs.rows, trains, fill, COLUMNS)
end

--- Auswahl in der linken Liste.
function Tab.select(refs, manager, index)
  manager.depot = refs.names[index]
end

return Tab
