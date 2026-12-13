--- Warnings: Factorio alerts (bottom right, clickable, on the map),
--- each player can switch them off in three groups (Settings → Mod settings → Per player):
---   no_train  – demand and provider exist, but no suitable free train
---   cargo     – leftover cargo, missing amount at the provider, wagons loaded unevenly
---   train     – no path, no free depot, refuelling failed, delivery aborted, train is stuck
--- The same warning (key) at most every REPEAT_TICKS, so that nothing flickers or spams.
local PublicEvents = require("scripts.api.public-events")

local Alerts = {}

local REPEAT_TICKS = 600

local SETTINGS = {
  no_train = "utl-alerts-no-train",
  cargo = "utl-alerts-cargo",
  train = "utl-alerts-trains",
}

local ICONS = {
  no_train = { type = "virtual", name = "signal-hourglass" },
  cargo = { type = "virtual", name = "signal-trash-bin" },
  missing = { type = "virtual", name = "signal-alert" },
  no_path = { type = "virtual", name = "signal-no-entry" },
  fuel = { type = "virtual", name = "signal-fuel" },
  canceled = { type = "virtual", name = "signal-deny" },
  uneven = { type = "virtual", name = "signal-not-equal" },
  stuck = { type = "virtual", name = "signal-alert" },
}

--- Warning to all connected players of the force of `entity` who have not switched this group
--- off. `icon` = key from ICONS, `key` = key for the repeat lock.
function Alerts.raise(group, icon, entity, message, key)
  if not (entity and entity.valid) then return end
  local last = storage.alerts
  if key then
    local tick = last[key]
    if tick and game.tick - tick < REPEAT_TICKS then return end
    last[key] = game.tick
  end
  Alerts.log(group, icon, entity, message, key)
  PublicEvents.raise_data("on_alert", { group = group, icon = icon, entity = entity, message = message, key = key,
    force = entity.force.name, surface = entity.surface_index })
  local setting = SETTINGS[group]
  for _, player in pairs(entity.force.connected_players) do
    if player.mod_settings[setting].value then
      player.add_custom_alert(entity, ICONS[icon], message, true)
    end
  end
end

--- List for the manager tab "Alerts" (newest first, at most LOG_SIZE). Same key: move the
--- existing entry to the top and count it up instead of adding a new row.
local LOG_SIZE = 100

function Alerts.log(group, icon, entity, message, key)
  local list = storage.alert_log
  local entry
  if key then
    for i = 1, #list do
      if list[i].key == key then
        entry = table.remove(list, i)
        break
      end
    end
  end
  if entry then
    entry.count = entry.count + 1
    entry.message = message
  else
    entry = { key = key, group = group, icon = icon, message = message, count = 1 }
  end
  entry.tick = game.tick
  entry.entity = entity
  entry.surface = entity.surface_index
  entry.force = entity.force_index -- each team only sees its own warnings
  entry.position = entity.position
  table.insert(list, 1, entry)
  list[LOG_SIZE + 1] = nil
end

--- Sprite path of the icon of a warning (for the manager).
function Alerts.sprite(icon)
  local signal = ICONS[icon]
  return signal and ("virtual-signal/" .. signal.name) or "utility/warning_icon"
end

--- Display name of a train: name of the front locomotive, otherwise "Train <id>".
function Alerts.train_name(train)
  local front = train.valid and train.front_stock
  if front and front.backer_name and front.backer_name ~= "" then return front.backer_name end
  return { "utl-alert.train", train.valid and train.id or "?" }
end

--- Clean up the repeat locks (rare heartbeat task) so that storage does not grow.
function Alerts.cleanup()
  local now = game.tick
  for key, tick in pairs(storage.alerts) do
    if now - tick >= REPEAT_TICKS then storage.alerts[key] = nil end
  end
end

return Alerts
