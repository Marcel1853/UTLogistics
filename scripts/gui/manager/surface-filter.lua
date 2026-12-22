--- Planet selection of the UTL Manager: "Automatic" (the surface where the player is or
--- which they are looking at), "All" or a specific surface. Only surfaces with UTL stations
--- are offered – that excludes space platforms, and planets of other mods are added by themselves.
--- The selection only exists with Space Age; without it the manager shows everything, but depots of the
--- same name on different surfaces stay separate (with the surface name).
local Util = require("scripts.lib.util")

local Filter = {}

local AUTO, ALL = "auto", "all"

--- Train stop or combinator of a station (for surface and team).
local function entity_of(station)
  local stop, entity = station.stop, station.entity
  if stop and stop.valid then return stop end
  return entity and entity.valid and entity or nil
end

--- Surface and team (force) of a station; nil if nothing valid is left.
function Filter.place_of(station)
  local e = entity_of(station)
  if e then return e.surface_index, e.force_index end
  return nil, nil
end

--- Surfaces with UTL stations of the team `force_index`, sorted by index (Nauvis first).
function Filter.used(force_index)
  local set, list = {}, {}
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if stop and stop.valid and stop.force_index == force_index and not set[stop.surface_index] then
      set[stop.surface_index] = true
      list[#list + 1] = stop.surface_index
    end
  end
  table.sort(list)
  return list
end

--- Translated name of a surface (planet, otherwise the surface name).
function Filter.label(surface_index)
  local surface = game.surfaces[surface_index]
  if not surface then return "?" end
  local planet = surface.planet
  if planet then return planet.prototype.localised_name end
  return surface.localised_name or surface.name
end

--- Offer the selection? Only with Space Age.
function Filter.visible()
  return script.active_mods["space-age"] ~= nil
end

local function prefs(player_index)
  storage.manager_prefs[player_index] = storage.manager_prefs[player_index] or { surface = AUTO }
  return storage.manager_prefs[player_index]
end
Filter.prefs = prefs -- also for tabs, item filter and search (window.lua)

--- Determine the selected surface for this pass: `manager.surface` (nil = all) and
--- `manager.several` (show the planet in the list as well). Synchronises the drop-down.
function Filter.apply(manager, dropdown)
  local player = game.get_player(manager.player_index)
  -- Everyone only sees their own team (stations, trains, deliveries, warnings)
  manager.force = player and player.force_index or nil
  local used = Filter.used(manager.force)
  local shown = Filter.visible()
  local choice = shown and prefs(manager.player_index).surface or ALL

  -- "Automatic" always shows the planet the player is on – even if there is no UTL station there
  -- yet (then the manager is simply empty instead of showing another planet).
  local surface = nil
  if choice == AUTO then
    surface = player and player.surface_index or nil
  elseif choice ~= ALL then
    surface = game.surfaces[choice] and choice or nil
  end
  manager.surface = surface
  manager.several = surface == nil and #used > 1
  -- an explicitly chosen planet stays in the list even if there is no station there any more
  if type(choice) == "number" and surface then
    local listed = false
    for _, index in ipairs(used) do listed = listed or index == choice end
    if not listed then used[#used + 1] = choice end
  end

  if dropdown and dropdown.valid then
    dropdown.visible = shown
    if shown then
      local items, values, selected = { { "utl-manager.surface-auto" }, { "utl-manager.surface-all" } }, { AUTO, ALL }, 1
      for _, index in ipairs(used) do
        items[#items + 1] = Filter.label(index)
        values[#values + 1] = index
      end
      for i, value in ipairs(values) do
        if value == choice then selected = i end
      end
      -- Only set it again when surfaces were added/removed – otherwise an open list would
      -- close on every automatic refresh.
      local old = manager.surface_values
      local same = old and #old == #values
      for i = 1, same and #values or 0 do
        if old[i] ~= values[i] then same = false end
      end
      if not same then
        dropdown.items = items
        manager.surface_values = values
      end
      if dropdown.selected_index ~= selected then dropdown.selected_index = selected end
    end
  end
end

--- Take over the selection from the list (index of the chosen entry).
function Filter.choose(manager, index)
  local value = manager.surface_values and manager.surface_values[index]
  if value ~= nil then prefs(manager.player_index).surface = value end
end

--- Does the selection follow the player ("Automatic")?
function Filter.follows_player(player_index)
  local p = storage.manager_prefs[player_index]
  return p == nil or p.surface == AUTO
end

--- Does something on this surface and of this team belong in the display? `force_index` nil
--- (older entries without a team) counts as matching.
function Filter.match(manager, surface_index, force_index)
  if force_index and manager.force and force_index ~= manager.force then return false end
  return manager.surface == nil or manager.surface == surface_index
end

--- Station in the display?
function Filter.station(manager, station)
  local surface, force = Filter.place_of(station)
  return surface ~= nil and Filter.match(manager, surface, force)
end

--- Train (locomotive) in the display?
function Filter.train(manager, train)
  local front = train and train.valid and train.front_stock
  return front ~= nil and Filter.match(manager, front.surface_index, front.force_index)
end

--- Item filter (button in the title bar): `manager.ware_filter` = "kind|name" or nil.
--- Quality does not count – "Iron plate" finds all qualities. Does the key "kind|name|quality" match?
function Filter.ware_key(manager, key)
  local ware = manager.ware_filter
  if not ware then return true end
  local kind, name = Util.split_key(key)
  return kind ~= nil and kind .. "|" .. name == ware
end

--- Does one of the tables ([key] = amount) contain the filtered item? Always true without a filter.
function Filter.ware(manager, ...)
  if not manager.ware_filter then return true end
  for i = 1, select("#", ...) do
    local map = select(i, ...)
    if map then
      for key in pairs(map) do
        if Filter.ware_key(manager, key) then return true end
      end
    end
  end
  return false
end

--- "Name · Planet" if several surfaces are shown at the same time.
function Filter.name(manager, name, surface_index)
  if not manager.several or not surface_index then return name end
  return { "", name, "  · ", Filter.label(surface_index) }
end

return Filter
