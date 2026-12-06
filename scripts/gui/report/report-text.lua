--- Fenster „Fehler melden“, Schritt 3: der Bericht als Text (Markdown, englisch – er geht an GitHub). Nur was der
--- Spieler angehakt hat; keine Spielernamen, keine Pfade. Warnungen erscheinen mit ihrem Schlüssel (ohne
--- Übersetzung, die gibt es im Skript nicht als Text).
local Config = require("scripts.core.config")
local Why = require("scripts.dispatcher.why")

local Text = {}

Text.OPTIONS = { "mods", "settings", "counters", "waiting", "alerts" }

local function sorted_keys(map)
  local keys = {}
  for key in pairs(map) do keys[#keys + 1] = key end
  table.sort(keys)
  return keys
end

local function changed_settings(lines)
  local any = false
  for _, name in ipairs(sorted_keys(prototypes.mod_setting)) do
    local proto = prototypes.mod_setting[name]
    if proto.mod == script.mod_name and proto.setting_type ~= "runtime-per-user" then
      -- nur Einstellungen, die es in dieser Partie wirklich gibt (sonst wäre der Zugriff ein Fehler)
      local value
      if proto.setting_type == "startup" then
        value = settings.startup[name] and settings.startup[name].value
      elseif settings.global[name] then
        value = Config.value(name)
      end
      if value ~= nil and value ~= proto.default_value then
        lines[#lines + 1] = ("  - %s = %s (default %s)"):format(name, tostring(value), tostring(proto.default_value))
        any = true
      end
    end
  end
  if not any then lines[#lines + 1] = "  - all defaults" end
end

--- `options` = { mods = bool, … }, `force` = Team des Spielers.
function Text.build(options, force)
  local mods = script.active_mods
  local lines = {
    "### UTL report",
    "",
    "- UTL " .. tostring(mods[script.mod_name]),
    "- Factorio " .. tostring(mods.base),
    "- Space Age: " .. (mods["space-age"] and "yes" or "no"),
  }
  if options.mods then
    local list = {}
    for _, name in ipairs(sorted_keys(mods)) do list[#list + 1] = name .. " " .. mods[name] end
    lines[#lines + 1] = "- Mods (" .. #list .. "): " .. table.concat(list, ", ")
  end
  if options.settings then
    lines[#lines + 1] = "- Changed map/startup settings:"
    changed_settings(lines)
  end
  if options.counters then
    local free = 0
    for _, pool in pairs(storage.trains.idle) do free = free + table_size(pool) end
    lines[#lines + 1] = ("- Stations %d, UTL trains %d, in depot %d, free %d, deliveries %d, heartbeats %d"):format(
      storage.stations.count or 0, table_size(storage.trains.home or {}), storage.trains.count or 0, free,
      storage.deliveries.count or 0, storage.heartbeat.count or 0)
  end
  if options.waiting then
    local count = 0
    for unit, station in pairs(storage.stations.by_unit) do
      local stop = station.stop
      if stop and stop.valid and stop.force_index == force then
        for _, entry in ipairs(Why.list(station)) do
          if count == 0 then lines[#lines + 1] = "- Waiting requests:" end
          count = count + 1
          if count <= 15 then
            lines[#lines + 1] = ("  - %s (%d): %s %s %s %s %s"):format(stop.backer_name, unit, entry.key, entry.reason,
              tostring(entry.a or ""), tostring(entry.b or ""), tostring(entry.c or ""))
          end
        end
      end
    end
    if count == 0 then lines[#lines + 1] = "- Waiting requests: none" end
  end
  if options.alerts then
    local shown = 0
    for _, entry in ipairs(storage.alert_log or {}) do
      if entry.force == force then
        if shown == 0 then lines[#lines + 1] = "- Recent alerts:" end
        shown = shown + 1
        if shown > 10 then break end
        lines[#lines + 1] = ("  - %s ×%d, %d min ago"):format(tostring(entry.key), entry.count or 1,
          math.floor((game.tick - (entry.tick or game.tick)) / 3600))
      end
    end
    if shown == 0 then lines[#lines + 1] = "- Recent alerts: none" end
  end
  return table.concat(lines, "\n")
end

return Text
