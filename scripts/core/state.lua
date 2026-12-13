--- Layout von `storage`. Alles hier ist idempotent und darf beliebig oft laufen.
--- Es ergänzt nur fehlende Tabellen; Umbauten bestehender Daten gehören in migrations/.
local Config = require("scripts.core.config")

local State = {}

function State.init()
  -- Heartbeat-Zähler (für Aufgaben mit eigenem Takt).
  storage.heartbeat = storage.heartbeat or { count = 0 }

  -- Stationen, Schlüssel = unit_number des Combinators.
  local stations = storage.stations or {}
  stations.by_unit = stations.by_unit or {}
  stations.by_stop = stations.by_stop or {} -- [unit_number Zughalt] = unit_number Combinator
  stations.count = stations.count or 0
  stations.dirty = stations.dirty or {}     -- [unit] = true, wenn sich Angebot/Bedarf geändert hat
  -- stations.cursor: Round-Robin-Position des Lesers (darf nil sein)
  storage.stations = stations

  -- Züge: nur die, die gerade frei im Depot stehen (by_id), nach Netzwerk sortiert (idle).
  local trains = storage.trains or {}
  trains.by_id = trains.by_id or {} -- [train_id] = Zug-Eintrag (siehe trains/depot.lua)
  trains.count = trains.count or 0
  trains.idle = trains.idle or {}   -- ["<ort>|<netzwerk>"] = { [train_id] = true } (Ort = Oberfläche + Team)
  -- [train_id] = "fuel" | "cleanup" | "both" | "relocate" | "relocate-serviced": auf
  -- Dienstfahrt bzw. zu einem passenden Depot geschickt (verhindert Pendeln)
  trains.service = trains.service or {} -- (früher „refueling“: migrations/0.0.10-altlasten.lua)
  trains.pending = trains.pending or {} -- [train_id] = { [Haltestelle] = true }: per Wegpunkt unterwegs dorthin
  trains.refueling = trains.refueling or {} -- [train_id] = Zug an einer UTL-Tankstelle („Tanken bis“)
  trains.refuel_locked = trains.refuel_locked or {} -- [train_id] = { train, wagons } (trains/refuel-lock.lua)
  trains.visiting = trains.visiting or {} -- [train_id] = Tank-/Cleanup-Haltestelle, an der er steht
  trains.cargo_waiting = trains.cargo_waiting or {} -- [train_id] = { train, stop, network }: Restladung, kein Cleanup frei
  trains.home = trains.home or {} -- [train_id] = { train, depot = Name, stop = Haltestelle } (für den Manager)
  trains.filtered = trains.filtered or {} -- [train_id] = von UTL gesetzte Ladefilter (wagon-filters.lua)
  trains.transfer = trains.transfer or {} -- [alte train_id] = Tick: fährt gerade durch einen Aufzug (SE)
  trains.held = trains.held or {} -- [train_id] = Mod, der ihn festhält (trains/held.lua, Schnittstelle hold_train)
  trains.change_records = trains.change_records or {} -- [alte train_id] = gesicherter Fahrplan beim Umbau (train-change.lua)
  trains.waiting_at = trains.waiting_at or {}
  trains.own_records = trains.own_records or {} -- [train_id] = { [Schlüssel] = Anzahl }: temporäre Einträge von UTL (own-records.lua)
  trains.addon_idle = trains.addon_idle or {} -- [train_id] = { train, station, stop, role }: frei im Depot eines Add-ons -- [train_id] = UTL-Station, an der er gerade wartet (Ereignis on_train_departed)
  storage.trains = trains

  -- Dienst-Stationen: [rolle][station] = true (fuel, cleanup)
  local services = storage.service_stations or {}
  services.fuel = services.fuel or {} -- (früher storage.fuel_stations: migrations/0.0.10-altlasten.lua)
  services.cleanup = services.cleanup or {}
  storage.service_stations = services

  -- Lieferungen und Reservierungen.
  local deliveries = storage.deliveries or {}
  deliveries.active = deliveries.active or {}     -- [id] = Lieferung
  deliveries.count = deliveries.count or 0
  deliveries.next_id = deliveries.next_id or 1
  deliveries.by_train = deliveries.by_train or {} -- [train_id] = id
  deliveries.by_requester = deliveries.by_requester or {} -- [station] = { [id] = true } (Nachladen)
  deliveries.outgoing = deliveries.outgoing or {} -- [station] = { [key] = reservierte Menge }
  deliveries.incoming = deliveries.incoming or {} -- [station] = { [key] = Menge unterwegs }
  deliveries.trains_at = deliveries.trains_at or {} -- [station] = Züge auf dem Weg dorthin
  deliveries.output_dirty = deliveries.output_dirty or {} -- [station] = Auftrags-Ausgabe neu schreiben
  -- [station] = { id, length, wagons }: Zug, der gerade an dieser Station steht (für die Ausgabe)
  deliveries.at_station = deliveries.at_station or {}
  storage.deliveries = deliveries

  -- Aufträge von Add-ons (trains/jobs.lua, Schnittstelle send_job)
  local jobs = storage.jobs or {}
  jobs.next_id = jobs.next_id or 1
  jobs.active = jobs.active or {}     -- [id] = { id, mod, train_id, train, started }
  jobs.by_train = jobs.by_train or {} -- [train_id] = id
  storage.jobs = jobs

  -- Verbundene Netze (Stern je Oberfläche), siehe scripts/stations/networks.lua
  storage.network_links = storage.network_links or {}

  -- Einstellungs-Kombinatoren aus Blaupausen, deren Haltestelle noch nicht steht: [unit_number] = true
  storage.settings_pending = storage.settings_pending or {}

  -- Dispatcher: Anbieter-Index pro Ware und Menge der Abnehmer.
  local dispatch = storage.dispatch or {}
  dispatch.providers = dispatch.providers or {}         -- [key] = { [station] = true }
  dispatch.provider_keys = dispatch.provider_keys or {} -- [station] = { [key] = true }
  dispatch.requesters = dispatch.requesters or {}       -- [station] = true
  dispatch.active = dispatch.active or {}               -- [station] = true: aktiver Anbieter mit Angebot
  dispatch.starving = dispatch.starving or {}           -- [netzwerk][station|key] = Anfrage ohne freien Zug
  dispatch.waiting = dispatch.waiting or {}             -- [station][key] = { since, seen }: unbedient seit
  dispatch.unserved = dispatch.unserved or {}           -- [station|key] = tick: zuletzt on_request_unserved gemeldet
  dispatch.fit_cache = dispatch.fit_cache or {}         -- [station|key] = { tick, fits }: passender Zug gerade unterwegs?
  dispatch.return_block = dispatch.return_block or {}   -- [abnehmer][key] = tick: Rest blieb übrig, Cleanup liefert es ihm vorerst nicht zurück
  -- dispatch.cursor: Round-Robin-Position über die Abnehmer (darf nil sein)
  storage.dispatch = dispatch

  -- Wiederholsperre der Warnungen: [schlüssel] = tick der letzten Warnung
  storage.alerts = storage.alerts or {}
  -- Letzte Warnungen für den Manager-Reiter „Alarme“ (neueste zuerst)
  storage.alert_log = storage.alert_log or {}

  -- Verlauf abgeschlossener/abgebrochener Lieferungen, neueste zuerst (begrenzt).
  storage.history = storage.history or {}

  -- Offene Fenster pro Spieler: Stationsfenster (guis) und Manager (managers).
  storage.guis = storage.guis or {}
  storage.managers = storage.managers or {}
  storage.manager_prefs = storage.manager_prefs or {}
  storage.admin_windows = storage.admin_windows or {} -- offene Admin-Fenster (scripts/gui/admin)
  storage.debug_windows = storage.debug_windows or {} -- offene Debug-Log-Fenster (scripts/gui/debug)
  storage.report_windows = storage.report_windows or {} -- offene Fenster „Fehler melden“ (scripts/gui/report)
  storage.map_config = storage.map_config or {} -- [Einstellung] = Wert, im UTL-Manager geändert (config.lua)
  -- Farbige Haltestellen-Lampen (scripts/stations/lamps.lua)
  storage.lamps = storage.lamps or {}
  local lamps = storage.lamps
  lamps.by_station = lamps.by_station or {} -- [station] = { stop, direction, state, ids = { Render-IDs } }
  lamps.trains = lamps.trains or {}         -- [train_id] = { Haltestellen, an/zu denen er zuletzt war }
  lamps.panels = lamps.panels or {}         -- [station] = { list = { Anzeigefelder am Kabel }, text, state }
  lamps.adopted = lamps.adopted or {}       -- [Anzeigefeld unit_number] = true: von UTL übernommen
  storage.team_config = storage.team_config or {} -- [force_index] = { load_timeout = …, … }, siehe team-config.lua
end

--- Für Aufrufe, die *vor* UTLs on_init kommen können: Factorio startet das Script eines
--- Szenarios vor den Mods. Baut es dabei Haltestellen oder ruft die Remote-Schnittstelle auf,
--- legt UTL seinen Speicher eben hier an (on_init macht danach nichts mehr kaputt).
function State.ensure()
  if storage.stations then return end
  State.init()
  Config.refresh()
end

return State
