--- Time measurement (for /utl-perf and the load test): for the next N heartbeats every task and
--- every train event is measured with helpers.create_profiler and written to the log.
--- Without an active measurement this costs only one comparison.
local Perf = {}

function Perf.start(heartbeats)
  local hb = storage.heartbeat
  hb.profile_until = hb.count + heartbeats
end

function Perf.active()
  local hb = storage.heartbeat
  return hb.profile_until ~= nil and hb.count <= hb.profile_until
end

--- Run `fn(...)` and, while a measurement is running, log how long it took.
function Perf.measure(name, fn, ...)
  if not Perf.active() then
    fn(...)
    return
  end
  local profiler = helpers.create_profiler()
  fn(...)
  profiler.stop()
  log({ "", "[UTL][perf] tick ", game.tick, " ", name, ": ", profiler })
end

return Perf
