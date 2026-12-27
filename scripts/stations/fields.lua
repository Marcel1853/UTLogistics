--- All numeric values of a station in one place: group, icon, default, limits.
--- Window, defaults, migration and remote API only read this list.
local Config = require("scripts.core.config")
local Util = require("scripts.lib.util")

local Fields = {}

--- Groups in display order. `visible(cfg)` decides whether the section appears. `options`: is in the
--- "Options" tab (gui/station/panel-options.lua) instead of with the values.
Fields.groups = {
  {
    name = "common",
    visible = function() return true end,
    fields = {
      { key = "min_train_length", signal = "utl-min-train-length", default = 0, min = 0 },
      { key = "max_train_length", signal = "utl-max-train-length", default = 0, min = 0 },
      { key = "max_trains", signal = "utl-max-trains", default = 0, min = 0 },
    },
  },
  {
    name = "options",
    options = true,
    visible = function() return true end,
    fields = {
      -- Position of the job/depot output (output-place.lua): radio buttons below the switch `output`
      { key = "output_place", signal = "utl-output-place", default = 1, min = 1, max = 3, below = "output" },
    },
    toggles = {
      -- at the depot the same switch is called "Depot output" (own entity, own signals)
      { key = "output", signal = "utl-station-output", setting = "station_output", research = "utl-loading-control",
        rebuild = true,
        depot = { label = "depot-output", signal = "utl-depot-output" } },
      -- job output: goods to unload also positive instead of negative (e.g. for inserter filters); only with the output, not at a depot
      { key = "output_positive", signal = "utl-output-positive", research = "utl-loading-control", needs = "output", no_depot = true },
      -- paused: no new deliveries from/to this station, trains of a paused depot stay where they are (GitHub #10)
      { key = "paused", signal = "utl-station-paused" },
    },
  },
  {
    name = "provider",
    visible = function(cfg) return cfg.roles.provider end,
    fields = {
      { key = "provide_threshold", signal = "utl-provide-threshold", setting = "default_provide_threshold", min = 1 },
      { key = "provide_stack_threshold", signal = "utl-provide-stack-threshold", default = 0, min = 0 },
      { key = "provide_priority", signal = "utl-provide-priority", default = 0 },
      { key = "locked_slots", signal = "utl-locked-slots", default = 0, min = 0 },
      -- own minimum load in % of the cargo space for trains that load here (0 = off); separate from the map value
      { key = "provide_min_load", signal = "utl-provide-min-load", default = 0, min = 0, max = 100 },
    },
    -- switches (yes/no) below the numbers of the same section
    toggles = {
      { key = "filter_load", signal = "utl-filter-load", setting = "wagon_filters", research = "utl-loading-control" },
    },
  },
  {
    name = "requester",
    visible = function(cfg) return cfg.roles.requester end,
    fields = {
      { key = "request_threshold", signal = "utl-request-threshold", setting = "default_request_threshold", min = 1 },
      { key = "request_stack_threshold", signal = "utl-request-stack-threshold", default = 0, min = 0 },
      { key = "request_priority", signal = "utl-request-priority", default = 0 },
      -- own minimum load in % of the cargo space for deliveries to here (0 = off); separate from the map value
      { key = "request_min_load", signal = "utl-request-min-load", default = 0, min = 0, max = 100 },
    },
  },
  {
    name = "fuel",
    visible = function(cfg) return cfg.roles.fuel end,
    fields = {},
    -- fuel station requests its own fuel (request slots) and/or provides fuel (GitHub #22);
    -- both off by default
    toggles = {
      { key = "fuel_request", signal = "utl-fuel-request", rebuild = true },
      { key = "fuel_provide", signal = "utl-fuel-provide", rebuild = true },
    },
  },
  {
    name = "depot",
    visible = function(cfg) return cfg.roles.depot end,
    fields = {
      { key = "depot_priority", signal = "utl-depot-priority", default = 0 },
    },
  },
}

Fields.by_key = {}
Fields.toggles = {}
for _, group in ipairs(Fields.groups) do
  for _, field in ipairs(group.fields) do Fields.by_key[field.key] = field end
  for _, toggle in ipairs(group.toggles or {}) do Fields.toggles[toggle.key] = toggle end
end

--- Default of a switch: the map setting, as long as the station does not say otherwise.
function Fields.toggle_default(toggle)
  if not toggle.setting then return false end
  local cfg = Config.get()
  return cfg and cfg[toggle.setting] == true
end

--- Default of a field (thresholds come from the map settings).
function Fields.default(field)
  if field.setting then return Config.get()[field.setting] end
  return field.default
end

--- Bring a value into the limits of the field – and into the signal range, because all fields end up as signals in
--- the settings combinator (also values from blueprint parameters and the remote interface).
function Fields.clamp(field, value)
  value = Util.clamp_signal(math.floor(value))
  if field.min and value < field.min then value = field.min end
  if field.max and value > field.max then value = field.max end
  return value
end

--- Fill missing fields with default values.
function Fields.fill(cfg)
  for key, field in pairs(Fields.by_key) do
    if cfg[key] == nil then cfg[key] = Fields.default(field) end
  end
  for key, toggle in pairs(Fields.toggles) do
    if cfg[key] == nil then cfg[key] = Fields.toggle_default(toggle) end
  end
  -- role "Active provider" (like the active provider chest): give everything away, even without a request
  if cfg.active_provider == nil then cfg.active_provider = false end
  cfg.requests = cfg.requests or {}       -- [slot] = { signal = SignalID, count = n }
  -- Slot numbers as numbers: through the blueprint string format (JSON) lists with gaps can come back
  -- with text keys ("3")
  local function numeric_keys(list)
    if type(list) ~= "table" then return end
    -- collect first, then rewrite: adding new keys during `pairs` aborts with "invalid key to 'next'"
    -- (GitHub issue #1: crash when a robot builds a copied UTL train stop)
    local moved = {}
    for key, value in pairs(list) do
      local n = type(key) == "string" and tonumber(key)
      if n then
        moved[n] = value
        list[key] = nil -- clearing an existing key is allowed during `pairs`
      end
    end
    for n, value in pairs(moved) do list[n] = value end
  end
  numeric_keys(cfg.requests)
  if cfg.storage then numeric_keys(cfg.storage.limits) end
  if cfg.cleanup then
    numeric_keys(cfg.cleanup.items)
    numeric_keys(cfg.cleanup.fluids)
  end
  cfg.request_map = cfg.request_map or {} -- [key] = amount (derived)
  -- Extra networks ("also in these networks"); empty = only the home network cfg.network
  -- Cleanup: what may be emptied here. Default: everything.
  cfg.cleanup = cfg.cleanup or { all_items = true, all_fluids = true, items = {}, fluids = {} }
  cfg.cleanup.items = cfg.cleanup.items or {}   -- [slot] = item name
  cfg.cleanup.fluids = cfg.cleanup.fluids or {} -- [slot] = fluid name
  -- Offer the contents again: false | "reserve" | "normal" | "first" (rank as provider)
  if cfg.cleanup.offer == nil then cfg.cleanup.offer = false end
  cfg.cleanup.offer_tier = cfg.cleanup.offer_tier or "reserve" -- remembered even when off
  -- Storage: minimum and maximum stock per item; accept leftover cargo like a cleanup
  cfg.storage = cfg.storage or {}
  cfg.storage.limits = cfg.storage.limits or {} -- [slot] = { signal = SignalID, min = n, max = n }
  if cfg.storage.accept_leftover == nil then cfg.storage.accept_leftover = true end
end

Fields.storage_slots = 20 -- maximum number; unlocked per force: Unlocks.storage_slots

--- Rank as provider: 2 = empty first, 1 = normal (every ordinary provider), 0 = reserve.
--- Compared before the provide priority. Active provider = "empty first" (like vanilla:
--- active chests are emptied before all others).
local OFFER_RANK = { first = 2, normal = 1, reserve = 0 }
function Fields.provider_rank(cfg)
  if cfg.mode == "cleanup" then return OFFER_RANK[cfg.cleanup and cfg.cleanup.offer] or 0 end
  if cfg.mode == "storage" then return 0 end -- more precisely per item: station.provide_rank (reader.lua)
  if Fields.is_active(cfg) then return 2 end
  return 1
end

--- Active provider? Only normal stations – a storage or cleanup would otherwise push cargo back
--- and forth between storages.
function Fields.is_active(cfg)
  return cfg.active_provider == true and cfg.mode == "station" and cfg.roles and cfg.roles.provider == true
end
Fields.RANK_RESERVE, Fields.RANK_NORMAL = 0, 1

Fields.cleanup_item_slots = 10
Fields.cleanup_fluid_slots = 5

--- Does a cleanup station accept this item? Second value: entered explicitly (not only via
--- "All items"/"All fluids") – such stations are preferred.
function Fields.cleanup_accepts(cfg, kind, name)
  local cleanup = cfg.cleanup
  if not cleanup then return true, false end
  for _, entry in pairs(kind == "fluid" and cleanup.fluids or cleanup.items) do
    if entry == name then return true, true end
  end
  if kind == "fluid" then return cleanup.all_fluids == true, false end
  return cleanup.all_items == true, false
end

return Fields
