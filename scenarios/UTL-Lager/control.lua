--- Scenario "UTL-Lager": shows the features from 0.0.8 on a circular track with two trains – storage
--- (minimum/maximum), loading and unloading at the same station and "cleanup gives back". Everything runs
--- at the same time; the explanation window looks at one part at a time, a button switches to the next.
--- Only copper workshop A is controlled: so that leftovers arrive at the cleanup, the scenario fills
--- its chest while a train is on its way there (the window says so too) and empties it again
--- 20 s after departure – the workshop "uses up" its copper.
local World = require("__UTLogistics__/scenarios/UTL-Lager/world")
local Panel = require("__UTLogistics__/scenarios/UTL-Lager/panel")
local Examples = require("__UTLogistics__/scenarios/UTL-Lager/examples")
local Sandbox = require("__UTLogistics__/scripts/lib/sandbox")

local K = {
  provider = "65/3", workshop = "115/3", cleanup = "115/19", storage = "79/83",
  factory = "33/83", copper_a = "33/99", copper_b = "83/99",
}

local function place(player)
  local st = storage.lager
  if not st then return end
  local surface = st.made.surface
  player.teleport(surface.find_non_colliding_position("character", st.made.start, 20, 1) or st.made.start, surface)
  player.cheat_mode = true
  Panel.create(player)
end

local function setup()
  script.on_nth_tick(1, nil)
  local force = game.forces["player"]
  force.research_all_technologies()
  for name, value in pairs({ ["utl-storage"] = true, ["utl-cleanup-offer"] = true, ["utl-timeout-mode"] = "or",
    ["utl-load-timeout"] = 10, ["utl-unload-timeout"] = 5 }) do
    remote.call("utl", "set_map_config", name, value)
  end
  local made = World.build()
  storage.lager = {
    made = made, chapter = 1, wired = false, provoked = {}, seen = {}, at_cleanup = {},
    counts = { into = 0, out = 0, workshop = 0, rest = 0, returned = 0 },
    ex = Examples.build(made.surface, force),
  }
  force.chart(made.surface, { { -8, -8 }, { 160, 300 } }) -- circular track and example lines
  log("[LAGER] gebaut")
  for _, player in pairs(game.players) do place(player) end
end

--- While a train brings copper from the provider to copper workshop A: fill its chest so far
--- that only half of the cargo fits in. Only as long as the cleanup has little copper.
local function provoke_rest(st, d)
  local u = st.made.units
  if d.requester ~= u[K.copper_a] or d.provider ~= u[K.provider] or d.state ~= "to_requester" or st.provoked[d.id] then return end
  st.provoked[d.id] = true
  if World.stock(st.made.bays.cleanup, "copper-plate") >= 200 then return end
  local bay = st.made.bays.copper_a
  local load = d.manifest[World.COPPER] or 0
  local fill = World.COPPER_A - World.stock(bay, "copper-plate") - math.floor(load / 2)
  if fill > 0 and bay.chests[1].valid then
    bay.chests[1].insert({ name = "copper-plate", count = fill })
    st.filled = d.id
  end
end

local function front(train_id)
  local train = train_id and game.train_manager.get_train_by_id(train_id)
  return train and train.valid and train.front_stock or nil
end

--- Empty the chest of copper workshop A, 20 s after no train is working for it any more.
local function consume_a(st, active)
  local chest = st.made.bays.copper_a.chests[1]
  if active or not chest.valid or chest.get_item_count("copper-plate") == 0 then
    st.clear_a = nil
  elseif not st.clear_a then
    st.clear_a = game.tick + 20 * 60
  elseif game.tick >= st.clear_a then
    chest.clear_items_inside()
    st.clear_a = nil
  end
end

-- once per second: wire the outputs, classify the deliveries, feed the window
local function tick()
  local st = storage.lager
  if not st then return end
  local made, u = st.made, st.made.units
  if not st.wired then st.wired = World.wire(made) end
  if st.ex and not st.ex_wired then st.ex_wired = Examples.wire(st.ex) end

  local by = {}
  local list = remote.call("utl", "get_deliveries") --[[@as table]]
  for _, d in pairs(list) do
    provoke_rest(st, d)
    local kind = d.requester == u[K.storage] and "into"
      or d.provider == u[K.storage] and "out"
      or d.provider == u[K.cleanup] and "returned"
      or (d.provider == u[K.provider] and d.requester == u[K.workshop]) and "workshop"
      or d.requester == u[K.copper_a] and "copper_a"
      or nil
    if kind then
      by[kind] = d
      if not st.seen[d.id] and st.counts[kind] then
        st.seen[d.id] = true
        st.counts[kind] = st.counts[kind] + 1
        if st.counts[kind] == 1 then log(("[LAGER] erstes %s: %s -> %s nach %d s"):format(kind, d.from, d.to, math.floor(game.tick / 60))) end
      end
    end
  end

  consume_a(st, by.copper_a ~= nil)

  -- trains with leftovers at the cleanup (emptying is not a job, so recognise it by the train stop)
  local rest_train
  for _, train in pairs(made.trains) do
    if train.valid then
      local here = train.station and train.station.valid and train.station.backer_name == "Cleanup"
      local loading = by.returned and by.returned.train_id == train.id
      if here and not loading then
        rest_train = train
        if not st.at_cleanup[train.id] then
          st.at_cleanup[train.id] = true
          st.counts.rest = st.counts.rest + 1
          if st.counts.rest == 1 then log(("[LAGER] erster Rest am Cleanup nach %d s"):format(math.floor(game.tick / 60))) end
        end
      elseif not here then
        st.at_cleanup[train.id] = nil
      end
    end
  end

  Panel.refresh_all({
    out_to_workshop = by.out ~= nil and by.out.requester == u[K.workshop],
    by = by, rest_train = rest_train and rest_train.front_stock, counts = st.counts,
    front = front, filled = st.filled,
    storage_stock = World.stock(made.bays.storage, "iron-plate"),
    cleanup_stock = World.stock(made.bays.cleanup, "copper-plate"),
    stops = { storage = made.stops[K.storage], cleanup = made.stops[K.cleanup] },
    -- camera target in the part "Loading and unloading": a loading inserter at the storage or the cleanup
    sets = { storage = made.bays.storage.loaders[1], cleanup = made.bays.cleanup.loaders[1] },
    -- example lines (missing in games started before the examples existed)
    examples = st.ex and Examples.tick(st.ex, list) or nil,
  })
end

-- mod update: research new technologies as well, all players in cheat mode
script.on_configuration_changed(Sandbox.refresh)
script.on_init(function() script.on_nth_tick(1, setup) end)
script.on_load(function()
  if not storage.lager then script.on_nth_tick(1, setup) end
end)
script.on_nth_tick(60, tick)

script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player then place(player) end
end)

script.on_event(defines.events.on_gui_click, function(event)
  if storage.lager and Panel.on_click(event) then
    storage.lager.chapter = storage.lager.chapter % Panel.CHAPTER_COUNT + 1
    Panel.refresh_all()
  end
end)
