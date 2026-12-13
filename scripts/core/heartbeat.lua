--- The only periodic interval of the mod (no on_tick).
--- Tasks register themselves on load with their own interval and bring their
--- own work budget. It is only registered while there is work to do.
local Config = require("scripts.core.config")
local Perf = require("scripts.core.perf")

local Heartbeat = {}

local tasks = {}
local registered_interval = nil -- local only, derived from storage

--- Registers a task. `every` = it runs every this many heartbeats; `offset` (optional)
--- shifts it, so that tasks with the same interval do not all land in the same run.
function Heartbeat.add_task(name, every, fn, offset)
  tasks[#tasks + 1] = { name = name, every = every, fn = fn, offset = offset or 0 }
end

local function tick()
  local hb = storage.heartbeat
  local count = hb.count + 1
  hb.count = count
  for i = 1, #tasks do
    local task = tasks[i]
    if (count + task.offset) % task.every == 0 then
      Perf.measure(task.name, task.fn)
    end
  end
end

--- Is there anything to do right now? Without stations, deliveries and network combinators the heartbeat sleeps.
function Heartbeat.is_needed()
  return storage.stations.count > 0 or storage.deliveries.count > 0
    or (storage.readouts ~= nil and storage.readouts.count > 0)
end

--- Registers the interval to match storage. May also run in on_load.
function Heartbeat.update_registration()
  local cfg = Config.get()
  local wanted = (cfg and Heartbeat.is_needed()) and cfg.heartbeat_interval or nil
  if wanted == registered_interval then return end
  if registered_interval then
    script.on_nth_tick(registered_interval, nil)
  end
  if wanted then
    script.on_nth_tick(wanted, tick)
  end
  registered_interval = wanted
end

function Heartbeat.registered_interval()
  return registered_interval
end

return Heartbeat
