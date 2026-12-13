--- Central event dispatch. Modules register handlers with `Events.on`,
--- `Events.register` binds everything to `script` exactly once at the end.
local State = require("scripts.core.state")
local Config = require("scripts.core.config")
local Heartbeat = require("scripts.core.heartbeat")

local Events = {}

local handlers = {} -- [event_id] = { fn, ... }
local config_changed = {} -- additional handlers for on_configuration_changed
local filters = {}  -- [event_id] = filter list (optional)
local starters = {} -- run at the end of on_init and on_load (e.g. subscribe to events of other mods)
local initers = {} -- run only in on_init (after State/Config)

--- Registers a handler. Filters are merged.
function Events.on(event_id, fn, filter)
  local list = handlers[event_id]
  if not list then
    list = {}
    handlers[event_id] = list
  end
  list[#list + 1] = fn
  if filter then
    local merged = filters[event_id] or {}
    for _, f in ipairs(filter) do merged[#merged + 1] = f end
    filters[event_id] = merged
  end
end

--- Runs at the end of on_init and on_load: for registrations that only work at runtime – such as
--- event IDs that another mod returns via remote.call. Must not change `storage` (on_load).
function Events.on_start(fn)
  starters[#starters + 1] = fn
end

--- Module handler for on_init only (after State/Config), e.g. to pick up entities that already exist.
function Events.on_init(fn)
  initers[#initers + 1] = fn
end

--- Module handlers for on_configuration_changed (run after State/Config).
function Events.on_configuration_changed(fn)
  config_changed[#config_changed + 1] = fn
end

local function on_init()
  State.init()
  Config.refresh()
  for i = 1, #initers do initers[i]() end
  Heartbeat.update_registration()
  for i = 1, #starters do starters[i]() end
end

local function on_load()
  Heartbeat.update_registration()
  for i = 1, #starters do starters[i]() end
end

-- One-time data changes are Lua migrations in migrations/ (they run before this).
local function on_configuration_changed(data)
  State.init()
  Config.refresh()
  for i = 1, #config_changed do config_changed[i](data) end
  Heartbeat.update_registration()
end

-- Register the interval again when a map value changes (menu or UTL Manager)
Config.listen(function() Heartbeat.update_registration() end)

local function on_setting_changed(event)
  if event.setting:sub(1, 4) ~= "utl-" then return end
  -- Changed in the settings menu: the menu wins, a manager value for this setting is dropped
  if event.player_index and storage.map_config then storage.map_config[event.setting] = nil end
  Config.refresh()
  Config.changed(event.setting)
end

function Events.register()
  script.on_init(on_init)
  script.on_load(on_load)
  script.on_configuration_changed(on_configuration_changed)
  Events.on(defines.events.on_runtime_mod_setting_changed, on_setting_changed)

  for event_id, list in pairs(handlers) do
    local handler
    if #list == 1 then
      handler = list[1]
    else
      handler = function(event)
        for i = 1, #list do list[i](event) end
      end
    end
    script.on_event(event_id, handler, filters[event_id])
  end
end

return Events
