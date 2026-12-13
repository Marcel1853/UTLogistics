--- Headless load test: uses the code of the scenario "UTL-Lasttest" (scenarios/UTL-Lasttest/).
--- It is built in on_init (when the save is created); what is measured is the operation after that.
local Lasttest = require("__UTLogistics__/scenarios/UTL-Lasttest/lasttest")

-- time measurement of the UTL tasks: for the first N heartbeats …
local PROFILE = nil
-- … or from this tick on for 1200 heartbeats (steady operation). nil = off.
local PROFILE_AT = nil

script.on_init(function()
  Lasttest.setup()
  if PROFILE then remote.call("utl", "perf", PROFILE) end
end)

script.on_event(defines.events.on_train_changed_state, Lasttest.on_train_changed_state)

script.on_nth_tick(60, function(event)
  if PROFILE_AT and event.tick == PROFILE_AT then remote.call("utl", "perf", 1200) end
  Lasttest.on_nth_tick_60(event)
end)
