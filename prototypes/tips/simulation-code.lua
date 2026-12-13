-- Init code of the Tips & tricks scenes (run as a console command in the simulation, with UTL
-- active). As texts so that tools/tipstest can run them in the same way. The parts are in
-- prototypes/tips/scenes/.
local P = require("__UTLogistics__/prototypes/tips/scenes/common")
local Links = require("__UTLogistics__/prototypes/tips/scenes/links")
local Manager = require("__UTLogistics__/prototypes/tips/scenes/manager")
local scene, window = P.scene, P.window
local SIMPLE, FUEL, CLEANUP, ROLES = P.SIMPLE, P.FUEL, P.CLEANUP, P.ROLES
local CLEANUP_RETURN = P.CLEANUP_RETURN
local REQUESTS, DEPOTS, COPY, ROLE_SIGNS = P.REQUESTS, P.DEPOTS, P.COPY, P.ROLE_SIGNS

-- display panels with explanations per scene: { x, y, locale key (utl-sign.*), icon }
local function signs(list)
  local out = {}
  for _, entry in ipairs(list) do
    out[#out + 1] = ("sign(%s, %s, %q, %s)"):format(entry[1], entry[2], entry[3],
      entry[4] or '{ type = "item", name = "utl-train-stop" }')
  end
  return table.concat(out, "\n")
end
local COMBINATOR = '{ type = "item", name = "utl-station-combinator" }'
local COMBINATOR_SIGNS = signs({ { 22, 8, "combinator-output", COMBINATOR }, { -16.5, -4.5, "combinator-input", COMBINATOR } })
local FUEL_SIGN = signs({ { 10, 9, "fuel", '{ type = "item", name = "coal" }' } })
local CLEANUP_ITEM = '{ type = "item", name = "copper-plate" }'

return {
  -- UTL train stops, real deliveries (and the next job right away)
  basic = scene({ SIMPLE, ROLE_SIGNS, "train(-8, 150)", "show()" }),
  -- plus the UTL panel at the requester (request, live items, on the way)
  stop_window = scene({ SIMPLE, "train(-8, 150)", window('remote.call("utl", "open_station", player.index, r_unit, nil, true)') }),
  -- normal train stops with a UTL station combinator (output → train stop, chests → input)
  combinator = scene({ vanilla = true, SIMPLE, COMBINATOR_SIGNS, "train(-8, 150)",
    window('remote.call("utl", "open_station", player.index, r_unit, nil, true)') }),
  -- all roles: depot, provider, requester, fuel station, cleanup
  roles = scene({ SIMPLE, FUEL, ROLES, ROLE_SIGNS, FUEL_SIGN, signs({ { 5, -4, "cleanup", CLEANUP_ITEM },
    { -13, -6, "roles-storage", '{ type = "item", name = "steel-chest" }' } }),
    "train(-8, 8)", "show()" }),
  -- target stock and two items in one train
  requests = scene({ REQUESTS, signs({ { -16.5, -4.5, "requests-target", CLEANUP_ITEM } }),
    "train(-8, 150)", window('remote.call("utl", "open_station", player.index, r_unit, nil, true)') }),
  -- "Values" tab at the provider
  values = scene({ SIMPLE, "train(-8, 150)", window('remote.call("utl", "open_station", player.index, p_unit, 2, true)') }),
  -- train at a train stop of the same name without a depot role
  depots = scene({ SIMPLE, DEPOTS, signs({ { -15, 6, "depots-fake" }, { -3, 9, "depots-real" } }), "train(-18, 150)", "show()" }),
  -- a train with little fuel goes to the fuel station first (both locomotives are refuelled)
  fuel = scene({ SIMPLE, FUEL, FUEL_SIGN, "train(-8, 8)", "show()" }),
  -- a train with leftover cargo is emptied at the cleanup station first
  cleanup = scene({ SIMPLE, CLEANUP, signs({ { 13, 6, "cleanup", CLEANUP_ITEM } }), "train(-8, 150).cargo_wagons[1].insert({ name = 'copper-plate', count = 100 })",
    window('remote.call("utl", "open_station", player.index, c_unit, 2, true)') }),
  -- storage on the circular track: fills up from the provider, supplies the nearby requester
  storage = require("__UTLogistics__/prototypes/tips/scenes/storage"),
  -- cleanup offers its contents again: the train picks up the copper there
  cleanup_return = scene({ SIMPLE, CLEANUP_RETURN, signs({ { 13, 6, "cleanup-return", CLEANUP_ITEM } }),
    "local wagon = train(-8, 150).cargo_wagons[1]; wagon.insert({ name = 'copper-plate', count = 300 }); wagon.insert({ name = 'iron-plate', count = 200 })",
    window('remote.call("utl", "open_station", player.index, c_unit, 2, true)') }),
  -- Network combinator, mode "Shortage": the requester also wants copper, which nobody offers –
  -- the combinator outputs it, a lamp connected to it lights up; then its window
  network_combinator = scene({ SIMPLE, [[
remote.call("utl", "set_request", r_unit, 2, { type = "item", name = "copper-plate" }, 200)
readout = s.create_entity({ name = "utl-network-combinator", position = { -8.5, -5.5 }, force = force, raise_built = true })
remote.call("utl", "configure_readout", readout.unit_number, { network = "default", mode = "shortage" })
local lamp = s.create_entity({ name = "small-lamp", position = { -6.5, -5.5 }, force = force })
lamp.always_on = true -- during the day too
local lamp_cb = lamp.get_or_create_control_behavior()
lamp_cb.circuit_enable_disable = true
lamp_cb.circuit_condition = { first_signal = { type = "item", name = "copper-plate" }, comparator = ">", constant = 0 }
readout.get_wire_connector(W.circuit_red, true).connect_to(lamp.get_wire_connector(W.circuit_red, true))
s.create_entity({ name = "medium-electric-pole", position = { -7.5, -6.5 }, force = force })
local lamp_power = s.create_entity({ name = "electric-energy-interface", position = { -9, -8 }, force = force })
lamp_power.power_production = 100000
lamp_power.electric_buffer_size = 1000000
if not game.simulation then
  -- only for tools/tipstest: what does the combinator output?
  script.on_nth_tick(600, function()
    log("[TIPS] network_combinator erstes ausgabe " .. serpent.line((remote.call("utl", "get_readout", readout.unit_number) or {}).values))
    script.on_nth_tick(600, nil)
  end)
end
]], signs({ { -7.5, -9.5, "network-combinator", '{ type = "item", name = "utl-network-combinator" }' },
    { -16.5, -4.5, "network-combinator-requester", '{ type = "item", name = "copper-plate" }' } }),
    "train(-8, 150)", window('remote.call("utl", "open_readout", player.index, readout.unit_number)') }),
  -- copy settings from the requester to "Requester 2" (once, without a train), then its window
  copy = scene({ SIMPLE, COPY, signs({ { -9, -4, "copy", '{ type = "item", name = "blueprint" }' } }), [[
show({
  { 0, nil, function() return game.simulation.move_cursor({ position = { -29, -1 } }) end },
  { 1, function() game.simulation.control_down({ control = "copy-entity-settings", notify = true }) end },
  { 0.5, function() game.simulation.control_up({ control = "copy-entity-settings" }) end },
  { 0, nil, function() return game.simulation.move_cursor({ position = { -9, -1 } }) end },
  { 0.5, function() game.simulation.control_down({ control = "paste-entity-settings", notify = true }) end },
  { 0.5, function() game.simulation.control_up({ control = "paste-entity-settings" }) end },
  { 0, nil, function() return game.simulation.move_cursor({ position = player.position }) end },
  { 1, function() remote.call("utl", "open_station", player.index, second_unit, nil, true) end },
}, true)
]] }),
  -- two separate networks side by side, with a camera tour
  networks = require("__UTLogistics__/prototypes/tips/scenes/ring"),
  -- linked networks in the station window and in the manager
  links = Links.links,
  manager_networks = Links.manager_networks,
  -- manager: tabs one after the other, inventory with a clicked item
  manager = Manager.manager,
  manager_inventory = Manager.manager_inventory,
}
