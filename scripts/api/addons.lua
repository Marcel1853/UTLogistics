--- Registrations of other mods (add-ons): own roles, section in the station window, tab in the
--- manager. Stored in storage.addons; the add-on registers in on_init and (again) in
--- on_configuration_changed. If a mod is missing later, UTL cleans up here.
---
--- Callbacks go to the add-on via remote.call and run in pcall: an error in the add-on is
--- written to the log once, UTL continues without the callback instead of crashing.
local Log = require("scripts.lib.log")

local Addons = {}

-- base roles an add-on role may build on (nil = role of its own without dispatching)
Addons.BASES = { provider = true, requester = true, provider_requester = true, depot = true, fuel = true,
  cleanup = true, storage = true }

function Addons.data()
  local addons = storage.addons
  if not addons then
    addons = {}
    storage.addons = addons
  end
  addons.roles = addons.roles or {}   -- ["mod/name"] = role (see register_role)
  addons.sections = addons.sections or {} -- [mod] = { interface, build }
  addons.tabs = addons.tabs or {}     -- [mod] = { interface, build, caption }
  addons.filters = addons.filters or {} -- [mod] = { interface, build = filter function }
  return addons
end

--- Does the function `fn` exist in the interface `interface`?
function Addons.callable(interface, fn)
  local functions = type(interface) == "string" and remote.interfaces[interface]
  return functions ~= nil and functions ~= false and type(fn) == "string" and functions[fn] == true
end

-- errors already reported per mod + function (only for the log)
local reported = {}

--- Run a callback safely. Returns ok, result.
function Addons.call(mod, interface, fn, ...)
  if not Addons.callable(interface, fn) then return false, nil end
  local ok, result = pcall(remote.call, interface, fn, ...)
  if not ok then
    local key = mod .. "|" .. fn
    if not reported[key] then
      reported[key] = true
      Log.info('Add-on "' .. tostring(mod) .. '": error in ' .. interface .. "." .. fn .. " – " .. tostring(result))
    end
    return false, nil
  end
  return true, result
end

--- Role of an add-on (or nil). `key` = "mod/name".
function Addons.role(key)
  local addons = storage.addons
  return key and addons and addons.roles and addons.roles[key] or nil
end

--- All roles sorted (for the station window).
function Addons.role_list()
  local list = {}
  for key, role in pairs(Addons.data().roles) do list[#list + 1] = { key = key, role = role } end
  table.sort(list, function(a, b) return a.key < b.key end)
  return list
end

--- Register a role. `spec` = { mod, name, caption, tooltip, base, own_trains }. Returns true or
--- false and a reason.
function Addons.register_role(spec)
  if type(spec) ~= "table" or type(spec.mod) ~= "string" or type(spec.name) ~= "string" then return false, "bad-spec" end
  if not script.active_mods[spec.mod] then return false, "unknown-mod" end
  if spec.base ~= nil and not Addons.BASES[spec.base] then return false, "bad-base" end
  local key = spec.mod .. "/" .. spec.name
  Addons.data().roles[key] = {
    key = key,
    mod = spec.mod,
    name = spec.name,
    caption = spec.caption or spec.name,
    tooltip = spec.tooltip,
    base = spec.base,
    own_trains = spec.base == "depot" and spec.own_trains == true or nil,
  }
  return true
end

--- Register an entry (section or tab): { mod, interface, build, caption }.
local function register(kind, spec)
  if type(spec) ~= "table" or type(spec.mod) ~= "string" then return false, "bad-spec" end
  if not script.active_mods[spec.mod] then return false, "unknown-mod" end
  if not Addons.callable(spec.interface, spec.build) then return false, "unknown-function" end
  Addons.data()[kind][spec.mod] = { mod = spec.mod, interface = spec.interface, build = spec.build, caption = spec.caption }
  return true
end

function Addons.register_section(spec) return register("sections", spec) end
function Addons.register_tab(spec) return register("tabs", spec) end

--- Train filter: { mod, interface, filter }; stored internally under `build` like the other entries.
function Addons.register_filter(spec)
  if type(spec) ~= "table" then return false, "bad-spec" end
  return register("filters", { mod = spec.mod, interface = spec.interface, build = spec.filter })
end

--- Sorted list of the entries of one kind ("sections" or "tabs").
function Addons.list(kind)
  local list = {}
  for _, entry in pairs(Addons.data()[kind]) do list[#list + 1] = entry end
  table.sort(list, function(a, b) return a.mod < b.mod end)
  return list
end

--- Remove everything of mods that are no longer active. Returns the set of removed roles.
function Addons.forget_missing()
  local addons = Addons.data()
  local gone = {}
  for key, role in pairs(addons.roles) do
    if not script.active_mods[role.mod] then
      addons.roles[key] = nil
      gone[key] = true
    end
  end
  for _, kind in ipairs({ "sections", "tabs", "filters" }) do
    for mod in pairs(addons[kind]) do
      if not script.active_mods[mod] then addons[kind][mod] = nil end
    end
  end
  return gone
end

return Addons
