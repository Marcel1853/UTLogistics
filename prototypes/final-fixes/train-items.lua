-- Sorts all train items into the UTL tab – also those of other mods.
-- They are recognised by the type of the placed entity, not by name.
-- Setting "utl-item-group": auto (default) | utl | off – see settings/startup.lua.
local mode = settings.startup["utl-item-group"].value
if mode == "off" then return end

local C = require("prototypes.constants")
local GROUP = "utl-trains"
local ITEM_TYPES = { "item", "item-with-entity-data", "rail-planner" }

--- Tab and row an item is in right now.
local function place_of(item)
  local subgroup = item and data.raw["item-subgroup"][item.subgroup or ""]
  return subgroup and subgroup.group, subgroup and subgroup.name
end

-- entity type → row in the tab.
local SUBGROUP_BY_ENTITY_TYPE = {
  ["straight-rail"] = "utl-rails",
  ["curved-rail-a"] = "utl-rails",
  ["curved-rail-b"] = "utl-rails",
  ["half-diagonal-rail"] = "utl-rails",
  ["legacy-straight-rail"] = "utl-rails",
  ["legacy-curved-rail"] = "utl-rails",
  ["elevated-straight-rail"] = "utl-rails",
  ["elevated-curved-rail-a"] = "utl-rails",
  ["elevated-curved-rail-b"] = "utl-rails",
  ["elevated-half-diagonal-rail"] = "utl-rails",
  ["rail-ramp"] = "utl-rails",
  ["rail-support"] = "utl-rails",
  ["rail-signal"] = "utl-rail-signals",
  ["rail-chain-signal"] = "utl-rail-signals",
  ["train-stop"] = "utl-train-stops",
  ["locomotive"] = "utl-locomotives",
  ["cargo-wagon"] = "utl-wagons",
  ["fluid-wagon"] = "utl-wagons",
  ["artillery-wagon"] = "utl-wagons",
  ["infinity-cargo-wagon"] = "utl-wagons",
}

-- entity name → row (build once, then only look up).
local subgroup_by_entity = {}
for entity_type, subgroup in pairs(SUBGROUP_BY_ENTITY_TYPE) do
  for name in pairs(data.raw[entity_type] or {}) do
    subgroup_by_entity[name] = subgroup
  end
end

-- Automatic: if the locomotive is already in a foreign tab (neither "Logistics" nor UTL), another
-- mod has a train tab of its own (e.g. Train Construction Site). Then do not move anything and
-- put the UTL items next to the train stops there – one tab instead of two competing ones.
if mode == "auto" then
  local loco = data.raw["item-with-entity-data"]["locomotive"] or data.raw["item"]["locomotive"]
  local foreign = place_of(loco)
  if foreign and foreign ~= "logistics" and foreign ~= GROUP then
    local stop_group, stop_subgroup = place_of(data.raw["item"]["train-stop"])
    local _, loco_subgroup = place_of(loco)
    local target = stop_group == foreign and stop_subgroup or loco_subgroup
    local ours = {}
    for name, subgroup in pairs(data.raw["item-subgroup"]) do
      if subgroup.group == GROUP then ours[name] = true end
    end
    -- take everything in UTL rows and all own UTL items (combinators, port …) along
    for _, item_type in ipairs(ITEM_TYPES) do
      for name, item in pairs(data.raw[item_type] or {}) do
        if (item.subgroup and ours[item.subgroup]) or (string.sub(name, 1, 4) == "utl-" and not item.hidden) then
          item.subgroup = target
        end
      end
    end
    for _, recipe in pairs(data.raw["recipe"]) do
      if recipe.subgroup and ours[recipe.subgroup] then recipe.subgroup = target end
    end
    -- Also add train items that the foreign tab does not take along (e.g. elevated rail ramp and support):
    -- rail-like ones to the rails, the rest to the train stops
    local _, rail_subgroup = place_of(data.raw["rail-planner"]["rail"])
    for _, item_type in ipairs(ITEM_TYPES) do
      for _, item in pairs(data.raw[item_type] or {}) do
        local kind = item.place_result and subgroup_by_entity[item.place_result]
        if kind and not item.hidden and not item.parameter and place_of(item) ~= foreign then
          item.subgroup = (kind == "utl-rails" and rail_subgroup) or target
        end
      end
    end
    -- remove the UTL tab if nothing is left in it
    local used = false
    for _, prototypes in pairs(data.raw) do
      for _, prototype in pairs(prototypes) do
        if type(prototype) == "table" and prototype.subgroup and ours[prototype.subgroup] then used = true end
      end
    end
    if not used then
      for name in pairs(ours) do data.raw["item-subgroup"][name] = nil end
      data.raw["item-group"][GROUP] = nil
    end
    log('UTL: train tab "' .. foreign .. '" of another mod found – UTL items go to "' .. tostring(target)
      .. '", UTL tab ' .. (used and "stays" or "removed"))
    return
  end
end

-- Train control that is not a train type (own entities and fixed identifiers from other mods).
local TRAIN_CIRCUITS = {
  C.station_combinator,
  C.network_combinator,
  "ltn-combinator",
  "smart-train-combinator", "stc-multi", "stc2-buffer-probe", "stc-typed-probe",
}
for _, name in ipairs(TRAIN_CIRCUITS) do
  subgroup_by_entity[name] = "utl-train-circuits"
end

local moved = {} -- [item-name] = subgroup
local was = {}   -- [item-name] = row before the move (for recipes that follow their item)
for _, item_type in ipairs(ITEM_TYPES) do
  for name, item in pairs(data.raw[item_type] or {}) do
    local place_result = item.place_result
    local subgroup = place_result and subgroup_by_entity[place_result]
    if not subgroup and item_type == "rail-planner" then subgroup = "utl-rails" end
    if subgroup and not item.hidden and not item.parameter then
      was[name] = item.subgroup
      item.subgroup = subgroup
      moved[name] = subgroup
    end
  end
end

-- Move whole rows of other mods – but only if they contain **only** train items
-- (e.g. train factories, Train Construction Site). Deciding by name ("train"/"rail") would
-- also tear mixed rows of other mods out of their tab.
local in_subgroup, train_in_subgroup = {}, {}
for _, item_type in ipairs(ITEM_TYPES) do
  for name, item in pairs(data.raw[item_type] or {}) do
    local group = item.subgroup
    if group and not item.hidden and not item.parameter then
      in_subgroup[group] = (in_subgroup[group] or 0) + 1
      local place_result = item.place_result
      if (place_result and subgroup_by_entity[place_result]) or item_type == "rail-planner" or moved[name] then
        train_in_subgroup[group] = (train_in_subgroup[group] or 0) + 1
      end
    end
  end
end
local KEEP_GROUPS = { signals = true, environment = true, effects = true, other = true, [GROUP] = true }
for name, subgroup in pairs(data.raw["item-subgroup"]) do
  local total, trains = in_subgroup[name] or 0, train_in_subgroup[name] or 0
  if total > 0 and trains == total and not KEEP_GROUPS[subgroup.group] then
    subgroup.group = GROUP
    subgroup.order = "z-" .. (subgroup.order or name)
  end
end

-- Also move recipes with a fixed row (otherwise they stay in the old tab) – but
-- only if they were in the same row as their item. Recipes that another mod deliberately puts into a
-- row of their own stay there: Voidcraft e.g. builds a copy of every own recipe in the
-- row "<row>-qual" and creates these rows only for its own ones ("utl-rails-qual" would not exist).
for _, recipe in pairs(data.raw["recipe"]) do
  if recipe.subgroup and recipe.results then
    local main = recipe.main_product or (#recipe.results == 1 and recipe.results[1].name)
    if main and moved[main] and recipe.subgroup == was[main] then recipe.subgroup = moved[main] end
  end
end
