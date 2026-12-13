--- Layout of `storage`. Everything here is idempotent and may run as often as you like.
--- It only adds missing tables; conversions of existing data belong in migrations/.
local Config = require("scripts.core.config")

local State = {}

function State.init()
  -- Heartbeat counter (for tasks with their own interval).
  storage.heartbeat = storage.heartbeat or { count = 0 }

  -- Stations, key = unit_number of the combinator.
  local stations = storage.stations or {}
  stations.by_unit = stations.by_unit or {}
  stations.by_stop = stations.by_stop or {} -- [unit_number train stop] = unit_number combinator
  stations.count = stations.count or 0
  stations.dirty = stations.dirty or {}     -- [unit] = true if supply/demand has changed
  -- stations.cursor: round-robin position of the reader (may be nil)
  storage.stations = stations

  -- Trains: only those standing free in a depot right now (by_id), sorted by network (idle).
  local trains = storage.trains or {}
  trains.by_id = trains.by_id or {} -- [train_id] = train entry (see trains/depot.lua)
  trains.count = trains.count or 0
  trains.idle = trains.idle or {}   -- ["<place>|<network>"] = { [train_id] = true } (place = surface + team)
  -- [train_id] = "fuel" | "cleanup" | "both" | "relocate" | "relocate-serviced": on a
  -- service trip or sent to a matching depot (prevents going back and forth)
  trains.service = trains.service or {} -- (formerly "refueling": migrations/0.0.10-altlasten.lua)
  trains.pending = trains.pending or {} -- [train_id] = { [train stop] = true }: on the way there via a waypoint
  trains.refueling = trains.refueling or {} -- [train_id] = train at a UTL fuel station ("Refuel until")
  trains.refuel_locked = trains.refuel_locked or {} -- [train_id] = { train, wagons } (trains/refuel-lock.lua)
  trains.visiting = trains.visiting or {} -- [train_id] = fuel/cleanup train stop it is standing at
  trains.cargo_waiting = trains.cargo_waiting or {} -- [train_id] = { train, stop, network }: leftover cargo, no cleanup free
  trains.home = trains.home or {} -- [train_id] = { train, depot = name, stop = train stop } (for the manager)
  trains.filtered = trains.filtered or {} -- [train_id] = wagon filters set by UTL (wagon-filters.lua)
  trains.transfer = trains.transfer or {} -- [old train_id] = tick: going through an elevator right now (SE)
  trains.held = trains.held or {} -- [train_id] = mod that is holding it (trains/held.lua, interface hold_train)
  trains.change_records = trains.change_records or {} -- [old train_id] = schedule saved during a rebuild (train-change.lua)
  trains.waiting_at = trains.waiting_at or {}
  trains.own_records = trains.own_records or {} -- [train_id] = { [key] = count }: temporary records of UTL (own-records.lua)
  trains.addon_idle = trains.addon_idle or {} -- [train_id] = { train, station, stop, role }: free in the depot of an add-on -- [train_id] = UTL station where it is waiting right now (event on_train_departed)
  storage.trains = trains

  -- Service stations: [role][station] = true (fuel, cleanup)
  local services = storage.service_stations or {}
  services.fuel = services.fuel or {} -- (formerly storage.fuel_stations: migrations/0.0.10-altlasten.lua)
  services.cleanup = services.cleanup or {}
  storage.service_stations = services

  -- Deliveries and reservations.
  local deliveries = storage.deliveries or {}
  deliveries.active = deliveries.active or {}     -- [id] = delivery
  deliveries.count = deliveries.count or 0
  deliveries.next_id = deliveries.next_id or 1
  deliveries.by_train = deliveries.by_train or {} -- [train_id] = id
  deliveries.by_requester = deliveries.by_requester or {} -- [station] = { [id] = true } (top up)
  deliveries.outgoing = deliveries.outgoing or {} -- [station] = { [key] = reserved amount }
  deliveries.incoming = deliveries.incoming or {} -- [station] = { [key] = amount on the way }
  deliveries.trains_at = deliveries.trains_at or {} -- [station] = trains on the way there
  deliveries.output_dirty = deliveries.output_dirty or {} -- [station] = rewrite the job output
  -- [station] = { id, length, wagons }: train standing at this station right now (for the output)
  deliveries.at_station = deliveries.at_station or {}
  storage.deliveries = deliveries

  -- Jobs of add-ons (trains/jobs.lua, interface send_job)
  local jobs = storage.jobs or {}
  jobs.next_id = jobs.next_id or 1
  jobs.active = jobs.active or {}     -- [id] = { id, mod, train_id, train, started }
  jobs.by_train = jobs.by_train or {} -- [train_id] = id
  storage.jobs = jobs

  -- Linked networks (star per surface), see scripts/stations/networks.lua
  storage.network_links = storage.network_links or {}

  -- Settings combinators from blueprints whose train stop does not exist yet: [unit_number] = true
  storage.settings_pending = storage.settings_pending or {}

  -- Dispatcher: provider index per item and the set of requesters.
  local dispatch = storage.dispatch or {}
  dispatch.providers = dispatch.providers or {}         -- [key] = { [station] = true }
  dispatch.provider_keys = dispatch.provider_keys or {} -- [station] = { [key] = true }
  dispatch.requesters = dispatch.requesters or {}       -- [station] = true
  dispatch.active = dispatch.active or {}               -- [station] = true: active provider with something to offer
  dispatch.starving = dispatch.starving or {}           -- [network][station|key] = request without a free train
  dispatch.waiting = dispatch.waiting or {}             -- [station][key] = { since, seen }: unserved since
  dispatch.unserved = dispatch.unserved or {}           -- [station|key] = tick: on_request_unserved reported last
  dispatch.fit_cache = dispatch.fit_cache or {}         -- [station|key] = { tick, fits }: suitable train on the road right now?
  dispatch.return_block = dispatch.return_block or {}   -- [requester][key] = tick: something was left over, cleanup does not deliver it back there for now
  -- dispatch.cursor: round-robin position over the requesters (may be nil)
  storage.dispatch = dispatch

  -- Repeat lock of the warnings: [key] = tick of the last warning
  storage.alerts = storage.alerts or {}
  -- Latest warnings for the manager tab "Alerts" (newest first)
  storage.alert_log = storage.alert_log or {}

  -- History of finished/aborted deliveries, newest first (limited).
  storage.history = storage.history or {}

  -- Open windows per player: station windows (guis) and managers (managers).
  storage.guis = storage.guis or {}
  storage.managers = storage.managers or {}
  storage.manager_prefs = storage.manager_prefs or {}
  storage.admin_windows = storage.admin_windows or {} -- open admin windows (scripts/gui/admin)
  storage.debug_windows = storage.debug_windows or {} -- open debug log windows (scripts/gui/debug)
  storage.report_windows = storage.report_windows or {} -- open "Report a bug" windows (scripts/gui/report)
  storage.map_config = storage.map_config or {} -- [setting] = value, changed in the UTL Manager (config.lua)
  -- Coloured lamps of the train stops (scripts/stations/lamps.lua)
  storage.lamps = storage.lamps or {}
  local lamps = storage.lamps
  lamps.by_station = lamps.by_station or {} -- [station] = { stop, direction, state, ids = { render IDs } }
  lamps.trains = lamps.trains or {}         -- [train_id] = { train stops it was last at/heading to }
  lamps.panels = lamps.panels or {}         -- [station] = { list = { display panels on the wire }, text, state }
  lamps.adopted = lamps.adopted or {}       -- [display panel unit_number] = true: taken over by UTL
  storage.team_config = storage.team_config or {} -- [force_index] = { load_timeout = …, … }, see team-config.lua
end

--- For calls that can come *before* UTL's on_init: Factorio starts the script of a scenario
--- before the mods. If it builds train stops or calls the remote interface at that point,
--- UTL creates its storage right here (on_init does not break anything afterwards).
function State.ensure()
  if storage.stations then return end
  State.init()
  Config.refresh()
end

return State
