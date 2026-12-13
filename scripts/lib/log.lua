--- Logging to factorio-current.log. Debug output only with the setting "utl-debug-log".
local Config = require("scripts.core.config")

local Log = {}

function Log.info(message)
  log("[UTL] " .. message)
end

--- Is the debug log on? Ask first in places that run often, so that the text is not even
--- built without debug.
function Log.on()
  local cfg = Config.get()
  return cfg ~= nil and cfg.debug_log == true
end

function Log.debug(message)
  if Log.on() then
    log("[UTL][debug] " .. message)
  end
end

-- Keys already reported (only for the log, not in storage: does not affect the game)
local said = {}

--- Debug message only once per key (e.g. per train stop), so that the log does not fill up.
function Log.debug_once(key, message)
  if said[key] or not Log.on() then return end
  said[key] = true
  log("[UTL][debug] " .. message)
end

--- Name of a train stop for the log (also invalid or nil).
function Log.stop_name(stop)
  if not (stop and stop.valid) then return "(invalid)" end
  return '"' .. stop.backer_name .. '" (' .. stop.unit_number .. ")"
end

return Log
