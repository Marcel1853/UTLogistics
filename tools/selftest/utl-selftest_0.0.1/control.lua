local W = defines.wire_connector_id
local Builder = require("__UTLogistics__/scenarios/UTL-Lasttest/builder")
local Rounds = require("rounds")
local Util = require("__UTLogistics__/scripts/lib/util")
script.on_init(Rounds.listen) -- R36: UTL events
script.on_load(Rounds.listen)
local results = {}
local function check(name, ok, info) results[#results+1] = (ok and "PASS " or "FAIL ") .. name .. (info and (" -- " .. info) or "") end
local st = {}

---@class StationInfo
---@field unit integer
---@field kind string
---@field stop_name string?
---@field config table
---@field provide table<string, integer>
---@field request table<string, integer>
---@field provide_rank table<string, integer>

--- Query a UTL station (remote API); typed so that the linter knows the fields.
---@param unit integer?
---@return StationInfo?
local function station_info(unit)
  return remote.call("utl", "get_station", unit) --[[@as StationInfo?]]
end
script.on_nth_tick(10, function(e)
  local s = game.surfaces["nauvis"]
  local force = game.forces["player"]
  if e.tick == 10 then
    -- time limits off: the old rounds fill and empty the wagons themselves (only R18 tests them)
    remote.call("utl", "set_map_config", "utl-load-timeout", 0)
    remote.call("utl", "set_map_config", "utl-unload-timeout", 0)
    s.request_to_generate_chunks({0,0}, 2); s.force_generate_chunk_requests()
    for _, ent in pairs(s.find_entities_filtered{area={{-20,-20},{20,20}}}) do if ent.type ~= "character" then ent.destroy() end end
    for x=-20,20 do for y=-20,20 do end end
    s.set_tiles((function() local t={} for x=-20,20 do for y=-20,20 do t[#t+1]={name="concrete",position={x,y}} end end return t end)())
    local rails = {}
    for y=-10,10,2 do rails[#rails+1] = s.create_entity{name="straight-rail", position={1,y}, direction=defines.direction.north, force=force} end
    st.stop = s.create_entity{name="train-stop", position={3,1}, direction=defines.direction.north, force=force, raise_built=true}
    check("train-stop gebaut", st.stop ~= nil)
    st.comb = s.create_entity{name="utl-station-combinator", position={5,1.5}, direction=defines.direction.east, force=force, raise_built=true}
    check("combinator gebaut", st.comb ~= nil)
    st.chest = s.create_entity{name="steel-chest", position={7,1}, force=force}
    st.chest.insert{name="iron-plate", count=2000}
    st.cc = s.create_entity{name="constant-combinator", position={7,3}, force=force}
    local sec = st.cc.get_control_behavior().get_section(1)
    sec.set_slot(1, {value={type="item", name="copper-plate", quality="normal"}, min=-1500})
    st.chest.get_wire_connector(W.circuit_red, true).connect_to(st.comb.get_wire_connector(W.combinator_input_red, true))
    st.cc.get_wire_connector(W.circuit_green, true).connect_to(st.comb.get_wire_connector(W.combinator_input_green, true))
    -- assignment by wire: combinator output → train stop
    st.comb.get_wire_connector(W.combinator_output_red, true).connect_to(st.stop.get_wire_connector(W.circuit_red, true))
    s.create_entity{name="electric-energy-interface", position={9,9}, force=force}
    s.create_entity{name="medium-electric-pole", position={6,3}, force=force}
    s.create_entity{name="medium-electric-pole", position={9,7}, force=force}
    -- UTL train stop with a chest right at the stop
    st.ustop = s.create_entity{name="utl-train-stop", position={3,-7}, direction=defines.direction.north, force=force, raise_built=true}
    check("utl-haltestelle gebaut", st.ustop ~= nil)
    st.uchest = s.create_entity{name="steel-chest", position={5,-7}, force=force}
    st.uchest.insert{name="coal", count=500}
    st.uchest.get_wire_connector(W.circuit_red, true).connect_to(st.ustop.get_wire_connector(W.circuit_red, true))
    remote.call("utl","configure_station", st.ustop.unit_number, {mode="station", provide=true, request=false, provide_threshold=100})
    -- Research: without "Linked networks I" no link, with level I exactly one partner. A partner
    -- must not be a partner anywhere else and must not have partners of its own.
    local surf = st.ustop.surface_index
    check("forschung: ohne netzverbund keine verbindung",
      remote.call("utl","link_networks", surf, "X", "Y") == "link-limit")
    force.technologies["utl-networks-1"].researched = true
    check("forschung: stufe I erlaubt einen partner", remote.call("utl","link_networks", surf, "X", "Y") == true)
    check("forschung: stufe I erlaubt keinen zweiten",
      remote.call("utl","link_networks", surf, "X", "Z") == "link-limit")
    check("stern: partner kann nicht partner eines anderen werden",
      remote.call("utl","link_networks", surf, "Z", "Y") == "link-partner-taken")
    check("stern: partner bekommt keine eigenen partner",
      remote.call("utl","link_networks", surf, "Y", "Z") == "link-center-is-partner")
    remote.call("utl","unlink_networks", surf, "X", "Y")
    check("stern: verbindung gelöst", (remote.call("utl","get_network_star", surf, "X") --[[@as table]]).role == nil)
    -- unlock everything for the remaining rounds (loading control, extra networks II/III)
    for _, name in ipairs({ "utl-station-combinator", "utl-train-logistics", "utl-loading-control", "utl-networks-2", "utl-networks-3" }) do
      force.technologies[name].researched = true
    end
    check("station_count == 2", remote.call("utl","station_count") == 2, tostring(remote.call("utl","station_count")))
    remote.call("utl","configure_station", st.comb.unit_number, {mode="station", provide=true, request=true})
    -- R26 network combinator: a storage (stone 700, minimum 200) and the combinator itself
    force.technologies["utl-storage"].researched = true
    st.lstop = s.create_entity{name="utl-train-stop", position={3,9}, direction=defines.direction.north, force=force, raise_built=true}
    st.lchest = s.create_entity{name="steel-chest", position={5,9}, force=force}
    st.lchest.insert{name="stone", count=700}
    st.lchest.get_wire_connector(W.circuit_red, true).connect_to(st.lstop.get_wire_connector(W.circuit_red, true))
    remote.call("utl","configure_station", st.lstop.unit_number, {mode="storage",
      storage={limits={{signal={type="item", name="stone"}, min=200, max=1000}}}})
    st.readout = s.create_entity{name="utl-network-combinator", position={-8,1}, force=force, raise_built=true}
    -- M4: calculating with "s" (stack size) – the game function accepts variables
    local ok_s, value_s = pcall(helpers.evaluate_expression, "2*s", { s = 50 })
    check("rechnen: 2*s mit s = 50 ergibt 100", ok_s and value_s == 100, tostring(value_s))
    -- M5: abbreviations k, M, G in all number fields (Util.parse_number / parse_integer)
    for _, case in ipairs({
      { "16k", 16000 }, { "16K", 16000 }, { "2m", 2000000 }, { "2M", 2000000 }, { "1g", 1000000000 }, { "1G", 1000000000 },
      { "1.5k", 1500 }, { ".5k", 500 }, { "1.k", 1000 }, { "1.001k", 1001 }, { "4.1M", 4100000 }, { "-2k", -2000 },
      { " 16k ", 16000 }, { "2*16k", 32000 }, { "(1k+500)/2", 750 }, { "2k*s", 100000 }, { "3G", Util.SIGNAL_MAX },
      { "-3G", Util.SIGNAL_MIN }, { "16000", 16000 }, { "4000*2", 8000 }, { "1e3", 1000 }, { "0x1f", 31 },
      -- invalid
      { "" }, { "k" }, { ".k" }, { "1kk" }, { "1ks" }, { "1T" }, { "1,5k" }, { "1e3k" }, { "1e-3k" }, { "1E-3k" }, { "0x1fk" }, { "(2)k" },
    }) do
      local value = Util.parse_number(case[1], { s = 50 })
      check("zahl '" .. case[1] .. "'", value == case[2], tostring(value))
    end
    for _, case in ipairs({
      { "", false, 0 }, { "  ", false, 0 }, { "abc", false, 7 }, { "1.5k", false, 1500 }, { "2.9", false, 2 },
      { "-5", false, 0 }, { "-5k", true, -5000 }, { "-", true, 7 }, { "9G", false, Util.SIGNAL_MAX },
    }) do
      local value = Util.parse_integer(case[1], 7, case[2])
      check("ganzzahl '" .. case[1] .. "'", value == case[3], tostring(value))
    end
    check("ganzzahl '0.29*100'", Util.parse_integer("0.29*100", 7) == 29)
    -- without variables (station values, settings, fluids)
    check("rechnen ohne variablen: 4000*2", Util.parse_number("4000*2") == 8000)
    check("rechnen ohne variablen: 2*16k", Util.parse_number("2*16k") == 32000)
    check("ganzzahl '2*s' mit s = 50", Util.parse_integer("2*s", 7, false, { s = 50 }) == 100)
    check("R26 netz-kombinator gebaut", st.readout ~= nil and remote.call("utl","get_readout", st.readout.unit_number) ~= nil)
  elseif e.tick == 180 then
    -- R26: stock, storage stock and shortage in the network "default" (stations above: iron 2000 and
    -- copper demand 1500 at the combinator, coal 500 at the UTL train stop, storage stone 700/minimum 200)
    local unit = st.readout.unit_number
    local function values(changes)
      remote.call("utl","configure_readout", unit, changes)
      local r = remote.call("utl","get_readout", unit) --[[@as table]]
      return r and r.values or {}
    end
    local v = values({ network = "default", mode = "stock" })
    check("R26 bestand: angebot der anbieter", v["item|iron-plate|normal"] == 2000 and v["item|coal|normal"] == 500
      and v["item|stone|normal"] == 500, serpent.line(v))
    v = values({ mode = "storage" })
    check("R26 lagerbestand: was im lager liegt", v["item|stone|normal"] == 700 and v["item|iron-plate|normal"] == nil,
      serpent.line(v))
    v = values({ mode = "demand" })
    check("R26 bedarf: was abnehmer anfordern", v["item|copper-plate|normal"] == 1500 and v["item|iron-plate|normal"] == nil,
      serpent.line(v))
    v = values({ mode = "shortage" })
    check("R26 fehlmenge: bedarf ohne angebot", v["item|copper-plate|normal"] == 1500 and v["item|iron-plate|normal"] == nil,
      serpent.line(v))
    v = values({ network = "anderes-netz", mode = "stock" })
    check("R26 anderes netz: nichts", next(v) == nil, serpent.line(v))
    -- the values are really on the combinator (written when configuring)
    values({ network = "default", mode = "stock" })
    local section = st.readout.get_control_behavior().get_section(1)
    local written = 0
    for _, filter in pairs(section and section.filters or {}) do
      if filter.value and filter.value.name == "iron-plate" and filter.min == 2000 then written = written + 1 end
    end
    check("R26 signale am kombinator geschrieben", written == 1, serpent.line(section and section.filters))
  elseif e.tick == 190 then
    local u = station_info(st.ustop.unit_number)
    check("utl-halt: art stop", u and u.kind == "stop", u and u.kind)
    check("utl-halt: angebot coal 500", u and u.provide["item|coal|normal"] == 500, serpent.line(u and u.provide))
    local info = station_info(st.comb.unit_number)
    check("combinator verbindet sich nicht mit utl-halt", info and info.stop_name == st.stop.backer_name, info and tostring(info.stop_name))
    -- request by slot: want 600 coal, 500 are there → no request yet below threshold 1000
    remote.call("utl","configure_station", st.ustop.unit_number, {provide=false, request=true, request_threshold=50})
    remote.call("utl","set_request", st.ustop.unit_number, 1, {type="item", name="coal"}, 600)
    u = station_info(st.ustop.unit_number)
    check("slot-anforderung: bedarf coal 100", u and u.request["item|coal|normal"] == 100, serpent.line(u and u.request))
    -- stack threshold 1 stack of coal (50) > demand 100? no → stays; 3 stacks (150) > 100 → dropped
    remote.call("utl","configure_station", st.ustop.unit_number, {request_stack_threshold=3})
    u = station_info(st.ustop.unit_number)
    check("stack-schwelle filtert bedarf", u and next(u.request) == nil, serpent.line(u and u.request))
    st.ustop.destroy()
  elseif e.tick == 200 then
    local info = station_info(st.comb.unit_number)
    check("stop verbunden", info and info.stop_name ~= nil, info and tostring(info.stop_name))
    check("angebot iron 2000", info and info.provide["item|iron-plate|normal"] == 2000, serpent.line(info and info.provide))
    check("bedarf copper 1500", info and info.request["item|copper-plate|normal"] == 1500, serpent.line(info and info.request))
    remote.call("utl","configure_station", st.comb.unit_number, {provide_threshold=5000})
    info = station_info(st.comb.unit_number)
    check("schwelle 5000 filtert angebot", info and next(info.provide) == nil, serpent.line(info and info.provide))
    st.stop.destroy()
  elseif e.tick == 220 then
    local info = station_info(st.comb.unit_number)
    check("stop entfernt -> nicht verbunden", info and info.stop_name == nil)
    st.comb.destroy()
  elseif e.tick == 240 then
    -- only the storage from R26 is left
    check("station entfernt", remote.call("utl","station_count") == 1, tostring(remote.call("utl","station_count")))
    local r = remote.call("utl","get_readout", st.readout.unit_number) --[[@as table]]
    local v = r and r.values or {}
    check("R26 abgerissene stationen zählen nicht mehr", v["item|iron-plate|normal"] == nil and v["item|coal|normal"] == nil
      and v["item|stone|normal"] == 500, serpent.line(v))
    -- blueprint with tag, cloning
    local ghost = s.create_entity{name="entity-ghost", inner_name="utl-network-combinator", position={-8,4}, force=force,
      tags={utl_readout={network="bp-netz", mode="shortage", star=true}}}
    local _, built = ghost.revive{raise_revive=true}
    local b = built and remote.call("utl","get_readout", built.unit_number) --[[@as table]]
    check("R26 blaupause: einstellungen übernommen", b and b.config.network == "bp-netz" and b.config.mode == "shortage"
      and b.config.star == true, b and serpent.line(b.config))
    local copy = built and built.clone{position={-8,6}, surface=s, force=force}
    local c = copy and remote.call("utl","get_readout", copy.unit_number) --[[@as table]]
    check("R26 klonen: einstellungen übernommen", c and c.config.network == "bp-netz" and c.config.mode == "shortage",
      c and serpent.line(c.config))
    if built then built.destroy() end
    if copy then copy.destroy() end
    st.lstop.destroy(); st.lchest.destroy()
  elseif e.tick == 250 then
    -- Blueprint: ghost with tags → the settings are taken over when building.
    local ghost = s.create_entity{name="entity-ghost", inner_name="utl-train-stop", position={3,-3},
      direction=defines.direction.north, force=force,
      tags={utl={mode="depot", provide=true, request=true, network="bp-netz", max_trains=3}}}
    local _, built = ghost.revive{raise_revive=true}
    local info = built and station_info(built.unit_number)
    check("blaupause: einstellungen übernommen", info and info.config.mode == "depot"
      and info.config.network == "bp-netz" and info.config.max_trains == 3, info and serpent.line(info.config))
    -- Cloning: take over the settings of the source.
    local copy = built and built.clone{position={3,5}, surface=s, force=force}
    local cinfo = copy and station_info(copy.unit_number)
    check("klonen: einstellungen übernommen", cinfo and cinfo.config.mode == "depot"
      and cinfo.config.network == "bp-netz", cinfo and serpent.line(cinfo.config))
    -- Creating a blueprint: UTL writes the settings into it as a tag.
    local inv = game.create_inventory(1)
    inv.insert{name="blueprint"}
    local bp = inv[1]
    local map = bp.create_blueprint{surface=s, force=force, area={{2,-5},{5,-1}}}
    local tagged = remote.call("utl","tag_blueprint", bp, map, s)
    local tag
    for _, ent in pairs(bp.get_blueprint_entities() or {}) do
      if ent.name == "utl-train-stop" then tag = ent.tags and ent.tags.utl end
    end
    check("blaupause erstellen: tag geschrieben", tagged == 1 and tag and tag.mode == "depot" and tag.network == "bp-netz",
      tostring(tagged) .. " " .. serpent.line(tag))
    inv.destroy()
    if built then built.destroy() end
    if copy then copy.destroy() end
    -- combinator without a wire: no link (no search radius any more); with a wire at the output: linked
    st.vstop = s.create_entity{name="train-stop", position={3,-9}, direction=defines.direction.north, force=force, raise_built=true}
    st.vcomb = s.create_entity{name="utl-station-combinator", position={5,-9.5}, direction=defines.direction.east, force=force, raise_built=true}
    local vi = station_info(st.vcomb.unit_number)
    check("combinator ohne kabel: keine haltestelle", vi and vi.stop_name == nil, vi and tostring(vi.stop_name))
    st.vcomb.get_wire_connector(W.combinator_output_green, true).connect_to(st.vstop.get_wire_connector(W.circuit_green, true))
  elseif e.tick == 260 then
    local vi = station_info(st.vcomb.unit_number)
    check("combinator mit kabel am ausgang: verbunden", vi and vi.stop_name == st.vstop.backer_name, vi and tostring(vi.stop_name))
    st.vcomb.destroy(); st.vstop.destroy()
    build_train_test(s, force)
    -- R26: from now on numbers of trains (available after the first complete counting round; checked at the end)
    remote.call("utl","configure_readout", st.readout.unit_number, { network = "default", mode = "trains", star = false })
  elseif e.tick > 260 and not st.done then
    watch_readouts()
    train_test_step()
  elseif st.done and not st.finished then
    -- main train test finished: R27 runs alone (an additional train disturbs its counts)
    if not st.r27 then
      -- R28 statistics: after the main train test iron is in the throughput, the test train has deliveries
      local stats = remote.call("utl", "get_statistics") --[[@as table]]
      local iron = stats.goods["item|iron-plate|normal"]
      local tr = st.train and st.train.valid and stats.trains[st.train.id]
      check("R28 statistik: eisen im durchsatz der letzten stunde", iron ~= nil and iron.hour > 0, serpent.line(iron))
      check("R28 statistik: testzug mit lieferungen und auslastung", tr ~= nil and tr.deliveries >= 1 and tr.utilization > 0,
        serpent.line(tr))
      -- per station: what was given away also arrived (sums equal, both > 0)
      local sent, received = 0, 0
      for _, numbers in pairs(stats.stations) do
        sent, received = sent + numbers.sent_hour, received + numbers.received_hour
      end
      check("R28 statistik je station: abgegeben = bekommen", sent > 0 and sent == received,
        "abgegeben " .. sent .. ", bekommen " .. received)
      build_wait_test()
      build_home_test()
      st.r30 = { done = false }
    end
    watch_wait_test()
    watch_home_test()
    -- R31/R32 only after R29 (which turns off "directly the next job")
    if st.r29.done and not st.r31 then st.r31 = Rounds.build(check) end
    local r31_done = st.r31 ~= nil and Rounds.watch(st.r31, check)
    -- R30 depot output: if the test train is in a depot (there are several "UTL-D"), it shows the train
    -- and the free trains
    local r30_stop = st.train and st.train.valid and st.train.station
    if not st.r30.done and r30_stop and st.d.valid and r30_stop.backer_name == st.d.backer_name then
      local found = r30_stop.surface.find_entities_filtered{ name = "utl-depot-output", position = r30_stop.position, radius = 4 }[1]
      local section = found and found.get_control_behavior().get_section(1)
      local out = {}
      for _, filter in pairs(section and section.filters or {}) do
        if filter.value then out[filter.value.name] = filter.min end
      end
      if out["utl-train-id"] == st.train.id and (out["utl-trains-free"] or 0) >= 1 then
        st.r30.done = true
        check("R30 depot-ausgabe: zug im depot und freie züge", true, serpent.line(out))
      end
      st.r30.last = out
    end
    if (st.r27.done and st.r29.done and st.r30.done and r31_done) or e.tick >= 199900 then
      if not st.r30.done then check("R30 depot-ausgabe: zug im depot und freie züge", false, serpent.line(st.r30.last)) end
      if not r31_done then check("R31/R32 anschlussfahrt und lager", false, "zeit abgelaufen") end
      if not st.r27.done then check("R27 wartezeit: die ältere anfrage bekommt den zug", false, "zeit abgelaufen") end
      if not st.r29.done then check("R29 depot-heimfahrt", false, "zeit abgelaufen, " .. st.r29.finished .. " fertig") end
      st.finished = true
      for _, r in ipairs(results) do log("[SELFTEST] " .. r) end
    end
  end
end)

-- Phase 2: a real train. Straight line at x=61, depot D (facing north), provider P (north),
-- requester R (south). The test does the loading/unloading by script.
function build_train_test(s, force)
  s.request_to_generate_chunks({61,0}, 4); s.force_generate_chunk_requests()
  for _, ent in pairs(s.find_entities_filtered{area={{40,-90},{80,90}}}) do if ent.type ~= "character" then ent.destroy() end end
  local t={} for x=40,80 do for y=-90,90 do t[#t+1]={name="concrete",position={x,y}} end end s.set_tiles(t)
  for y=-80,80,2 do s.create_entity{name="straight-rail", position={61,y}, direction=defines.direction.north, force=force} end
  local function stop(name, pos, dir)
    local e = s.create_entity{name="utl-train-stop", position=pos, direction=dir, force=force, raise_built=true}
    e.backer_name = name
    return e
  end
  st.d = stop("UTL-D", {63,-10}, defines.direction.north)
  st.p = stop("UTL-P", {63,-60}, defines.direction.north)
  st.r = stop("UTL-R", {59,60}, defines.direction.south)
  st.f = stop("UTL-F", {59,20}, defines.direction.south)
  st.c = stop("UTL-C", {59,45}, defines.direction.south)
  remote.call("utl","configure_station", st.c.unit_number, {mode="cleanup"})
  remote.call("utl","configure_station", st.f.unit_number, {mode="fuel"})
  st.d2 = stop("UTL-D2", {63,-30}, defines.direction.north) -- only a target for copy_settings
  st.pcc = s.create_entity{name="constant-combinator", position={65,-60}, force=force}
  st.pcc.get_control_behavior().get_section(1).set_slot(1, {value={type="item", name="iron-plate", quality="normal"}, min=2000})
  st.pcc.get_wire_connector(W.circuit_green, true).connect_to(st.p.get_wire_connector(W.circuit_green, true))
  remote.call("utl","configure_station", st.d.unit_number, {mode="depot"})
  remote.call("utl","configure_station", st.p.unit_number, {mode="station", provide=true, request=false, provide_threshold=100})
  remote.call("utl","configure_station", st.r.unit_number, {mode="station", provide=false, request=true, request_threshold=100})
  remote.call("utl","set_request", st.r.unit_number, 1, {type="item", name="iron-plate"}, 1000)
  -- Copy settings (shift-click): the second train stop becomes a depot too.
  local e = stop("UTL-E", {63,-30}, defines.direction.north)
  remote.call("utl","copy_settings", st.d.unit_number, e.unit_number)
  local ei = station_info(e.unit_number)
  check("einstellungen kopiert: depot", ei and ei.config.mode == "depot", ei and ei.config.mode)
  e.destroy()
  local l1 = s.create_entity{name="locomotive", position={61,0}, direction=defines.direction.north, force=force}
  st.wagon = s.create_entity{name="cargo-wagon", position={61,7}, direction=defines.direction.north, force=force}
  local l2 = s.create_entity{name="locomotive", position={61,14}, direction=defines.direction.south, force=force}
  for _, l in ipairs({l1,l2}) do l.insert{name="coal", count=120} end
  st.locos = {l1, l2}
  st.train = l1.train
  st.round = 1
  local sch = st.train.get_schedule()
  sch.add_record{station="UTL-D", wait_conditions={{type="inactivity", ticks=300}}}
  sch.group = "UTL-Test"
  sch.go_to_station(1)
  st.seen = {}
end

local CARGO = defines.inventory.cargo_wagon

-- Round 12: own track at x = 121. Network "A" and network "B" are separate; the reserve depot
-- has the home network "R" and the extra networks "A" and "B", so its train serves both.
function build_network_test()
  local s, force = game.surfaces["nauvis"], game.forces["player"]
  local t = {} for x = 114, 130 do for y = -90, 90 do t[#t + 1] = { name = "concrete", position = { x, y } } end end
  s.set_tiles(t)
  for _, ent in pairs(s.find_entities_filtered{ area = {{114,-90},{130,90}} }) do if ent.type ~= "character" then ent.destroy() end end
  for y = -80, 80, 2 do s.create_entity{ name = "straight-rail", position = { 121, y }, direction = defines.direction.north, force = force } end
  local function stop(name, pos, dir)
    local e = s.create_entity{ name = "utl-train-stop", position = pos, direction = dir, force = force, raise_built = true }
    e.backer_name = name
    return e
  end
  st.pa = stop("UTL-PA", { 123, -60 }, defines.direction.north)   -- provider network A
  st.pb = stop("UTL-PB", { 123, -40 }, defines.direction.north)   -- provider network B
  st.nd = stop("UTL-RD", { 123, -10 }, defines.direction.north)   -- reserve depot (R + A + B)
  st.ra = stop("UTL-RA", { 119, 40 }, defines.direction.south)    -- requester network A
  st.rb = stop("UTL-RB", { 119, 60 }, defines.direction.south)    -- requester network B
  for _, def in ipairs({ { st.pa, "iron-plate" }, { st.pb, "copper-plate" } }) do
    local cc = s.create_entity{ name = "constant-combinator", position = { def[1].position.x + 2, def[1].position.y }, force = force }
    cc.get_control_behavior().get_section(1).set_slot(1, { value = { type = "item", name = def[2], quality = "normal" }, min = 5000 })
    cc.get_wire_connector(W.circuit_green, true).connect_to(def[1].get_wire_connector(W.circuit_green, true))
  end
  remote.call("utl", "configure_station", st.pa.unit_number, { mode = "station", provide = true, request = false, network = "A", provide_threshold = 100 })
  remote.call("utl", "configure_station", st.pb.unit_number, { mode = "station", provide = true, request = false, network = "B", provide_threshold = 100 })
  remote.call("utl", "configure_station", st.ra.unit_number, { mode = "station", provide = false, request = true, network = "A", request_threshold = 100 })
  remote.call("utl", "configure_station", st.rb.unit_number, { mode = "station", provide = false, request = true, network = "B", request_threshold = 100 })
  -- reserve depot in network R; R becomes the centre of a star with the partners A and B
  remote.call("utl", "configure_station", st.nd.unit_number, { mode = "depot", network = "R" })
  local surf = st.nd.surface_index
  local ok_a = remote.call("utl", "link_networks", surf, "R", "A")
  local ok_b = remote.call("utl", "link_networks", surf, "R", "B")
  local star = remote.call("utl", "get_network_star", surf, "R") --[[@as table]]
  check("R16 stern R mit A und B", ok_a == true and ok_b == true and star.role == "center" and #star.partners == 2,
    serpent.line(star))
  local l1 = s.create_entity{ name = "locomotive", position = { 121, 0 }, direction = defines.direction.north, force = force }
  st.nwagon = s.create_entity{ name = "cargo-wagon", position = { 121, 7 }, direction = defines.direction.north, force = force }
  local l2 = s.create_entity{ name = "locomotive", position = { 121, 14 }, direction = defines.direction.south, force = force }
  for _, l in ipairs({ l1, l2 }) do l.insert{ name = "coal", count = 120 } end
  st.ntrain = l1.train
  local sch = st.ntrain.get_schedule()
  sch.add_record{ station = "UTL-RD", wait_conditions = {{ type = "inactivity", ticks = 300 }} }
  sch.go_to_station(1)
  remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
  -- R26: network combinators "Trains" for A (gets help) and R (helps out); the highest values are recorded
  st.ro_a = s.create_entity{ name = "utl-network-combinator", position = { 127, -80 }, force = force, raise_built = true }
  st.ro_r = s.create_entity{ name = "utl-network-combinator", position = { 127, -78 }, force = force, raise_built = true }
  remote.call("utl", "configure_readout", st.ro_a.unit_number, { network = "A", mode = "trains" })
  remote.call("utl", "configure_readout", st.ro_r.unit_number, { network = "R", mode = "trains" })
  st.max_borrowed, st.max_lent = 0, 0
end

--- R27 requests by waiting time: own track at x = 211, network "WZ". Requester B is built first
--- (smaller number, usually first with pairs), but A reports demand first. The only train is in
--- manual mode at first and is released once both are waiting – it has to go to A (has waited longer).
function build_wait_test()
  local s, force = game.surfaces["nauvis"], game.forces["player"]
  local t = {} for x = 204, 220 do for y = -90, 90 do t[#t + 1] = { name = "concrete", position = { x, y } } end end
  s.set_tiles(t)
  for _, ent in pairs(s.find_entities_filtered{ area = {{204,-90},{220,90}} }) do if ent.type ~= "character" then ent.destroy() end end
  for y = -80, 80, 2 do s.create_entity{ name = "straight-rail", position = { 211, y }, direction = defines.direction.north, force = force } end
  local function stop(name, pos, dir)
    local e = s.create_entity{ name = "utl-train-stop", position = pos, direction = dir, force = force, raise_built = true }
    e.backer_name = name
    return e
  end
  local wb = stop("UTL-WB", { 209, 40 }, defines.direction.south) -- built first
  local wa = stop("UTL-WA", { 209, 60 }, defines.direction.south)
  local wd = stop("UTL-WD", { 213, -20 }, defines.direction.north)
  local wp = stop("UTL-WP", { 213, -60 }, defines.direction.north)
  local cc = s.create_entity{ name = "constant-combinator", position = { 215, -60 }, force = force }
  cc.get_control_behavior().get_section(1).set_slot(1, { value = { type = "item", name = "iron-plate", quality = "normal" }, min = 5000 })
  cc.get_wire_connector(W.circuit_green, true).connect_to(wp.get_wire_connector(W.circuit_green, true))
  remote.call("utl", "configure_station", wd.unit_number, { mode = "depot", network = "WZ" })
  remote.call("utl", "configure_station", wp.unit_number, { mode = "station", provide = true, request = false, network = "WZ", provide_threshold = 100 })
  for _, r in ipairs({ wa, wb }) do
    remote.call("utl", "configure_station", r.unit_number, { mode = "station", provide = false, request = true, network = "WZ", request_threshold = 100 })
  end
  remote.call("utl", "set_request", wa.unit_number, 1, { type = "item", name = "iron-plate" }, 1000) -- A first
  local l1 = s.create_entity{ name = "locomotive", position = { 211, 0 }, direction = defines.direction.north, force = force }
  s.create_entity{ name = "cargo-wagon", position = { 211, 7 }, direction = defines.direction.north, force = force }
  local l2 = s.create_entity{ name = "locomotive", position = { 211, 14 }, direction = defines.direction.south, force = force }
  for _, l in ipairs({ l1, l2 }) do l.insert{ name = "coal", count = 120 } end
  local sch = l1.train.get_schedule()
  sch.add_record{ station = "UTL-WD", wait_conditions = {{ type = "inactivity", ticks = 300 }} }
  l1.train.manual_mode = true
  st.r27 = { start = game.tick, train = l1.train, wb = wb }
end

--- R27 sequence: after 5 s B has a request too, after 15 s the train leaves; the first delivery counts.
function watch_wait_test()
  local r = st.r27
  if not r or r.done then return end
  local age = game.tick - r.start
  if age >= 300 and not r.b_set then
    r.b_set = true
    remote.call("utl", "set_request", r.wb.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
  elseif age >= 900 and not r.released and r.train.valid then
    r.released = true
    r.train.manual_mode = false
    r.train.get_schedule().go_to_station(1)
  elseif r.released then
    for _, d in pairs(remote.call("utl", "get_deliveries")) do
      if d.to == "UTL-WA" or d.to == "UTL-WB" then
        r.done = true
        check("R27 wartezeit: die ältere anfrage bekommt den zug", d.to == "UTL-WA", "erste lieferung an " .. tostring(d.to))
        return
      end
    end
    if age > 9000 then
      r.done = true
      check("R27 wartezeit: die ältere anfrage bekommt den zug", false, "keine lieferung")
    end
  end
end

--- R29 going home to the depot: small network (2 × 2 city blocks) on a surface of its own, yard
--- with 12 depot tracks "HD" and 12 trains, without a vanilla train limit (only "max. trains" = 1 per track),
--- one provider and one requester. Two trains must never be at / on the way to the same depot track at once.
function build_home_test()
  -- without "directly the next job": every train goes home after the delivery (that is what is tested)
  remote.call("utl", "set_map_config", "utl-chaining", false)
  local built = Builder.build({ surface = "utl-selftest-home", grid = 2, vanilla_limits = false,
    depots = { { name = "HD", cars = 1, blocks = { { 0, 0 } } } },
    assign = function(places)
      local specs = {}
      specs[#places] = { kind = "provider", item = "iron-plate", name = "HP" }
      specs[1] = { kind = "requester", item = "iron-plate", name = "HR" }
      return specs
    end })
  local depots = {}
  for _, spec in ipairs(built.stations) do
    local unit = (spec.combinator_entity or spec.stop).unit_number
    if spec.kind == "depot" then
      remote.call("utl", "configure_station", unit, { mode = "depot", max_trains = 1 })
      depots[#depots + 1] = spec.stop
    elseif spec.kind == "provider" then
      remote.call("utl", "configure_station", unit, { mode = "station", provide = true, request = false, max_trains = 3 })
    elseif spec.kind == "requester" then
      remote.call("utl", "configure_station", unit, { mode = "station", provide = false, request = true,
        request_threshold = 500, max_trains = 3 })
      remote.call("utl", "set_request", unit, 1, { type = "item", name = "iron-plate" }, 8000)
    end
  end
  st.r29 = { start = game.tick, depots = depots, trains = built.trains, max = 0, seen = {}, finished = 0, homed = 0,
    away = {} }
end

function watch_home_test()
  local r = st.r29
  if not r or r.done then return end
  for _, stop in ipairs(r.depots) do
    if stop.valid then
      local n = stop.trains_count + remote.call("utl", "pending_trains", stop.unit_number)
      if n > r.max then r.max = n end
    end
  end
  local active = {}
  for _, d in pairs(remote.call("utl", "get_deliveries")) do
    if d.to == "HR" then
      active[d.id] = true
      r.seen[d.id] = true
    end
  end
  for id in pairs(r.seen) do
    if not active[id] then
      r.seen[id] = nil
      r.finished = r.finished + 1
    end
  end
  -- return: a train that was on the way and is at a depot track "HD" again
  for _, train in pairs(r.trains) do
    if train.valid then
      local at_depot = train.state == defines.train_state.wait_station and train.station and train.station.backer_name == "HD"
      if not at_depot then
        r.away[train.id] = true
      elseif r.away[train.id] then
        r.away[train.id] = nil
        r.homed = r.homed + 1
      end
    end
  end
  local age = game.tick - r.start
  if (r.finished >= 4 and r.homed >= 4 and age > 3000) or age > 40000 then
    r.done = true
    check("R29 depot-heimfahrt: züge liefern und kommen heim", r.finished >= 4 and r.homed >= 4,
      r.finished .. " fertig, " .. r.homed .. " heimgekehrt")
    check("R29 depot-heimfahrt: nie zwei züge je depotgleis (ohne zuglimit)", r.max <= 1, "höchstens " .. r.max)
  end
end

--- Record the highest values of the combinators from build_network_test (R26 linked networks).
function watch_readouts()
  if not (st.ro_a and st.ro_a.valid and st.ro_r and st.ro_r.valid) then return end
  local a = remote.call("utl", "get_readout", st.ro_a.unit_number) --[[@as table?]]
  local r = remote.call("utl", "get_readout", st.ro_r.unit_number) --[[@as table?]]
  st.max_borrowed = math.max(st.max_borrowed, a and a.values["virtual|utl-trains-borrowed|normal"] or 0)
  st.max_lent = math.max(st.max_lent, r and r.values["virtual|utl-trains-lent|normal"] or 0)
end

-- Round 20: own track at x = 151 with depot "UTL-QD" (limit 2) and cleanup "UTL-QC"
-- (limit 1), plus two trains. Both get cargo by hand: UTL has to notice that and send them
-- to the cleanup one after the other, never both at once (reservation of the waypoint trips).
-- Round 25 (at the same time, track x = 181, network "M"): the same with UTL's "max. trains" instead of the train
-- limit (depot 2, cleanup 1, no vanilla limit) – so "max. trains" applies at cleanup and depot too.
function build_cleanup_limit_test(x, prefix, use_max)
  local s, force = game.surfaces["nauvis"], game.forces["player"]
  local t = {} for tx = x - 7, x + 9 do for y = -90, 90 do t[#t + 1] = { name = "concrete", position = { tx, y } } end end
  s.set_tiles(t)
  for _, ent in pairs(s.find_entities_filtered{ area = {{x - 7,-90},{x + 9,90}} }) do
    if ent.type ~= "character" then ent.destroy() end
  end
  for y = -80, 80, 2 do
    s.create_entity{ name = "straight-rail", position = { x, y }, direction = defines.direction.north, force = force }
  end
  local function stop(name, pos)
    local e = s.create_entity{ name = "utl-train-stop", position = pos, direction = defines.direction.north,
      force = force, raise_built = true }
    e.backer_name = name
    return e
  end
  local qd = stop(prefix .. "D", { x + 2, -20 })   -- depot
  local qc = stop(prefix .. "C", { x + 2, -60 })   -- cleanup, behind it in the direction of travel
  local net = prefix == "UTL-Q" and "Q" or "M"
  if use_max then
    remote.call("utl", "configure_station", qd.unit_number, { mode = "depot", network = net, max_trains = 2 })
    remote.call("utl", "configure_station", qc.unit_number, { mode = "cleanup", network = net, max_trains = 1 })
  else
    remote.call("utl", "configure_station", qd.unit_number, { mode = "depot", network = net })
    remote.call("utl", "configure_station", qc.unit_number, { mode = "cleanup", network = net })
    qd.trains_limit = 2
    qc.trains_limit = 1
  end
  local wagons = {}
  for i = 1, 2 do
    -- a locomotive at both ends, otherwise the train cannot turn around (the depot is behind it)
    local y = 20 + (i - 1) * 35 -- both in the south, drive north one after the other
    local loco = s.create_entity{ name = "locomotive", position = { x, y }, direction = defines.direction.north, force = force }
    local wagon = s.create_entity{ name = "cargo-wagon", position = { x, y + 7 }, direction = defines.direction.north, force = force }
    local back = s.create_entity{ name = "locomotive", position = { x, y + 14 }, direction = defines.direction.south, force = force }
    loco.insert{ name = "coal", count = 120 }
    back.insert{ name = "coal", count = 120 }
    local sch = loco.train.get_schedule()
    sch.add_record{ station = prefix .. "D", wait_conditions = {{ type = "inactivity", ticks = 120 }} }
    sch.go_to_station(1)
    loco.train.manual_mode = false
    wagon.get_inventory(CARGO).insert{ name = "copper-plate", count = 100 }
    wagons[i] = wagon
  end
  return { wagons = wagons, max = 0, deadline = 149000, qd = qd, qc = qc }
end

-- Round 10: own track at x = 91 with a fluid train (network "fluid").
function build_fluid_test()
  local s, force = game.surfaces["nauvis"], game.forces["player"]
  local t = {} for x = 84, 100 do for y = -90, 90 do t[#t + 1] = { name = "concrete", position = { x, y } } end end
  s.set_tiles(t)
  for _, ent in pairs(s.find_entities_filtered{ area = {{84,-90},{100,90}} }) do if ent.type ~= "character" then ent.destroy() end end
  for y = -80, 80, 2 do s.create_entity{ name = "straight-rail", position = { 91, y }, direction = defines.direction.north, force = force } end
  local function stop(name, pos, dir)
    local e = s.create_entity{ name = "utl-train-stop", position = pos, direction = dir, force = force, raise_built = true }
    e.backer_name = name
    return e
  end
  st.fd = stop("UTL-FD", { 93, -10 }, defines.direction.north)
  st.fp = stop("UTL-FP", { 93, -60 }, defines.direction.north)
  st.fr = stop("UTL-FR", { 89, 60 }, defines.direction.south)
  local cc = s.create_entity{ name = "constant-combinator", position = { 95, -60 }, force = force }
  cc.get_control_behavior().get_section(1).set_slot(1, { value = { type = "fluid", name = "water", quality = "normal" }, min = 50000 })
  cc.get_wire_connector(W.circuit_green, true).connect_to(st.fp.get_wire_connector(W.circuit_green, true))
  remote.call("utl", "configure_station", st.fd.unit_number, { mode = "depot", network = "fluid" })
  remote.call("utl", "configure_station", st.fp.unit_number, { mode = "station", provide = true, request = false, network = "fluid", provide_threshold = 1000 })
  remote.call("utl", "configure_station", st.fr.unit_number, { mode = "station", provide = false, request = true, network = "fluid", request_threshold = 1000 })
  remote.call("utl", "set_request", st.fr.unit_number, 1, { type = "fluid", name = "water" }, 20000)
  local l1 = s.create_entity{ name = "locomotive", position = { 91, 0 }, direction = defines.direction.north, force = force }
  st.fwagon = s.create_entity{ name = "fluid-wagon", position = { 91, 7 }, direction = defines.direction.north, force = force }
  local l2 = s.create_entity{ name = "locomotive", position = { 91, 14 }, direction = defines.direction.south, force = force }
  for _, l in ipairs({ l1, l2 }) do l.insert{ name = "coal", count = 120 } end
  st.ftrain = l1.train
  local sch = st.ftrain.get_schedule()
  sch.add_record{ station = "UTL-FD", wait_conditions = {{ type = "inactivity", ticks = 300 }} }
  sch.go_to_station(1)
end

local function set_fuel(count)
  for _, l in ipairs(st.locos) do
    local inv = l.get_fuel_inventory(); inv.clear()
    if count > 0 then inv.insert{name="coal", count=count} end
  end
end

-- Round 1: normal delivery. Round 2: train almost empty → first fuel station, then delivery.
-- Round 3: a train low on fuel in the depot goes refuelling without a job and comes back.
local function delivery_round(tag, fuel)
  local d = remote.call("utl","get_deliveries")[1]
  local seen = st.seen
  if d and not seen[tag .. d.state] then
    seen[tag .. d.state] = true
    if d.state == "to_provider" then
      check(tag .. "lieferung angelegt: 1000 eisen", d.manifest["item|iron-plate|normal"] == 1000, serpent.line(d))
      check(tag .. "depot-zug vergeben", remote.call("utl","idle_train_count") == 0)
      if tag == "R1 " then
        local found
        for _, a in ipairs(remote.call("utl","get_alerts")) do
          if a.group == "no_train" then found = a end
        end
        -- Default: alert only after 5 minutes unserved → none in the first seconds.
        check("keine „kein zug“-warnung vor ablauf der wartezeit", found == nil,
          serpent.line(remote.call("utl","get_alerts")))
      end
      local recs = st.train.get_schedule().get_records()
      local want = fuel and 7 or 5
      check(tag .. "temporäre halte eingefügt + depot", #recs == want, tostring(#recs) .. " statt " .. want)
    elseif d.state == "loading" then
      check(tag .. "am anbieter angekommen", st.train.station == st.p)
      if fuel then check(tag .. "vorher getankt", seen[tag .. "fuel"] == true) end
      st.wagon.get_inventory(CARGO).insert{name="iron-plate", count=1000}
    elseif d.state == "unloading" then
      check(tag .. "am abnehmer angekommen", st.train.station == st.r)
      remote.call("utl","set_request", st.r.unit_number, 1, nil)
      st.wagon.get_inventory(CARGO).clear()
    end
  end
  if fuel and d and d.state == "to_provider" and st.train.station == st.f and not seen[tag .. "fuel"] then
    seen[tag .. "fuel"] = true
    set_fuel(150) -- fill up → fuel_full
  end
  if not d and seen[tag .. "unloading"] and remote.call("utl","idle_train_count") == 1 then
    check(tag .. "lieferung abgeschlossen", remote.call("utl","delivery_count") == 0)
    check(tag .. "nur depot-halt übrig", #st.train.get_schedule().get_records() == 1)
    check(tag .. "zuggruppe unverändert", st.train.get_schedule().group == "UTL-Test")
    check(tag .. "zug wieder frei im depot", st.train.station == st.d)
    return true
  end
  return false
end

function train_test_step()
  local tick = game.tick
  if st.round == 1 then
    if delivery_round("R1 ", false) then
      st.round = 2
      set_fuel(5) -- 5 of 150 coal ≈ 3 % < 25 %
      remote.call("utl","set_request", st.r.unit_number, 1, {type="item", name="iron-plate"}, 1000)
    end
  elseif st.round == 2 then
    if delivery_round("R2 ", true) then
      st.round = 3
      set_fuel(5)
      -- R3b: "Refuel up to 60 %" – the train should drive on without full locomotives and before the 30 s of inactivity
      remote.call("utl", "set_map_config", "utl-fuel-target", 60)
      remote.call("utl","copy_settings", st.d.unit_number, st.d2.unit_number) -- triggers the depot check
      remote.call("utl","configure_station", st.d.unit_number, {mode="depot"})
    end
  elseif st.round == 3 then
    if st.train.station == st.f and not st.seen.r3fuel then
      st.seen.r3fuel = true
      check("R3 depot-zug ohne auftrag zur tankstelle", remote.call("utl","delivery_count") == 0 and remote.call("utl","idle_train_count") == 0)
      set_fuel(100) -- 100 of 150 ≈ 67 %: above the target of 60 %, but not full
      st.r3fuel_tick = tick
    elseif st.seen.r3fuel and not st.seen.r3left and st.train.station ~= st.f then
      st.seen.r3left = true
      local waited = tick - st.r3fuel_tick
      check("R3b tanken bis 60 %: weiter ohne volle loks", waited < 900, waited .. " ticks")
      remote.call("utl", "set_map_config", "utl-fuel-target", 100)
    elseif st.seen.r3fuel and remote.call("utl","idle_train_count") == 1 then
      check("R3 nach dem tanken zurück im depot", st.train.station == st.d)
      st.round = 4
      st.wagon.get_inventory(CARGO).insert{name="copper-plate", count=300}
      remote.call("utl","configure_station", st.d.unit_number, {mode="depot"}) -- check the depot again
    end
  elseif st.round == 4 then
    if st.train.station == st.c and not st.seen.r4clean then
      st.seen.r4clean = true
      check("R4 restladung: zug zur cleanup-station", remote.call("utl","idle_train_count") == 0)
      st.wagon.get_inventory(CARGO).clear()
    elseif st.seen.r4clean and remote.call("utl","idle_train_count") == 1 then
      check("R4 nach dem cleanup frei im depot", st.train.station == st.d)
      -- Round 5: D only for trains up to length 2 (the test train has 3) → move to D2 with the same name.
      st.round = 5
      st.d2.backer_name = "UTL-D"
      remote.call("utl","configure_station", st.d.unit_number, {max_train_length=2})
    end
  elseif st.round == 5 then
    if not st.seen.r5moving and st.train.station ~= st.d then
      st.seen.r5moving = true
      check("R5 zu langer zug verlässt depot", remote.call("utl","idle_train_count") == 0)
    elseif st.seen.r5moving and remote.call("utl","idle_train_count") == 1 then
      check("R5 zug steht frei im passenden depot", st.train.station == st.d2, st.train.station and st.train.station.position.y)
      check("R5 fahrplan unverändert (nur depot-halt)", #st.train.get_schedule().get_records() == 1)
      -- Round 6: D2 loses the depot role (but is still called "UTL-D") → the train moves to D.
      st.round = 6
      remote.call("utl","configure_station", st.d.unit_number, {max_train_length=0})
      -- reachable real depot of the same name in the direction of travel (straight line without a loop)
      st.d3 = game.surfaces["nauvis"].create_entity{name="utl-train-stop", position={63,-45},
        direction=defines.direction.north, force=game.forces["player"], raise_built=true}
      st.d3.backer_name = "UTL-D"
      remote.call("utl","configure_station", st.d3.unit_number, {mode="depot"})
      remote.call("utl","configure_station", st.d2.unit_number, {mode="station", provide=false, request=false})
    end
  elseif st.round == 6 then
    if not st.seen.r6moving and st.train.station ~= st.d2 then
      st.seen.r6moving = true
      check("R6 zug verlässt haltestelle ohne depot-rolle", remote.call("utl","idle_train_count") == 0)
    elseif st.seen.r6moving and remote.call("utl","idle_train_count") == 1 then
      check("R6 zug steht frei im echten depot", st.train.station == st.d3)
      -- Round 7: network "leer" without trains → alert "no train" only after 5 minutes.
      st.round = 7
      local surface, force = game.surfaces["nauvis"], game.forces["player"]
      local req = surface.create_entity{name="utl-train-stop", position={59,-70}, direction=defines.direction.south, force=force, raise_built=true}
      local prov = surface.create_entity{name="utl-train-stop", position={63,70}, direction=defines.direction.north, force=force, raise_built=true}
      local cc = surface.create_entity{name="constant-combinator", position={65,70}, force=force}
      cc.get_control_behavior().get_section(1).set_slot(1, {value={type="item", name="coal", quality="normal"}, min=5000})
      cc.get_wire_connector(W.circuit_green, true).connect_to(prov.get_wire_connector(W.circuit_green, true))
      remote.call("utl","configure_station", prov.unit_number, {mode="station", provide=true, request=false, network="leer"})
      remote.call("utl","configure_station", req.unit_number, {mode="station", provide=false, request=true, network="leer", request_threshold=100})
      remote.call("utl","set_request", req.unit_number, 1, {type="item", name="coal"}, 2000)
      st.r7_start = game.tick
    end
  elseif st.round == 7 then
    local found
    for _, a in ipairs(remote.call("utl","get_alerts")) do
      if a.group == "no_train" then found = a end
    end
    local elapsed = game.tick - st.r7_start
    if found or elapsed > 5 * 3600 + 1800 then
      check("R7 warnung „kein zug“ nach ablauf der wartezeit", found and elapsed >= 5 * 3600, "nach " .. elapsed .. " ticks")
      -- Round 8: directly the next job – after unloading the demand still exists.
      st.round = 8
      remote.call("utl","set_request", st.r.unit_number, 1, {type="item", name="iron-plate"}, 1000)
    end
  elseif st.round == 8 then
    local d = remote.call("utl","get_deliveries")[1]
    if d and not st.seen["R8 " .. d.id .. d.state] then
      st.seen["R8 " .. d.id .. d.state] = true
      if d.state == "loading" then
        st.wagon.get_inventory(CARGO).insert{name="iron-plate", count=1000}
      elseif d.state == "unloading" then
        st.wagon.get_inventory(CARGO).clear()
        if st.r8_first then remote.call("utl","set_request", st.r.unit_number, 1, nil) end
        st.r8_first = st.r8_first or d.id
      elseif d.state == "to_provider" and st.r8_first and d.id ~= st.r8_first then
        check("R8 direkt der nächste auftrag (ohne depot)", d.chained == true and remote.call("utl","chained_count") >= 1,
          serpent.line(d))
      end
    end
    if not d and st.r8_first and remote.call("utl","idle_train_count") >= 1 and st.seen.r8_done == nil then
      st.seen.r8_done = true
      -- Round 9: several items – the provider has iron and copper, the requester needs both.
      st.round = 9
      st.pcc.get_control_behavior().get_section(1).set_slot(2, {value={type="item", name="copper-plate", quality="normal"}, min=2000})
      remote.call("utl","set_request", st.r.unit_number, 1, {type="item", name="iron-plate"}, 800)
      remote.call("utl","set_request", st.r.unit_number, 2, {type="item", name="copper-plate"}, 600)
    end
  elseif st.round == 9 then
    local d = remote.call("utl","get_deliveries")[1]
    if d and not st.seen["R9 " .. d.state] then
      st.seen["R9 " .. d.state] = true
      if d.state == "to_provider" then
        check("R9 eine lieferung mit zwei waren", d.manifest["item|iron-plate|normal"] == 800
          and d.manifest["item|copper-plate|normal"] == 600, serpent.line(d.manifest))
      elseif d.state == "loading" then
        st.wagon.get_inventory(CARGO).insert{name="iron-plate", count=800}
        st.wagon.get_inventory(CARGO).insert{name="copper-plate", count=600}
      elseif d.state == "unloading" then
        remote.call("utl","set_request", st.r.unit_number, 1, nil)
        remote.call("utl","set_request", st.r.unit_number, 2, nil)
        st.wagon.get_inventory(CARGO).clear()
      end
    end
    if not d and st.seen["R9 unloading"] and not st.seen.r9_done then
      st.seen.r9_done = true
      check("R9 beide waren geliefert", true)
      build_fluid_test()
      st.round = 10
    end
  elseif st.round == 10 then
    local d
    for _, x in ipairs(remote.call("utl","get_deliveries")) do if x.manifest["fluid|water|normal"] then d = x end end
    if d and not st.seen["R10 " .. d.state] then
      st.seen["R10 " .. d.state] = true
      if d.state == "to_provider" then
        check("R10 flüssigkeit: lieferung wasser", d.manifest["fluid|water|normal"] == 20000, serpent.line(d.manifest))
      elseif d.state == "loading" then
        st.fwagon.insert_fluid{name="water", amount=20000}
      elseif d.state == "unloading" then
        remote.call("utl","set_request", st.fr.unit_number, 1, nil)
        st.fwagon.clear_fluid_inside()
      end
    end
    if not d and st.seen["R10 unloading"] and st.ftrain.station == st.fd then
      check("R10 flüssigkeitszug zurück im depot", true)
      -- Round 11: cleanup filter. A cleanup for items only is closer, one for water only is further
      -- away: leftover water has to go to the water cleanup. Then steam, which nobody accepts: the train waits
      -- until the filter is extended (new attempt by heartbeat).
      local s, force = game.surfaces["nauvis"], game.forces["player"]
      local function stop(name, y)
        local e = s.create_entity{ name = "utl-train-stop", position = { 89, y }, direction = defines.direction.south, force = force, raise_built = true }
        e.backer_name = name
        return e
      end
      st.fci = stop("UTL-FC-Items", 20)
      st.fcw = stop("UTL-FC-Wasser", 40)
      remote.call("utl", "configure_station", st.fci.unit_number, { mode = "cleanup", network = "fluid",
        cleanup = { all_items = true, all_fluids = false, items = {}, fluids = {} } })
      remote.call("utl", "configure_station", st.fcw.unit_number, { mode = "cleanup", network = "fluid",
        cleanup = { all_items = false, all_fluids = false, items = {}, fluids = { "water" } } })
      st.fwagon.insert_fluid{ name = "water", amount = 5000 }
      remote.call("utl", "configure_station", st.fd.unit_number, { mode = "depot" }) -- check the depot again
      st.round = 11
    end
  elseif st.round == 11 then
    local at = st.ftrain.station
    if at == st.fci and not st.seen.r11_wrong then
      st.seen.r11_wrong = true
      check("R11 wasser nicht zum item-cleanup", false)
    elseif at == st.fcw and not st.seen.r11_water then
      st.seen.r11_water = true
      check("R11 restwasser zum wasser-cleanup", true)
      st.fwagon.clear_fluid_inside()
    elseif st.seen.r11_water and not st.seen.r11_steam and at == st.fd then
      st.seen.r11_steam = true
      st.steam_tick = tick
      st.fwagon.insert_fluid{ name = "steam", amount = 1000 }
      remote.call("utl", "configure_station", st.fd.unit_number, { mode = "depot" })
    elseif st.seen.r11_steam and not st.seen.r11_waited and tick > st.steam_tick + 1200 then
      st.seen.r11_waited = true
      check("R11 dampf ohne passendes cleanup: zug wartet im depot", st.ftrain.station == st.fd)
      remote.call("utl", "configure_station", st.fcw.unit_number,
        { cleanup = { all_items = false, all_fluids = false, items = {}, fluids = { "water", "steam" } } })
    elseif st.seen.r11_waited and at == st.fcw and not st.seen.r11_steam_done then
      st.seen.r11_steam_done = true
      check("R11 nach dem filter-eintrag: dampf zum cleanup (erneuter versuch)", true)
      st.fwagon.clear_fluid_inside()
    elseif st.seen.r11_steam_done and at == st.fd then
      check("R11 danach wieder im depot", true)
      -- Round 12: wagon filters. The provider offers iron and copper, only iron is ordered –
      -- the wagon slots have to be set to iron and the rest has to be locked.
      st.round = 12
      remote.call("utl", "set_request", st.r.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
    end
  elseif st.round == 12 then
    local inv = st.wagon.get_inventory(CARGO)
    local d = remote.call("utl","get_deliveries")[1]
    if d and not st.seen["R12 " .. d.state] then
      st.seen["R12 " .. d.state] = true
      if d.state == "to_provider" then
        local f = inv.get_filter(1)
        check("R12 ladefilter auf die bestellte ware", f ~= nil and f.name == "iron-plate", f and f.name or "kein filter")
        check("R12 übrige slots gesperrt", inv.get_bar() <= #inv, inv.get_bar() .. " von " .. #inv)
        check("R12 fremde ware wird nicht angenommen", inv.can_insert{ name = "copper-plate", count = 1 } == false)
      elseif d.state == "loading" then
        check("R12 bestellte ware passt hinein", inv.insert{ name = "iron-plate", count = 1000 } == 1000)
      elseif d.state == "unloading" then
        remote.call("utl","set_request", st.r.unit_number, 1, nil)
        inv.clear()
      end
    end
    if not d and st.seen["R12 unloading"] and not st.seen.r12_done then
      st.seen.r12_done = true
      check("R12 nach der lieferung sind die filter wieder weg", not inv.is_filtered(), serpent.line(inv.get_filter(1)))
      check("R12 sperre wieder aufgehoben", inv.get_bar() == #inv + 1, inv.get_bar() .. " von " .. #inv)
      -- Round 13: the player's own filter stays untouched.
      st.round = 13
      inv.set_filter(1, { name = "coal", quality = "normal", comparator = "=" })
      remote.call("utl","set_request", st.r.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
    end
  elseif st.round == 13 then
    local inv = st.wagon.get_inventory(CARGO)
    local d = remote.call("utl","get_deliveries")[1]
    if d and not st.seen["R13 " .. d.state] then
      st.seen["R13 " .. d.state] = true
      if d.state == "to_provider" then
        local f = inv.get_filter(1)
        check("R13 eigener filter des spielers bleibt", f ~= nil and f.name == "coal", f and f.name or "kein filter")
        check("R13 keine sperre gesetzt", inv.get_bar() == #inv + 1, inv.get_bar() .. " von " .. #inv)
        -- Round 14 right here: cancel the delivery (manual mode) → the filters have to be gone.
        inv.set_filter(1, nil)
        st.train.manual_mode = true
      end
    end
    if st.seen["R13 to_provider"] and not st.seen.r13_done and remote.call("utl","delivery_count") == 0 then
      st.seen.r13_done = true
      check("R14 abbruch räumt die filter", not inv.is_filtered() and inv.get_bar() == #inv + 1,
        serpent.line(inv.get_filter(1)) .. " bar " .. inv.get_bar())
      remote.call("utl","set_request", st.r.unit_number, 1, nil)
      st.train.manual_mode = false
      -- Round 15: job output. At the provider the job has to be there with positive values while loading, at
      -- the requester with negative values while unloading; without a train at the platform no items (GitHub #14).
      st.round = 15
      st.r15_start = tick
    end
  elseif st.round == 15 then
    local function output_signals(stop)
      local found = stop.surface.find_entities_filtered{ name = "utl-station-output",
        area = { { stop.position.x - 3, stop.position.y - 3 }, { stop.position.x + 3, stop.position.y + 3 } } }[1]
      if not found then return nil end
      local section = found.get_control_behavior().get_section(1)
      local out = {}
      for _, filter in pairs(section and section.filters or {}) do
        if filter.value then out[filter.value.name] = filter.min end
      end
      return out
    end
    if not st.seen.r15_started and tick > st.r15_start + 120 then
      st.seen.r15_started = true
      check("R15 ausgabe neben der haltestelle vorhanden", output_signals(st.p) ~= nil)
      remote.call("utl","set_request", st.r.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
    end
    local d = st.seen.r15_started and remote.call("utl","get_deliveries")[1]
    if d and not st.seen["R15 " .. d.state] then
      st.seen["R15 " .. d.state] = true
      if d.state == "to_provider" then
        st.r15_sent = tick -- the heartbeat writes the output, so check right after it
      elseif d.state == "loading" then
        local p = output_signals(st.p)
        check("R15 zug am bahnsteig: nummer, länge, loks und wagen",
          p and p["utl-train-id"] == st.train.id and p["utl-train-length"] == 3
          and p["utl-train-locos"] == 2 and p["utl-train-wagons"] == 1, serpent.line(p))
        check("R15 anbieter zeigt den auftrag positiv", p and p["iron-plate"] == 1000, serpent.line(p))
        st.wagon.get_inventory(CARGO).insert{ name = "iron-plate", count = 1000 }
      elseif d.state == "unloading" then
        local r = output_signals(st.r)
        check("R15 abnehmer zeigt den auftrag negativ", r and r["iron-plate"] == -1000, serpent.line(r))
        remote.call("utl","set_request", st.r.unit_number, 1, nil)
        st.wagon.get_inventory(CARGO).clear()
      end
    end
    if st.r15_sent and not st.seen.r15_checked and tick > st.r15_sent + 60 then
      st.seen.r15_checked = true
      local p, r = output_signals(st.p), output_signals(st.r)
      check("R15 unterwegs: noch keine waren an den ausgaben", p and not p["iron-plate"] and r and not r["iron-plate"],
        serpent.line(p) .. " " .. serpent.line(r))
    end
    if st.seen["R15 unloading"] and not d and not st.seen.r15_done then
      st.seen.r15_done = true
      local p, r = output_signals(st.p), output_signals(st.r)
      check("R15 nach der lieferung ist die ausgabe leer", p and next(p) == nil and r and next(r) == nil,
        serpent.line(p) .. " " .. serpent.line(r))
      -- Round 16: extra networks. Own track at x = 121 with two separate networks "A" and "B"
      -- and a reserve depot (home network "R", extra networks A and B).
      build_network_test()
      st.round = 16
    end
  elseif st.round == 16 then
    local d = remote.call("utl", "get_deliveries")[1]
    local cargo = st.nwagon.get_inventory(CARGO)
    if d then
      local to = d.to or ""
      -- the test does the loading and unloading (as in the other rounds)
      if d.state == "loading" then
        cargo.insert{ name = string.find(to, "UTL-RA", 1, true) and "iron-plate" or "copper-plate", count = 1000 }
      elseif d.state == "unloading" then
        cargo.clear()
      end
      if string.find(to, "UTL-RA", 1, true) and not st.seen.r12_a then
        st.seen.r12_a = true
        check("R16 reserve-zug bedient netz A", d.train_id == st.ntrain.id, tostring(d.train_id))
        -- withdraw the request in A right away, otherwise the train chains delivery after delivery to A
        remote.call("utl", "set_request", st.ra.unit_number, 1, nil)
      elseif string.find(to, "UTL-RB", 1, true) and not st.seen.r12_b then
        st.seen.r12_b = true
        check("R16 derselbe reserve-zug bedient auch netz B", d.train_id == st.ntrain.id, tostring(d.train_id))
        remote.call("utl", "set_request", st.rb.unit_number, 1, nil)
      end
    elseif st.seen.r12_a and not st.seen.r12_next then
      -- network A done: now demand in network B; the same train has to go there as well
      st.seen.r12_next = true
      remote.call("utl", "set_request", st.rb.unit_number, 1, { type = "item", name = "copper-plate" }, 1000)
    elseif st.seen.r12_b and st.ntrain.station == st.nd then
      check("R16 reserve-zug wieder im eigenen depot", true)
      -- counter-check: without a link to B the reserve train must not serve network B
      remote.call("utl", "unlink_networks", st.nd.surface_index, "R", "B")
      remote.call("utl", "set_request", st.rb.unit_number, 1, { type = "item", name = "copper-plate" }, 1000)
      st.round = 17
      st.wait_until = tick + 1200
    end
  elseif st.round == 17 then
    if tick >= st.wait_until then
      check("R17 ohne verbindung keine lieferung in netz B", remote.call("utl", "delivery_count") == 0,
        tostring(remote.call("utl", "delivery_count")))
      -- Round 18: time limits (5 s) with the reserve train in network A
      remote.call("utl", "set_request", st.rb.unit_number, 1, nil)
      remote.call("utl", "set_map_config", "utl-load-timeout", 5)
      remote.call("utl", "set_map_config", "utl-unload-timeout", 5)
      check("R18 standard: fracht oder inaktivität", remote.call("utl", "get_team_config", "player", "timeout_mode") == "or",
        tostring(remote.call("utl", "get_team_config", "player", "timeout_mode")))
      remote.call("utl", "set_map_config", "utl-timeout-mode", "and") -- first check "and"
      st.nwagon.get_inventory(CARGO).clear()
      remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
      st.r18 = { phase = "and" }
      st.round = 18
    end
  elseif st.round == 18 then
    local r = st.r18
    local d = remote.call("utl", "get_deliveries")[1]
    local cargo = st.nwagon.get_inventory(CARGO)
    if r.phase == "and" then
      -- "Cargo and time": fully loaded at once, still only leaves after 5 s; the same at the requester
      if d and d.state == "loading" and not r.and_load then
        r.and_load = tick
        cargo.insert{ name = "iron-plate", count = 1000 }
      elseif d and d.state == "to_requester" and r.and_load and not r.and_left then
        r.and_left = true
        check("R18 fracht und inaktivität: laden dauert mindestens 5 s", tick - r.and_load >= 280, tostring(tick - r.and_load))
      elseif d and d.state == "unloading" and not r.and_unload then
        r.and_unload = tick
        r.and_id = d.id
        cargo.clear()
        -- request gone and "or" from now on: otherwise the chaining would append a new job
        -- (still with "and") right away
        remote.call("utl", "set_request", st.ra.unit_number, 1, nil)
        remote.call("utl", "set_map_config", "utl-timeout-mode", "or")
      elseif r.and_unload and (not d or d.id ~= r.and_id) then
        check("R18 fracht und inaktivität: entladen dauert mindestens 5 s", tick - r.and_unload >= 280, tostring(tick - r.and_unload))
        remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
        r.phase = "partial"
      end
    elseif r.phase == "partial" then
      -- only load 400 of 1000: the train has to leave with 400 after 5 s
      if d and d.state == "loading" and not r.loading then
        r.loading = tick
        cargo.insert{ name = "iron-plate", count = 400 }
      elseif d and d.state == "to_requester" and r.loading then
        local waited = tick - r.loading
        check("R18 inaktivität laden: abfahrt nach ~5 s", waited >= 280 and waited <= 700, tostring(waited))
        check("R18 ladeliste auf das geladene gekürzt", d.manifest["item|iron-plate|normal"] == 400,
          serpent.line(d.manifest))
        r.phase = "unload"
      end
    elseif r.phase == "unload" then
      -- do not unload at the requester: it drives on anyway after 5 s
      if d and d.state == "unloading" and not r.unloading then
        r.unloading = tick
      elseif not d and r.unloading then
        local waited = tick - r.unloading
        check("R18 inaktivität entladen: weiterfahrt nach ~5 s mit rest", waited >= 280 and waited <= 700
          and cargo.get_item_count("iron-plate") > 0, waited .. " " .. cargo.get_item_count("iron-plate"))
        cargo.clear() -- "clear out" the rest so that the train becomes free again
        r.phase = "empty"
      end
    elseif r.phase == "empty" then
      -- empty provider: load nothing → cancelled after 5 s instead of a trip to the requester
      if d and d.state == "loading" and not r.empty then
        r.empty = tick
      elseif not d and r.empty then
        local canceled = false
        for _, a in pairs(remote.call("utl", "get_alerts")) do
          if string.find(a.key, "canceled:", 1, true) then canceled = true end
        end
        check("R18 leerer anbieter: lieferung abgebrochen", canceled and tick - r.empty <= 700, tostring(tick - r.empty))
        remote.call("utl", "set_request", st.ra.unit_number, 1, nil)
        -- Round 19: teams separated – requester of the team "blau" in the same network "A"
        local blau = game.forces["blau"] or game.create_force("blau")
        local s = game.surfaces["nauvis"]
        st.blue = s.create_entity{ name = "utl-train-stop", position = { 119, 20 }, direction = defines.direction.south,
          force = blau, raise_built = true }
        st.blue.backer_name = "UTL-BLAU"
        remote.call("utl", "configure_station", st.blue.unit_number,
          { mode = "station", provide = false, request = true, network = "A", request_threshold = 100 })
        remote.call("utl", "set_request", st.blue.unit_number, 1, { type = "item", name = "iron-plate" }, 1000)
        -- links per team: "blau" can link A ↔ B although "player" has R ↔ A
        local surf = st.blue.surface_index
        check("R19 netzverbindungen je team getrennt",
          remote.call("utl", "link_networks", surf, "A", "B", "blau") == "link-limit" -- blau has no research
          and (remote.call("utl", "get_network_star", surf, "A", "blau") --[[@as table]]).role == nil
          and (remote.call("utl", "get_network_star", surf, "A") --[[@as table]]).role == "partner",
          serpent.line(remote.call("utl", "get_network_star", surf, "A")))
        st.round = 19
        st.wait_until = tick + 1500
      end
    end
  elseif st.round == 19 then
    local wrong = false
    for _, d in pairs(remote.call("utl", "get_deliveries")) do
      if d.to == "UTL-BLAU" then wrong = true end
    end
    if wrong then
      check("R19 zug beliefert kein fremdes team", false, "lieferung an UTL-BLAU")
      st.done = true
    elseif tick >= st.wait_until then
      check("R19 zug beliefert kein fremdes team", true)
      st.r20 = build_cleanup_limit_test(151, "UTL-Q", false)
      st.qc = st.r20.qc
      st.r25 = build_cleanup_limit_test(181, "UTL-M", true)
      st.round = 20
    end
  elseif st.round == 20 then
    -- Train limit at the cleanup: UTL drives by waypoint, so it has to count the trains on the
    -- way itself. Never more than "limit" standing there + on the way.
    -- R20 (train limit) and R25 ("max. trains") run at the same time on tracks of their own
    local function watch(r)
      local here = r.qc.trains_count + remote.call("utl", "pending_trains", r.qc.unit_number)
      if here > r.max then r.max = here end
      local depot = r.qd.trains_count + remote.call("utl", "pending_trains", r.qd.unit_number)
      if depot > (r.depot_max or 0) then r.depot_max = depot end
      -- the test empties the cleanup itself (in the game inserters do that)
      for _, wagon in ipairs(r.wagons) do
        if wagon.valid and wagon.train.station == r.qc then wagon.get_inventory(CARGO).clear() end
      end
      r.empty = 0
      for _, wagon in ipairs(r.wagons) do
        if wagon.valid and wagon.get_inventory(CARGO).is_empty() then r.empty = r.empty + 1 end
      end
      -- Checked enough as soon as one train has been emptied by itself: that UTL assigns the trip
      -- at all (otherwise the limit would be kept trivially) and that two are never allowed at once.
      return (r.empty >= 1 and r.max >= 1) or tick >= r.deadline
    end
    local r, r25 = st.r20, st.r25
    local done20, done25 = watch(r), watch(r25)
    if done20 and done25 then
      local empty = r.empty
      check("R20 zuglimit am cleanup eingehalten (stehend + unterwegs)", r.max <= 1,
        "höchstens " .. r.max .. " gleichzeitig")
      check("R20 von Hand beladener Zug wird selbst zum Cleanup geschickt", empty >= 1 and r.max >= 1,
        empty .. " von 2 geleert, max " .. r.max)
      check("R25 max. züge am cleanup eingehalten (ohne zuglimit)", r25.max <= 1 and r25.qc.trains_limit >= 4294967295,
        "höchstens " .. r25.max .. " gleichzeitig, zuglimit " .. r25.qc.trains_limit)
      check("R25 cleanup mit max. züge wird angefahren", r25.empty >= 1 and r25.max >= 1,
        r25.empty .. " von 2 geleert, max " .. r25.max)
      check("R25 max. züge am depot eingehalten (ohne zuglimit)", (r25.depot_max or 0) <= 2,
        "höchstens " .. tostring(r25.depot_max) .. " gleichzeitig")
      -- Round 21: top up. Without a time limit the train waits at the provider as long as the manifest
      -- is not full – so there is time to check whether the new demand ends up there.
      remote.call("utl", "set_map_config", "utl-load-timeout", 0)
      remote.call("utl", "set_map_config", "utl-unload-timeout", 0)
      remote.call("utl", "set_map_config", "utl-top-up", true)
      st.nwagon.get_inventory(CARGO).clear()
      -- Fresh train on the reserve track: the old one finds no way back after R18/R20
      -- (no_path), and a train without a depot does not count as free.
      if st.ntrain.valid then
        for _, wagen in pairs(st.ntrain.carriages) do wagen.destroy() end
      end
      do
        local s21 = game.surfaces["nauvis"]
        local f21 = game.forces["player"]
        local l1 = s21.create_entity{ name = "locomotive", position = { 121, 0 }, direction = defines.direction.north, force = f21 }
        st.nwagon = s21.create_entity{ name = "cargo-wagon", position = { 121, 7 }, direction = defines.direction.north, force = f21 }
        local l2 = s21.create_entity{ name = "locomotive", position = { 121, 14 }, direction = defines.direction.south, force = f21 }
        for _, l in ipairs({ l1, l2 }) do if l then l.insert{ name = "coal", count = 150 } end end
        st.ntrain = l1 and l1.train
        if st.ntrain then
          local sch = st.ntrain.get_schedule()
          sch.add_record{ station = "UTL-RD", wait_conditions = { { type = "inactivity", ticks = 120 } } }
          sch.go_to_station(1)
          st.ntrain.manual_mode = false
        end
      end
      remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 500)
      st.r21 = { phase = "wait", deadline = tick + 5400 }
      st.round = 21
    end
  elseif st.round == 21 then
    local r = st.r21
    local list = remote.call("utl", "get_deliveries") --[[@as table]]
    local KEY = "item|iron-plate|normal"
    -- Only count deliveries to the requester of this round: after unloading UTL appends the next
    -- job to the train right away (chaining), which would otherwise be mistaken for the old one.
    local d, mine = nil, {}
    for _, entry in pairs(list) do
      if entry.requester == st.ra.unit_number then
        mine[#mine + 1] = entry
        if d == nil or (r.id and entry.id == r.id) then d = entry end
      end
    end
    local function by_id(id)
      for _, entry in pairs(list) do
        if entry.id == id then return entry end
      end
      return nil
    end
    if r.phase == "wait" then
      if d and (d.state == "to_provider" or d.state == "loading") then
        r.id, r.first = d.id, d.manifest[KEY] or 0
        -- demand grows while the train is already on the way / at the provider
        remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 1500)
        r.phase = "grow"
        r.deadline = tick + 3600
      end
      if r.phase == "wait" and tick >= r.deadline then
        local ra, pa = station_info(st.ra.unit_number), station_info(st.pa.unit_number)
        check("R21 nachladen: lieferung kam zustande", false,
          "frei=" .. remote.call("utl", "idle_train_count")
          .. " zug=" .. (st.ntrain.valid and (st.ntrain.state .. "/" .. tostring(st.ntrain.station and st.ntrain.station.backer_name)) or "weg")
          .. " ladung=" .. serpent.line(st.ntrain.valid and st.ntrain.get_contents() or {})
          .. " bedarf=" .. serpent.line(ra and ra.request) .. " angebot=" .. serpent.line(pa and pa.provide))
        st.done = true
      end
    elseif r.phase == "grow" then
      local menge = d and d.manifest[KEY] or 0
      if d and d.id == r.id and menge > r.first then
        check("R21 nachladen: ladeliste der laufenden lieferung wächst", true, r.first .. " -> " .. menge)
        check("R21 nachladen: kein zweiter zug losgeschickt", #mine == 1, tostring(#mine))
        -- the wait condition at the provider stop has to demand the new amount
        local wanted = nil
        local schedule = st.ntrain.valid and st.ntrain.get_schedule()
        if schedule then
          for i = 1, schedule.get_record_count() or 0 do
            local record = schedule.get_record({ schedule_index = i })
            if record and record.station == "UTL-PA" then
              for _, condition in pairs(schedule.get_wait_conditions({ schedule_index = i }) or {}) do
                if condition.condition and condition.condition.constant then wanted = condition.condition.constant end
              end
            end
          end
        end
        check("R21 nachladen: wartebedingung am anbieter angepasst", wanted == menge,
          tostring(wanted) .. " statt " .. tostring(menge))
        -- Next case: a second item is added. The provider offers copper too from now on.
        local s21 = game.surfaces["nauvis"]
        local umkreis = { { st.pa.position.x, st.pa.position.y - 3 }, { st.pa.position.x + 5, st.pa.position.y + 3 } }
        local cc = s21.find_entities_filtered({ name = "constant-combinator", area = umkreis })[1]
        if cc then
          cc.get_control_behavior().get_section(1)
            .set_slot(2, { value = { type = "item", name = "copper-plate", quality = "normal" }, min = 5000 })
        end
        remote.call("utl", "set_request", st.ra.unit_number, 2, { type = "item", name = "copper-plate" }, 800)
        r.grown = menge
        r.phase = "second"
        r.deadline = tick + 3600
      elseif tick >= r.deadline then
        check("R21 nachladen: ladeliste der laufenden lieferung wächst", false,
          "blieb bei " .. tostring(menge) .. ", " .. serpent.line(list))
        st.done = true
      end
    elseif r.phase == "second" then
      local COPPER = "item|copper-plate|normal"
      local eigene = by_id(r.id)
      local kupfer = eigene and eigene.manifest[COPPER] or 0
      if eigene and kupfer > 0 then
        local eisen = eigene.manifest[KEY] or 0
        check("R21 nachladen: zweite ware kommt auf dieselbe ladeliste", kupfer == 800, tostring(kupfer))
        check("R21 nachladen: erste ware bleibt erhalten", eisen == r.grown,
          tostring(eisen) .. " statt " .. tostring(r.grown))
        -- Next case: more demand than fits into the train (1 wagon = 40 slots × 100 = 4000)
        remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 20000)
        r.phase = "cap"
        r.deadline = tick + 3600
      elseif tick >= r.deadline then
        local pa, ra = station_info(st.pa.unit_number), station_info(st.ra.unit_number)
        check("R21 nachladen: zweite ware kommt auf dieselbe ladeliste", false,
          "Ladeliste " .. serpent.line(eigene and eigene.manifest)
          .. " Angebot " .. serpent.line(pa and pa.provide)
          .. " Bedarf " .. serpent.line(ra and ra.request)
          .. " Zustand " .. tostring(eigene and eigene.state))
        st.done = true
      end
    elseif r.phase == "cap" then
      -- The wagon has 40 slots of 100 each. Iron and copper together must not exceed them.
      local eigene = by_id(r.id)
      local eisen = eigene and eigene.manifest[KEY] or 0
      local kupfer = eigene and eigene.manifest["item|copper-plate|normal"] or 0
      local slots = math.ceil(eisen / 100) + math.ceil(kupfer / 100)
      if eigene and slots >= 40 then
        check("R21 nachladen: nicht mehr als in den Zug passt", slots == 40,
          slots .. " Slots (" .. eisen .. " Eisen, " .. kupfer .. " Kupfer)")
        check("R21 nachladen: immer noch nur ein Zug", #mine == 1, tostring(#mine))
        -- Now really load: the train has to leave and finish the delivery cleanly
        local inv = st.nwagon.get_inventory(CARGO)
        inv.insert{ name = "iron-plate", count = eisen }
        if kupfer > 0 then inv.insert{ name = "copper-plate", count = kupfer } end
        r.phase = "deliver"
        r.deadline = tick + 5400
      elseif tick >= r.deadline then
        check("R21 nachladen: nicht mehr als in den Zug passt", false,
          "nur " .. slots .. " Slots belegt (erwartet 40)")
        st.done = true
      end
    elseif r.phase == "deliver" then
      local eigene = by_id(r.id)
      if eigene and eigene.state == "unloading" then
        st.nwagon.get_inventory(CARGO).clear() -- the requester has no inserters
      elseif not eigene then
        local ra = station_info(st.ra.unit_number)
        check("R21 nachgeladene lieferung sauber abgeschlossen", true)
        -- reservations have to be gone: the requester requests the full amount again
        check("R21 nach dem entladen keine reste in den reservierungen",
          ra ~= nil and (ra.request[KEY] or 0) > 0, serpent.line(ra and ra.request))
        -- Counter-check: with topping up turned off the manifest must not grow.
        -- First let everything come to rest, otherwise the next delivery starts with a full
        -- load right away (then nothing could be added even with topping up).
        remote.call("utl", "set_map_config", "utl-top-up", false)
        remote.call("utl", "set_request", st.ra.unit_number, 1, nil)
        remote.call("utl", "set_request", st.ra.unit_number, 2, nil)
        -- time limit on again for a moment: otherwise the chained job waits forever for cargo
        -- that nobody fills in during the test.
        remote.call("utl", "set_map_config", "utl-load-timeout", 5)
        st.nwagon.get_inventory(CARGO).clear()
        r.phase = "off-idle"
        r.deadline = tick + 5400
      elseif tick >= r.deadline then
        check("R21 nachgeladene lieferung sauber abgeschlossen", false,
          "Zustand " .. tostring(eigene and eigene.state) .. ", " .. serpent.line(list))
        st.done = true
      end
    elseif r.phase == "off-idle" then
      -- wait until no delivery is running at this requester any more
      -- Finish running trips: load at the provider, empty at the requester.
      -- A time limit set afterwards does not help here, the wait conditions are
      -- already in the schedule.
      for _, entry in pairs(mine) do
        if entry.state == "loading" then
          for key, menge in pairs(entry.manifest) do
            if key == KEY then st.nwagon.get_inventory(CARGO).insert{ name = "iron-plate", count = menge } end
          end
        elseif entry.state == "unloading" then
          st.nwagon.get_inventory(CARGO).clear()
        end
      end
      if #mine == 0 then
        st.nwagon.get_inventory(CARGO).clear()
        remote.call("utl", "set_map_config", "utl-load-timeout", 0) -- off again for the counter-check
        remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 500)
        r.id = nil
        r.phase = "off-wait"
        r.deadline = tick + 5400
      elseif tick >= r.deadline then
        check("R21 gegenprobe: lieferungen kamen zur ruhe", false, serpent.line(mine))
        st.done = true
      end
    elseif r.phase == "off-wait" then
      local neue = mine[1]
      if neue and (neue.state == "to_provider" or neue.state == "loading") then
        r.id, r.first = neue.id, neue.manifest[KEY] or 0
        remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 1500)
        r.phase = "off-check"
        r.deadline = tick + 1800
      elseif tick >= r.deadline then
        check("R21 gegenprobe: zweite lieferung kam zustande", false, serpent.line(list))
        st.done = true
      end
    elseif r.phase == "off-check" then
      local eigene = by_id(r.id)
      local menge = eigene and eigene.manifest[KEY] or r.first
      if tick >= r.deadline then
        check("R21 mit abgeschaltetem nachladen bleibt die ladeliste gleich",
          menge == r.first and r.first < 4000,
          tostring(r.first) .. " -> " .. tostring(menge) .. " (Zug fasst 4000)")
        -- Round 22: cleanup gives back. First let everything come to rest, then short time limits:
        -- a trip without cargo cancels itself after 5 s, so one choice of provider after the
        -- other can be checked.
        remote.call("utl", "set_request", st.ra.unit_number, 1, nil)
        remote.call("utl", "set_request", st.ra.unit_number, 2, nil)
        remote.call("utl", "set_map_config", "utl-load-timeout", 5)
        remote.call("utl", "set_map_config", "utl-unload-timeout", 5)
        st.r22 = { phase = "drain", deadline = tick + 7200 }
        st.round = 22
      end
    end
  elseif st.round == 22 then
    -- The reserve track is a dead end without a loop: only go to train stops in the direction of
    -- travel and do not let a trip be cancelled at the provider (otherwise the train no longer gets
    -- into the depot "the right way round", no_path). So the test finishes every trip itself.
    -- Layout: depot RD (northbound, y -9) · cleanup RC as a provider (southbound, y 28, in front of the
    -- requester) · requester RA (southbound, y 40) · cleanup RC2 for the leftover cargo (southbound, y 50).
    local r = st.r22
    local list = remote.call("utl", "get_deliveries") --[[@as table]]
    local d = nil
    for _, entry in pairs(list) do
      if entry.requester == st.ra.unit_number then d = entry end
    end
    local inv = st.nwagon.valid and st.nwagon.get_inventory(CARGO)
    local function request(name, count)
      remote.call("utl", "set_request", st.ra.unit_number, 1, name and { type = "item", name = name } or nil, count)
    end
    local function fail(name, info)
      check(name, false, info)
      st.done = true
    end
    --- Finish a trip: load what was ordered at the provider, empty at the requester.
    local function feed(entry)
      if not inv then return end
      r.fed = r.fed or {}
      if entry.state == "loading" and not r.fed[entry.id] then
        r.fed[entry.id] = true
        for key, amount in pairs(entry.manifest) do
          local _, name = string.match(key, "^(%a+)|([^|]+)")
          if name then inv.insert{ name = name, count = amount } end
        end
      elseif entry.state == "unloading" then
        inv.clear()
      end
    end
    local at_depot = st.ntrain.valid and st.ntrain.station == st.nd
    if r.phase == "drain" then
      for _, entry in pairs(list) do feed(entry) end
      if #list == 0 and at_depot then
        if inv then inv.clear() end
        local s22, f22 = game.surfaces["nauvis"], game.forces["player"]
        local function stop22(name, y)
          local e = s22.create_entity{ name = "utl-train-stop", position = { 119, y }, direction = defines.direction.south,
            force = f22, raise_built = true }
          e.backer_name = name
          return e
        end
        st.rc = stop22("UTL-RC", 28)
        st.rc2 = stop22("UTL-RC2", 50)
        -- a constant combinator plays the chest contents of the cleanup RC
        st.rc_cc = s22.create_entity{ name = "constant-combinator", position = { 116, 28 }, force = f22 }
        -- Copper instead of iron: in R18 iron was left over at RA and is still blocked for cleanups
        -- going there (way-back block, 5 min) – that would distort the rank test
        st.rc_cc.get_control_behavior().get_section(1).set_slot(1,
          { value = { type = "item", name = "copper-plate", quality = "normal" }, min = 3000 })
        st.rc_cc.get_wire_connector(W.circuit_green, true).connect_to(st.rc.get_wire_connector(W.circuit_green, true))
        remote.call("utl", "configure_station", st.rc.unit_number, { mode = "cleanup", network = "R" })
        remote.call("utl", "configure_station", st.rc2.unit_number, { mode = "cleanup", network = "R" })
        r.phase, r.deadline = "off", tick + 180
      elseif tick >= r.deadline then
        fail("R22 vorbereitung: zug ist frei im depot", serpent.line(list))
      end
    elseif r.phase == "off" and tick >= r.deadline then
      local rc = station_info(st.rc.unit_number)
      check("R22 cleanup ohne häkchen bietet nichts an", rc ~= nil and next(rc.provide) == nil,
        serpent.line(rc and rc.provide))
      remote.call("utl", "configure_station", st.rc.unit_number, { cleanup = { offer = "reserve" } })
      r.phase, r.deadline = "reserve", tick + 180
    elseif r.phase == "reserve" and tick >= r.deadline then
      local rc = station_info(st.rc.unit_number)
      check("R22 cleanup mit häkchen bietet seinen inhalt an",
        rc ~= nil and (rc.provide["item|copper-plate|normal"] or 0) == 3000, serpent.line(rc and rc.provide))
      check("R22 häkchen setzen behält die übrigen cleanup-einstellungen",
        rc ~= nil and rc.config.cleanup.all_items == true, serpent.line(rc and rc.config.cleanup))
      request("copper-plate", 500)
      r.phase, r.deadline = "reserve-pick", tick + 3600
    elseif r.phase == "reserve-pick" then
      if d and not r.picked then
        r.picked = true
        check("R22 reserve: normaler anbieter geht vor", d.from == "UTL-PA", tostring(d.from))
        request(nil)
      end
      for _, entry in pairs(list) do feed(entry) end
      if r.picked and #list == 0 and at_depot then
        remote.call("utl", "configure_station", st.rc.unit_number, { cleanup = { offer = "first" } })
        request("copper-plate", 500)
        r.phase, r.deadline = "first-pick", tick + 3600
      elseif tick >= r.deadline then
        fail("R22 reserve: fahrt vom normalen anbieter", "picked=" .. tostring(r.picked) .. " " .. serpent.line(list))
      end
    elseif r.phase == "first-pick" then
      if d then
        check("R22 zuerst leeren: cleanup geht vor", d.from == "UTL-RC", tostring(d.from))
        r.id = d.id
        r.phase, r.deadline = "leftover", tick + 7200
      elseif tick >= r.deadline then
        fail("R22 zuerst leeren: lieferung kam zustande", "frei=" .. remote.call("utl", "idle_train_count")
          .. " " .. serpent.line(list))
      end
    elseif r.phase == "leftover" then
      -- Load 500 copper at the cleanup RC; the requester only takes 300: 200 stay in the train as
      -- a leftover → way-back block for copper at this requester. (Foreign items cannot be slipped in as a
      -- leftover: the wagon filters only let what was ordered into the wagon.)
      local own = nil
      for _, entry in pairs(list) do if entry.id == r.id then own = entry end end
      if own and own.state == "loading" and not r.loaded and inv then
        inv.insert{ name = "copper-plate", count = 500 }
        r.loaded = true
      elseif own and own.state == "unloading" and not r.unloaded and inv then
        inv.remove{ name = "copper-plate", count = 300 }
        request(nil)
        r.unloaded = true
      end
      -- leftover at the cleanup RC2 (behind the requester) – the test empties the wagon there
      if st.ntrain.valid and st.ntrain.station then
        r.visits = r.visits or {}
        r.visits[st.ntrain.station.backer_name] = true
      end
      if r.unloaded and st.ntrain.valid and st.ntrain.station == st.rc2 and inv then
        r.cleaned = true
        inv.clear()
      end
      if r.cleaned and not own and #list == 0 and at_depot and inv and inv.is_empty() then
        -- only the cleanup RC has copper now: take the copper away from the normal provider PA
        local umkreis = { { st.pa.position.x, st.pa.position.y - 3 }, { st.pa.position.x + 5, st.pa.position.y + 3 } }
        local pa_cc = game.surfaces["nauvis"].find_entities_filtered({ name = "constant-combinator", area = umkreis })[1]
        if pa_cc then pa_cc.get_control_behavior().get_section(1).clear_slot(2) end
        request("copper-plate", 300)
        r.phase, r.deadline = "block", tick + 1500
      elseif tick >= r.deadline then
        fail("R22 rest: zug bringt die restladung zum cleanup", serpent.line(list) .. " station="
          .. tostring(st.ntrain.valid and st.ntrain.station and st.ntrain.station.backer_name)
          .. " besucht=" .. serpent.line(r.visits) .. " ladung=" .. serpent.line(inv and inv.get_contents())
          .. " geladen=" .. tostring(r.loaded) .. " entladen=" .. tostring(r.unloaded))
      end
    elseif r.phase == "block" then
      if d then
        fail("R22 rückweg-sperre: cleanup bringt den rest nicht gleich zurück", "lieferung von " .. tostring(d.from))
      elseif tick >= r.deadline then
        -- only meaningful if the train was free the whole time
        check("R22 rückweg-sperre: cleanup bringt den rest nicht gleich zurück",
          remote.call("utl", "idle_train_count") >= 1, "frei=" .. remote.call("utl", "idle_train_count"))
        request(nil)
        -- Round 23: the job output reports loading and unloading (signals utl-loading/utl-unloading)
        remote.call("utl", "set_request", st.ra.unit_number, 1, { type = "item", name = "iron-plate" }, 500)
        st.r23 = { phase = "output", deadline = tick + 7200 }
        st.round = 23
      end
    end
  elseif st.round == 23 then
    local r = st.r23
    if r.phase == "output" then
      local function output_of(stop)
        local found = stop.surface.find_entities_filtered{ name = "utl-station-output",
          area = { { stop.position.x - 3, stop.position.y - 3 }, { stop.position.x + 3, stop.position.y + 3 } } }[1]
        local out = {}
        local section = found and found.get_control_behavior().get_section(1)
        for _, filter in pairs(section and section.filters or {}) do
          if filter.value then out[filter.value.name] = filter.min end
        end
        return out
      end
      local d = nil
      for _, entry in pairs(remote.call("utl", "get_deliveries") --[[@as table]]) do
        if entry.requester == st.ra.unit_number then d = entry end
      end
      local inv = st.nwagon.valid and st.nwagon.get_inventory(CARGO)
      -- "Trains on their way here": at the provider during the approach, at the requester after loading
      if d and d.state == "to_provider" and output_of(st.pa)["utl-trains-incoming"] == 1 then r.seen_in_p = true end
      if d and d.state == "to_requester" and output_of(st.ra)["utl-trains-incoming"] == 1 then r.seen_in_r = true end
      if d and d.state == "loading" and not r.seen_load then
        local out = output_of(st.pa)
        r.seen_load = true
        check("R23 auftrags-ausgabe am anbieter: zug lädt", out["utl-loading"] == 1 and out["utl-unloading"] == nil
          and out["utl-trains-incoming"] == nil, serpent.line(out))
        if inv then inv.insert{ name = "iron-plate", count = 500 } end
      elseif d and d.state == "unloading" and not r.seen_unload then
        local out = output_of(st.ra)
        r.seen_unload = true
        check("R23 auftrags-ausgabe am abnehmer: zug entlädt", out["utl-unloading"] == 1 and out["utl-loading"] == nil,
          serpent.line(out))
        remote.call("utl", "set_request", st.ra.unit_number, 1, nil)
        if inv then inv.clear() end
      end
      if r.seen_load and r.seen_unload then
        check("R23 züge unterwegs hierher: anbieter und abnehmer", r.seen_in_p and r.seen_in_r,
          "anbieter " .. tostring(r.seen_in_p) .. ", abnehmer " .. tostring(r.seen_in_r))
        -- Round 24: storage
        st.r24 = { phase = "setup" }
        st.round = 24
      elseif tick >= r.deadline then
        check("R23 auftrags-ausgabe: lade- und entladesignal gesehen", false,
          "laden " .. tostring(r.seen_load) .. ", entladen " .. tostring(r.seen_unload) .. ", " .. serpent.line(d))
        st.done = true
      end
    end
  elseif st.round == 24 then
    local r = st.r24
    local KEY = "item|iron-plate|normal"
    local function limits(stop, stock_iron, stock_copper)
      -- stock via a constant combinator (green to the train stop)
      local section = stop.cc.get_control_behavior().get_section(1)
      section.set_slot(1, { value = { type = "item", name = "iron-plate", quality = "normal" }, min = stock_iron })
      if stock_copper and stock_copper > 0 then
        section.set_slot(2, { value = { type = "item", name = "copper-plate", quality = "normal" }, min = stock_copper })
      else
        section.clear_slot(2)
      end
    end
    local list = remote.call("utl", "get_deliveries") --[[@as table]]
    local inv = st.nwagon.valid and st.nwagon.get_inventory(CARGO)
    if r.phase == "setup" then
      -- Storage S1 (southbound, y 70) and S2 (y 76). First check the rules in network "Z", where no train
      -- runs – otherwise UTL already starts deliveries here (correctly). Stock via a constant combinator.
      local s24, f24 = game.surfaces["nauvis"], game.forces["player"]
      local function storage_stop(name, y)
        local e = s24.create_entity{ name = "utl-train-stop", position = { 119, y }, direction = defines.direction.south,
          force = f24, raise_built = true }
        e.backer_name = name
        local cc = s24.create_entity{ name = "constant-combinator", position = { 116, y }, force = f24 }
        cc.get_wire_connector(W.circuit_green, true).connect_to(e.get_wire_connector(W.circuit_green, true))
        remote.call("utl", "configure_station", e.unit_number, { mode = "storage", network = "Z",
          storage = { limits = { { signal = { type = "item", name = "iron-plate" }, min = 1000, max = 3000 } } } })
        return { stop = e, cc = cc, unit = e.unit_number }
      end
      st.s1 = storage_stop("UTL-S1", 70)
      st.s2 = storage_stop("UTL-S2", 76)
      limits(st.s1, 500)
      limits(st.s2, 2000)
      r.phase, r.deadline = "below", tick + 180
    elseif r.phase == "below" and tick >= r.deadline then
      local s1 = station_info(st.s1.unit)
      check("R24 lager unter mindest fordert bis höchst an", s1 ~= nil and s1.request[KEY] == 2500 and s1.provide[KEY] == nil,
        serpent.line(s1 and { s1.request, s1.provide }))
      limits(st.s1, 2000, 1500)
      r.phase, r.deadline = "between", tick + 180
    elseif r.phase == "between" and tick >= r.deadline then
      local s1 = station_info(st.s1.unit)
      check("R24 lager in der ruhezone fordert nichts an", s1 ~= nil and s1.request[KEY] == nil, serpent.line(s1 and s1.request))
      check("R24 lager bietet über mindest gleichrangig an",
        s1 ~= nil and s1.provide[KEY] == 1000 and s1.provide_rank[KEY] == 1, serpent.line(s1 and { s1.provide, s1.provide_rank }))
      check("R24 restladung ohne grenzen nur als reserve",
        s1 ~= nil and s1.provide_rank["item|copper-plate|normal"] == 0, serpent.line(s1 and s1.provide_rank))
      check("R24 lager bietet ware ohne grenzen ganz an (restladung)",
        s1 ~= nil and s1.provide["item|copper-plate|normal"] == 1500, serpent.line(s1 and s1.provide))
      limits(st.s1, 4000)
      r.phase, r.deadline = "above", tick + 180
    elseif r.phase == "above" and tick >= r.deadline then
      local s1 = station_info(st.s1.unit)
      check("R24 lager über höchst bietet wie ein normaler anbieter an",
        s1 ~= nil and s1.provide[KEY] == 3000 and s1.provide_rank[KEY] == 1, serpent.line(s1 and { s1.provide, s1.provide_rank }))
      -- two storages in the quiet zone, now in the train network R: nothing must happen
      limits(st.s1, 2000)
      limits(st.s2, 2000)
      remote.call("utl", "configure_station", st.s1.unit, { network = "R" })
      remote.call("utl", "configure_station", st.s2.unit, { network = "R" })
      r.phase, r.deadline = "calm", tick + 1200
    elseif r.phase == "calm" then
      for _, d in pairs(list) do
        if d.requester == st.s1.unit or d.requester == st.s2.unit then
          r.calm_broken = (d.from or "?") .. " -> " .. (d.to or "?")
        end
      end
      if tick >= r.deadline then
        check("R24 zwei lager in der ruhezone schieben nichts hin und her", r.calm_broken == nil, tostring(r.calm_broken))
        -- storage S2 below the minimum, otherwise only S1 has iron (take the iron away from the provider PA)
        local umkreis = { { st.pa.position.x, st.pa.position.y - 3 }, { st.pa.position.x + 5, st.pa.position.y + 3 } }
        local pa_cc = game.surfaces["nauvis"].find_entities_filtered({ name = "constant-combinator", area = umkreis })[1]
        if pa_cc then pa_cc.get_control_behavior().get_section(1).clear_slot(1) end
        limits(st.s2, 500)
        -- second item: only S1 has steel (limit 0/…, offers everything), S2 needs steel (minimum 100) –
        -- the manifest has to contain both (the general request threshold does not apply to storages)
        st.s1.cc.get_control_behavior().get_section(1).set_slot(3,
          { value = { type = "item", name = "steel-plate", quality = "normal" }, min = 1500 })
        remote.call("utl", "configure_station", st.s1.unit, { storage = { limits = {
          { signal = { type = "item", name = "iron-plate" }, min = 1000, max = 3000 },
          { signal = { type = "item", name = "steel-plate" }, min = 0, max = 3000 } } } })
        remote.call("utl", "configure_station", st.s2.unit, { storage = { limits = {
          { signal = { type = "item", name = "iron-plate" }, min = 1000, max = 3000 },
          { signal = { type = "item", name = "steel-plate" }, min = 100, max = 300 } } } })
        r.phase, r.deadline = "move", tick + 3600
      end
    elseif r.phase == "move" then
      local d = nil
      for _, entry in pairs(list) do if entry.requester == st.s2.unit then d = entry end end
      if d and not r.checked then
        r.checked = true
        check("R24 zu viel wandert zu zu wenig: lager S1 beliefert lager S2",
          d.from == "UTL-S1" and d.manifest[KEY] == 1000, tostring(d.from) .. " " .. serpent.line(d.manifest))
        check("R24 lager bekommt zwei waren in einer fahrt",
          (d.manifest["item|steel-plate|normal"] or 0) == 300, serpent.line(d.manifest))
        r.id = d.id
      end
      -- finish the trip (dead end: S1 and S2 are behind the depot in the direction of travel)
      for _, entry in pairs(list) do
        if entry.id == r.id and inv then
          if entry.state == "loading" and not r.loaded then
            r.loaded = true
            for key, count in pairs(entry.manifest) do
              local name = key:match("^item|([^|]+)|")
              if name and count > 0 then inv.insert{ name = name, count = count } end
            end
          elseif entry.state == "unloading" then
            inv.clear()
            limits(st.s2, 2000) -- "arrived": S2 is in the quiet zone again
          end
        end
      end
      if r.checked and #list == 0 then
        st.done = true
      elseif tick >= r.deadline then
        check("R24 zu viel wandert zu zu wenig: lager S1 beliefert lager S2", false,
          "checked=" .. tostring(r.checked) .. " " .. serpent.line(list))
        st.done = true
      end
    end
  end
  if not st.done and tick >= 199900 then
    check("zugtest vollständig", false, "runde " .. st.round .. " " .. serpent.line(st.seen) .. " idle=" .. remote.call("utl","idle_train_count") .. " state=" .. st.train.state
      .. " deliveries=" .. serpent.line(remote.call("utl","get_deliveries"))
      .. (st.ntrain and st.ntrain.valid and (" ntrain=" .. st.ntrain.state .. " " .. tostring(st.ntrain.station and st.ntrain.station.backer_name)) or ""))
    st.done = true
  end
  if st.done and not st.readout_trains_checked then
    -- R26 trains: the train of the train test has its home depot "UTL-D" in the network "default"
    st.readout_trains_checked = true
    local unit = st.readout and st.readout.valid and st.readout.unit_number
    local r = unit and remote.call("utl","get_readout", unit) --[[@as table]]
    local v = r and r.values or {}
    check("R26 züge: zug des netzes gezählt", (v["virtual|utl-trains-total|normal"] or 0) >= 1, serpent.line(v))
    check("R26 netzverbund: zug aus R hilft in A aus", (st.max_borrowed or 0) >= 1 and (st.max_lent or 0) >= 1,
      "A borrowed " .. tostring(st.max_borrowed) .. ", R lent " .. tostring(st.max_lent))
  end
end
