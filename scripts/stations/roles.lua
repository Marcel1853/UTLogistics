--- Derives the roles that reader and dispatcher work with from mode + switches.
local Roles = {}

function Roles.derive(cfg)
  -- Role of an add-on that does not exist (any more) (blueprint from another save, mod
  -- removed): station without a task, its data in cfg.ext stays
  if cfg.addon_role then
    local known = storage.addons and storage.addons.roles
    if known and not known[cfg.addon_role] then
      cfg.addon_role = nil
      if cfg.mode == "addon" then cfg.mode, cfg.provide, cfg.request = "station", false, false end
    end
  end
  local station = cfg.mode == "station"
  local roles = cfg.roles or {}
  -- cleanup with "offer contents again" is a provider as well
  local offers = cfg.mode == "cleanup" and cfg.cleanup and cfg.cleanup.offer or false
  -- storage: accepts and gives away; with "accept leftover cargo" also a destination for leftover cargo
  local storage_mode = cfg.mode == "storage"
  roles.storage = storage_mode
  -- fuel station with "Provide fuel": other trains pick up fuel here (reader.lua: locomotive fuel only)
  roles.provider = (station and cfg.provide) or (offers and true) or storage_mode
    or (cfg.mode == "fuel" and cfg.fuel_provide == true)
  -- fuel station with "Request fuel": its request slots work like those of a requester
  roles.requester = (station and cfg.request) or storage_mode or (cfg.mode == "fuel" and cfg.fuel_request == true)
  roles.depot = cfg.mode == "depot"
  roles.addon = cfg.addon_role -- role of an add-on ("mod/name"), see Roles.apply_addon
  roles.fuel = cfg.mode == "fuel"
  roles.cleanup = cfg.mode == "cleanup" or (storage_mode and cfg.storage ~= nil and cfg.storage.accept_leftover == true)
  cfg.roles = roles
  return roles
end

--- Map the base role of an add-on role to the built-in switches. `base` nil = role of its own
--- (mode "addon"): UTL dispatches nothing there, it only reports arrival/departure.
local BASE = {
  provider = { mode = "station", provide = true },
  requester = { mode = "station", request = true },
  provider_requester = { mode = "station", provide = true, request = true },
  depot = { mode = "depot" },
  fuel = { mode = "fuel" },
  cleanup = { mode = "cleanup" },
  storage = { mode = "storage" },
}

--- Set the add-on role `key` (role from api/addons.lua: { key, base }), nil = back to "no task".
function Roles.apply_addon(cfg, role)
  local b = role and (BASE[role.base or ""] or { mode = "addon" }) or { mode = "station" }
  cfg.mode = b.mode
  cfg.provide = b.provide == true
  cfg.request = b.request == true
  cfg.active_provider = false
  cfg.addon_role = role and role.key or nil
  return Roles.derive(cfg)
end

return Roles
