--- Cache of the map settings, so that the hot path does not query
--- `settings.global[...]` all the time.
---
--- Map values changed in the UTL Manager ("Settings" tab) are stored in
--- `storage.map_config[name]` and replace the menu value. UTL deliberately does not write to
--- `settings.global`: the game reports such changes without a player, and some mods crash on that
--- (e.g. Modlist UI). If someone changes the same value in the settings menu, the menu wins
--- again (events.lua then deletes the manager value).
local Config = {}

-- setting → key in the cache
Config.KEYS = {
  ["utl-heartbeat-interval"] = "heartbeat_interval",
  ["utl-station-batch-size"] = "station_batch_size",
  ["utl-max-deliveries-per-cycle"] = "max_deliveries",
  ["utl-fuel-threshold"] = "fuel_threshold",
  ["utl-fuel-minimum"] = "fuel_minimum",
  ["utl-fuel-target"] = "fuel_target",
  ["utl-chaining"] = "chaining",
  ["utl-wagon-filters"] = "wagon_filters",
  ["utl-station-output"] = "station_output",
  ["utl-research-required"] = "research_required",
  ["utl-alert-no-train-minutes"] = "alert_no_train_minutes",
  ["utl-stuck-minutes"] = "stuck_minutes",
  ["utl-uneven-alert"] = "uneven_alert",
  ["utl-default-provide-threshold"] = "default_provide_threshold",
  ["utl-default-request-threshold"] = "default_request_threshold",
  ["utl-load-timeout"] = "load_timeout",
  ["utl-unload-timeout"] = "unload_timeout",
  ["utl-timeout-mode"] = "timeout_mode",
  ["utl-top-up"] = "top_up",
  ["utl-trim-load"] = "trim_load",
  ["utl-multi-pickup"] = "multi_pickup",
  ["utl-min-load-percent"] = "min_load_percent",
  ["utl-multi-pickup-detour"] = "multi_pickup_detour",
  ["utl-cleanup-offer"] = "cleanup_offer",
  ["utl-storage"] = "storage_enabled",
  ["utl-leader-inactive-days"] = "leader_inactive_days",
  ["utl-debug-log"] = "debug_log",
  ["utl-status-color-incoming"] = "status_color_incoming",
  ["utl-status-color-stopped"] = "status_color_stopped",
  ["utl-status-color-depot"] = "status_color_depot",
  ["utl-status-color-idle"] = "status_color_idle",
  ["utl-status-color-off"] = "status_color_off",
}

-- Whoever has to react to changed values (e.g. register the interval again) subscribes here.
local listeners = {}

--- Call `fn(setting_name)` after every change (menu or manager).
function Config.listen(fn)
  listeners[#listeners + 1] = fn
end

function Config.refresh()
  local s, own = settings.global, storage.map_config or {}
  local cfg = {}
  for name, key in pairs(Config.KEYS) do
    local value = own[name]
    if value == nil then value = s[name].value end
    cfg[key] = value
  end
  storage.cfg = cfg
end

--- Effective value of a setting (manager value or menu value).
function Config.value(name)
  local own = storage.map_config and storage.map_config[name]
  if own ~= nil then return own end
  return settings.global[name].value
end

--- Has the manager overridden this value?
function Config.is_own(name)
  return storage.map_config ~= nil and storage.map_config[name] ~= nil
end

--- Set a map value from the manager (nil = back to the menu value) and notify everyone involved.
function Config.set(name, value)
  storage.map_config = storage.map_config or {}
  if value == settings.global[name].value then value = nil end -- same as the menu: nothing to remember
  storage.map_config[name] = value
  Config.refresh()
  Config.changed(name)
end

--- Notify the subscribed modules after a change (menu or manager).
function Config.changed(name)
  for i = 1, #listeners do listeners[i](name) end
end

--- Read only, also allowed in on_load.
function Config.get()
  return storage.cfg
end

return Config
