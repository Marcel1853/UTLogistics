--- What the parameter planner can ask for, for which role it applies and how an answer gets into the
--- station settings.
local Fields = require("scripts.stations.fields")
local Requests = require("scripts.stations.requests")
local Settings = require("scripts.stations.settings-combinator")

local Ask = {}

-- Role numbers (settings-combinator.lua): 1 provider, 2 active provider, 3 requester,
-- 4 provider + requester, 5 depot, 6 fuel station, 7 cleanup, 8 storage, 9 active provider + requester
local PROVIDER = { [1] = true, [2] = true, [4] = true, [6] = true, [9] = true } -- fuel station: provide fuel
local REQUEST_SLOT = { [3] = true, [4] = true, [6] = true, [9] = true } -- fuel station: request fuel
local DEPOT = { [5] = true }
local FUEL = { [6] = true }
local CLEANUP = { [7] = true }
local STORAGE = { [8] = true }

Ask.CLEANUP_OFFER = { "off", "reserve", "normal", "first" }

--- Points that can be asked for, in display order. kind: role | network | request | number | toggle.
--- `roles` = only visible for these roles (nil = always).
Ask.list = {
  { key = "role", kind = "role", tab = "general" },
  { key = "network", kind = "network", tab = "general" },
  { key = "fuel_request", kind = "toggle", roles = FUEL, tab = "goods" },
  { key = "fuel_provide", kind = "toggle", roles = FUEL, tab = "goods" },
  { key = "request", kind = "request", roles = REQUEST_SLOT, tab = "goods" },
  { key = "min_train_length", kind = "number", tab = "general" },
  { key = "max_train_length", kind = "number", tab = "general" },
  { key = "max_trains", kind = "number", tab = "general" },
  { key = "provide_threshold", kind = "number", roles = PROVIDER, tab = "values", group = "provider" },
  { key = "provide_stack_threshold", kind = "number", roles = PROVIDER, tab = "values", group = "provider" },
  { key = "provide_priority", kind = "number", roles = PROVIDER, tab = "values", group = "provider" },
  { key = "locked_slots", kind = "number", roles = PROVIDER, tab = "values", group = "provider" },
  { key = "provide_min_load", kind = "number", roles = PROVIDER, tab = "values", group = "provider" },
  { key = "filter_load", kind = "toggle", roles = PROVIDER, tab = "values", group = "provider" },
  { key = "request_threshold", kind = "number", roles = REQUEST_SLOT, tab = "values", group = "requester" },
  { key = "request_stack_threshold", kind = "number", roles = REQUEST_SLOT, tab = "values", group = "requester" },
  { key = "request_priority", kind = "number", roles = REQUEST_SLOT, tab = "values", group = "requester" },
  { key = "request_min_load", kind = "number", roles = REQUEST_SLOT, tab = "values", group = "requester" },
  { key = "depot_priority", kind = "number", roles = DEPOT, tab = "values" },
  { key = "cleanup_all_items", kind = "toggle", roles = CLEANUP, tab = "goods" },
  { key = "cleanup_all_fluids", kind = "toggle", roles = CLEANUP, tab = "goods" },
  { key = "cleanup_offer", kind = "offer", roles = CLEANUP, tab = "goods" },
  { key = "cleanup_wares", kind = "wares", roles = CLEANUP, tab = "goods" },
  { key = "storage_limits", kind = "limits", roles = STORAGE, tab = "goods" },
  { key = "storage_leftover", kind = "toggle", roles = STORAGE, tab = "goods" },
  { key = "output", kind = "toggle", tab = "general" },
  { key = "paused", kind = "toggle", tab = "general" },
}
Ask.TABS = { "general", "goods", "values" }
Ask.by_key = {}
for _, entry in ipairs(Ask.list) do Ask.by_key[entry.key] = entry end

--- Does the point belong to the role `code`?
function Ask.relevant(key, code)
  local entry = Ask.by_key[key]
  return entry ~= nil and (entry.roles == nil or entry.roles[code] == true)
end

--- Current value from a setting (preset in the question window).
function Ask.current(cfg, key)
  local entry = Ask.by_key[key]
  if key == "role" then return Settings.role_code(cfg) end
  if key == "network" then return cfg.network or "default" end
  if key == "request" then
    -- all used request slots in order; placeholders (parameter-0 …) count as empty
    local rows = {}
    local by_slot = {}
    for key, r in pairs(cfg.requests or {}) do
      local n = tonumber(key)
      if n then by_slot[n] = r end -- also text keys ("3") from the blueprint string format
    end
    for slot = 1, Requests.slot_count do
      local r = by_slot[slot]
      local proto = r and r.signal and r.signal.type ~= "fluid" and prototypes.item[r.signal.name]
      if r and r.signal and not (proto and proto.parameter) then
        rows[#rows + 1] = { signal = r.signal, count = r.count }
      end
    end
    return rows
  end
  local cleanup = cfg.cleanup or {}
  if key == "cleanup_all_items" then return cleanup.all_items ~= false end
  if key == "cleanup_all_fluids" then return cleanup.all_fluids ~= false end
  if key == "cleanup_offer" then return cleanup.offer or "off" end
  if key == "cleanup_wares" then return { items = cleanup.items or {}, fluids = cleanup.fluids or {} } end
  if key == "storage_limits" then return (cfg.storage and cfg.storage.limits) or {} end
  if key == "storage_leftover" then return not (cfg.storage and cfg.storage.accept_leftover == false) end
  if entry and entry.kind == "toggle" then return cfg[key] == true end
  return cfg[key] or 0
end

--- Apply answers { [key] = value } to a setting (table, is modified).
function Ask.apply(cfg, answers)
  cfg.requests = cfg.requests or {}
  for key, value in pairs(answers) do
    local entry = Ask.by_key[key]
    if key == "role" then
      Settings.apply_role(cfg, value)
    elseif key == "network" then
      if type(value) == "string" and value ~= "" then cfg.network = value end
    elseif key == "request" then
      -- rows with an item go into the slots in order, the rest is cleared
      cfg.requests = {}
      local slot = 0
      for _, row in ipairs(value) do
        if row.signal and row.signal.name and slot < Requests.slot_count then
          slot = slot + 1
          cfg.requests[slot] = { signal = row.signal, count = math.max(0, row.count or 0) }
        end
      end
      Requests.rebuild_map(cfg)
    elseif key == "cleanup_all_items" or key == "cleanup_all_fluids" then
      cfg.cleanup = cfg.cleanup or {}
      cfg.cleanup[key == "cleanup_all_items" and "all_items" or "all_fluids"] = value == true
    elseif key == "cleanup_offer" then
      cfg.cleanup = cfg.cleanup or {}
      if value ~= "off" then cfg.cleanup.offer_tier = value end
      cfg.cleanup.offer = value ~= "off" and value or false
    elseif key == "cleanup_wares" then
      cfg.cleanup = cfg.cleanup or {}
      cfg.cleanup.items, cfg.cleanup.fluids = value.items, value.fluids
    elseif key == "storage_leftover" then
      cfg.storage = cfg.storage or {}
      cfg.storage.accept_leftover = value == true
    elseif key == "storage_limits" then
      cfg.storage = cfg.storage or {}
      cfg.storage.limits = value
    elseif entry and entry.kind == "toggle" then
      cfg[key] = value == true
    else
      local field = Fields.by_key[key]
      if field then cfg[key] = Fields.clamp(field, value) end
    end
  end
end

return Ask
