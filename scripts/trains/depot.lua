--- Freie Züge im Depot. Ein Zug ist frei, wenn er leer an einer Depot-Station wartet und
--- keine Lieferung hat. Nur diese Züge kennt der Dispatcher; Züge unterwegs werden über
--- ihre Lieferung verfolgt.
local Log = require("scripts.lib.log")
local Fuel = require("scripts.trains.fuel")
local Schedule = require("scripts.trains.schedule")
local CargoReuse = require("scripts.trains.cargo-reuse")
local CleanupRoute = require("scripts.trains.cleanup-route")
local Alerts = require("scripts.alerts.alerts")
local Networks = require("scripts.stations.networks")
local Pending = require("scripts.trains.pending")
local DepotRoute = require("scripts.trains.depot-route")
local Held = require("scripts.trains.held")
local PublicEvents = require("scripts.api.public-events")
local Addons = require("scripts.api.addons")

local Depot = {}

local CARGO = defines.inventory.cargo_wagon

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Laderaum eines Zugs (ändert sich nur mit neuer Zug-ID, daher einmal beim Parken).
local function measure(train)
  local slots, wagons, fluid = 0, 0, 0
  for _, wagon in pairs(train.cargo_wagons) do
    local inventory = wagon.get_inventory(CARGO)
    if inventory then
      slots = slots + #inventory
      wagons = wagons + 1
    end
  end
  for _, wagon in pairs(train.fluid_wagons) do
    -- Qualität zählt: ein legendärer Tankwagen fasst 2,5-mal so viel (prototype.fluid_capacity gilt nur für
    -- normale Qualität – Fehlermeldung roffl8, 05.11.2026: 2 legendäre Tankwagen bekamen nur 100k statt 250k)
    fluid = fluid + wagon.prototype.get_fluid_capacity(wagon.quality)
  end
  return slots, wagons, fluid
end

Depot.measure = measure

function Depot.get(train_id)
  return storage.trains.by_id[train_id]
end

--- Zug aus dem Pool nehmen (abgefahren, losgeschickt, ungültig).
function Depot.remove(train_id)
  local trains = storage.trains
  trains.addon_idle[train_id] = nil -- frei im Depot eines Add-ons
  local record = trains.by_id[train_id]
  if not record then return end
  trains.by_id[train_id] = nil
  trains.count = trains.count - 1
  -- aus allen Pools austragen, in denen er steht (ältere Einträge kannten mehrere Netze)
  for _, name in ipairs(record.networks or { record.network }) do
    local key = (record.place or 0) .. "|" .. name
    local pool = trains.idle[key]
    if pool then
      pool[train_id] = nil
      if next(pool) == nil then trains.idle[key] = nil end
    end
  end
end

--- Zug steht an `stop`. Ist das ein Depot, kommt er in den Pool.
--- Fremdes Team: Der Fahrplan kennt nur Namen, deshalb landet ein Zug auch an einer gleichnamigen
--- Haltestelle eines anderen Teams. Dort wird er nicht frei, sondern zieht in ein eigenes Depot um.
function Depot.arrive(train, stop, station)
  if not (station and station.config.roles.depot and station.stop_unit == stop.unit_number) then return end
  local id = train.id
  if Held.is(id) then return end -- ein anderer Mod hält ihn fest: nicht in den Pool
  Pending.release(id) -- angekommen: keine vorgemerkte Fahrt mehr offen
  -- Depot eines Add-ons mit eigenen Zügen: Der Zug gehört dem Add-on, UTLs Dispatcher nimmt ihn
  -- nie. Kein Tanken/Aufräumen durch UTL; das Add-on schickt ihn per send_job.
  local role = Addons.role(station.config.addon_role)
  if role and role.own_trains then
    if storage.deliveries.by_train[id] then return end
    storage.trains.home[id] = { train = train, depot = stop.backer_name, stop = stop }
    storage.trains.addon_idle[id] = { train = train, station = station.unit, stop = stop, role = role.key }
    Log.debug("Zug " .. id .. " steht frei im Depot " .. Log.stop_name(stop) .. " des Add-ons „" .. role.mod .. "“.")
    PublicEvents.raise_data("on_train_idle", { train = train, train_id = id, station = station.unit, stop = stop,
      network = station.config.network, role = role.key })
    return
  end
  local front = train.front_stock
  if front and stop.force_index ~= front.force_index then
    if not Depot.relocate(train, stop, nil) then Depot.no_free_depot(train, stop) end
    return
  end
  if storage.trains.by_id[id] or storage.deliveries.by_train[id] then return end
  storage.trains.home[id] = { train = train, depot = stop.backer_name, stop = stop }
  local removed = Schedule.depot_only(train, stop.backer_name)
  if removed > 0 then
    Log.info("Zug " .. id .. ": " .. removed .. " Halt(e) außer dem Depot aus dem Fahrplan entfernt.")
  end
  local network = station.config.network
  -- Dienstfahrt nötig (knapp an Treibstoff und/oder Restladung)? Danach kommt der Zug von
  -- selbst zurück ins Depot. Kam er gerade von einer Dienstfahrt, nicht endlos pendeln.
  local serviced = storage.trains.service[id]
  storage.trains.service[id] = nil
  -- Nach einer Umsetzung („relocate“) darf getankt/aufgeräumt werden, nach einer Dienstfahrt
  -- (auch „relocate-serviced“) nicht gleich wieder.
  local missing = nil
  -- Restladung, die gerade jemand braucht: behalten und damit liefern (cargo-reuse.lua, GitHub #13)
  local reuse = CargoReuse.applies(train)
  if not serviced or serviced == "relocate" then
    local sent
    sent, missing = Depot.send_service(train, network, reuse ~= nil)
    if sent then return end
  end
  if Depot.has_cargo(train) and not reuse then
    if missing then
      -- kein passendes, freies Cleanup: später erneut versuchen (Depot.retry_cargo)
      Log.info("Zug " .. id .. " hat Restladung " .. missing.name .. ", aber kein passendes Cleanup ist frei/erreichbar.")
      Alerts.raise("cargo", "cargo", stop, { "utl-alert.no-cleanup", Alerts.train_name(train), CleanupRoute.rich(missing) },
        "no-cleanup:" .. id)
      storage.trains.cargo_waiting[id] = { train = train, stop = stop, network = network }
    else
      Log.info("Zug " .. id .. " steht nach dem Cleanup noch mit Restladung im Depot " .. stop.backer_name .. ".")
      Alerts.raise("cargo", "cargo", stop, { "utl-alert.depot-cargo", Alerts.train_name(train), stop.backer_name },
        "depot-cargo:" .. id)
    end
    return
  end
  if serviced and serviced ~= "relocate" and serviced ~= "relocate-serviced" and Fuel.is_low(train) then
    Log.info("Zug " .. id .. " konnte nicht volltanken (Tankstelle leer?).")
    Alerts.raise("train", "fuel", train.front_stock or stop, { "utl-alert.fuel-failed", Alerts.train_name(train) },
      "fuel:" .. id)
  end
  -- Unter dem Mindest-Treibstoff und keine Tankstelle erreichbar/frei: Er bleibt im Depot und
  -- bekommt keine Aufträge (select.lua), bis jemand nachfüllt oder eine Tankstelle frei wird.
  if Fuel.is_empty(train) then Depot.warn_no_fuel(train, stop) end
  -- Zuglänge passt nicht zum Depot: zu einem passenden, freien gleichnamigen Depot umsetzen.
  -- Gibt es keins (oder kam er gerade von einer Umsetzung), bleibt er hier und ist frei.
  if serviced ~= "relocate" and serviced ~= "relocate-serviced" and not length_ok(station.config, #train.carriages)
    and Depot.relocate(train, stop, network) then
    return
  end
  local slots, wagons, fluid = measure(train)
  local trains = storage.trains
  trains.by_id[id] = {
    train = train,
    id = id,
    network = network,
    surface_index = stop.surface_index,
    force_index = stop.force_index, -- Team: nur Aufträge desselben Teams
    place = Networks.place_of(stop), -- Oberfläche + Team, Schlüssel der Zug-Pools
    stop = stop,
    stop_unit = stop.unit_number,
    position = stop.position, -- geparkt: Position ändert sich nicht (Dispatcher ohne API-Aufrufe)
    length = #train.carriages,
    slots = slots,
    wagons = wagons,
    fluid = fluid,
    cargo_key = reuse, -- nur Lieferungen dieser Ware (Restladung, GitHub #13)
  }
  trains.count = trains.count + 1
  -- Pool des Heimatnetzes an diesem Ort (Oberfläche + Team); verbundene Netze (Stern) liest der
  -- Dispatcher mit. Ohne den Ort im Schlüssel fressen fremde Planeten/Teams das Such-Budget.
  local key = Networks.place_of(stop) .. "|" .. network
  local pool = trains.idle[key]
  if not pool then
    pool = {}
    trains.idle[key] = pool
  end
  pool[id] = true
  PublicEvents.raise_data("on_train_idle", { train = train, train_id = id, station = station.unit,
    stop = stop, network = network })
  Log.debug("Zug " .. id .. " steht frei im Depot " .. Log.stop_name(stop) .. ", Netz „" .. network .. "“.")
end

--- Steht der Zug noch wirklich wartend an seinem Depot? (Lazy-Prüfung im Dispatcher.)
function Depot.is_ready(record)
  local train = record.train
  if not (train.valid and record.stop.valid) then return false end
  local station = train.station
  return train.state == defines.train_state.wait_station
    and station ~= nil and station.unit_number == record.stop_unit
    -- von Hand beladen, während er wartete: erst leeren, dann wieder Aufträge fahren – außer die Restladung ist
    -- noch genau die Ware, für die er frei wurde (GitHub #13)
    and (record.cargo_key and CargoReuse.still(train, record.cargo_key) or not Depot.has_cargo(train))
end

--- Zug an einer Depot-Haltestelle (neu) erfassen, z. B. nachdem seine Restladung von Hand weg ist.
function Depot.scan_stop(stop)
  local unit = storage.stations.by_stop[stop.unit_number]
  local station = unit and storage.stations.by_unit[unit]
  if station then Depot.scan(station) end
end

--- Bereits geparkten Zug an einer (neu zum Depot gemachten) Station erfassen.
function Depot.scan(station)
  local stop = station.stop
  if not (station.config.roles.depot and stop and stop.valid) then return end
  local train = stop.get_stopped_train()
  if train and train.state == defines.train_state.wait_station then Depot.arrive(train, stop, station) end
end

function Depot.has_cargo(train)
  return train.get_item_count() > 0 or train.get_fluid_count() > 0
end

--- Dienstfahrt: tanken, falls knapp; Restladung über die Cleanup-Route. Liefert true, wenn der
--- Zug losgeschickt wurde, sonst false und ggf. die Ware ohne passendes Cleanup. Der Zug fährt
--- danach mit seinem Fahrplan weiter (ins Depot).
function Depot.send_service(train, network, keep_cargo)
  if Held.is(train.id) then return false, nil end
  local fuel_stop = Fuel.stop_if_low(train, network)
  local route, missing = nil, nil
  if Depot.has_cargo(train) and not keep_cargo then route, missing = CleanupRoute.plan(train, network) end
  if not (fuel_stop or route) then return false, missing end -- nichts zu tun (behaltene Restladung, voll getankt)
  -- Restladung ohne passendes Cleanup: nicht nur zum Tanken losschicken (sonst pendelt er)
  if missing then return false, missing end
  if not Schedule.send_service(train, fuel_stop, route) then return false, nil end
  -- Fahrten vormerken: bis zur Ankunft zählt das Zuglimit der Haltestelle sie nicht mit
  local stops = { fuel_stop }
  for _, leg in ipairs(route or {}) do stops[#stops + 1] = leg.stop end
  Pending.reserve(train.id, stops)
  storage.trains.service[train.id] = (fuel_stop and route and "both") or (fuel_stop and "fuel") or "cleanup"
  return true, nil
end

--- Warnung „Treibstoff fehlt“: Zug unter dem Mindest-Treibstoff, keine erreichbare, freie
--- Tankstelle – er bleibt im Depot.
function Depot.warn_no_fuel(train, stop)
  Alerts.raise("train", "fuel", train.front_stock or stop, { "utl-alert.no-fuel", Alerts.train_name(train),
    stop and stop.valid and stop.backer_name or "?" }, "no-fuel:" .. train.id)
end

--- Umsetzen in ein freies echtes Depot gleichen Namens (depot-route.lua).
Depot.relocate = DepotRoute.relocate

--- Freie Züge, die knapp an Treibstoff sind, zum Tanken schicken (z. B. nach dem Anlegen
--- einer Tankstelle oder dem Ändern der Grenze).
--- `limit` (optional): höchstens so viele Tankstellen-Suchen (je eine Pfadsuche) – für den
--- regelmäßigen Durchlauf, damit viele knappe Züge auf einmal keinen Ruckler auslösen.
--- Reihum ab dem gespeicherten Zeiger: sonst kämen spätere knappe Züge nie dran, wenn für die
--- ersten gerade keine Tankstelle frei ist.
function Depot.refuel_idle(limit)
  local trains = storage.trains
  local by_id = trains.by_id
  local tries = 0
  local id = trains.refuel_cursor
  if id ~= nil and by_id[id] == nil then id = nil end
  for _ = 1, table_size(by_id) do
    id = next(by_id, id)
    if id == nil then break end
    local record = by_id[id]
    local train = record.train
    if train.valid and Fuel.is_low(train) then
      if limit and tries >= limit then break end
      tries = tries + 1
      if Depot.send_service(train, record.network) then
        Depot.remove(id)
      elseif Fuel.is_empty(train) then
        Depot.warn_no_fuel(train, record.stop)
      end
    end
  end
  trains.refuel_cursor = id
end

--- Freie Züge, in die jemand von Hand etwas geladen hat: zum Cleanup schicken. UTL merkt die
--- Ladung sonst erst, wenn der Zug das nächste Mal etwas tut (es gibt kein Ereignis dafür).
--- Die Ladung abzufragen kostet API-Aufrufe, deshalb reihum nur `scan` Züge je Durchlauf
--- (bei vielen Zügen dauert es also etwas, bis es auffällt – dafür bleibt der Takt billig).
function Depot.cleanup_idle(limit, scan)
  local by_id = storage.trains.by_id
  -- reihum höchstens `scan` Züge heraussuchen (die Ladung abzufragen kostet API-Aufrufe)
  local ids = {}
  -- Zeiger in storage: eine lokale Variable liefe im Mehrspieler nach dem Beitreten auseinander
  local cursor = storage.trains.cleanup_cursor
  if cursor ~= nil and by_id[cursor] == nil then cursor = nil end
  for _ = 1, scan or 20 do
    local id = next(by_id, cursor)
    if id == nil then id = next(by_id) end -- am Ende wieder vorne anfangen
    if id == nil then break end
    ids[#ids + 1] = id
    cursor = id
  end
  storage.trains.cleanup_cursor = cursor

  local tries = 0
  for _, id in ipairs(ids) do
    local record = by_id[id]
    local train = record and record.train
    -- behaltene Restladung (GitHub #13) nur aufräumen, wenn die Ware niemand mehr braucht
    if train and train.valid and Depot.has_cargo(train)
      and not (record.cargo_key and CargoReuse.still(train, record.cargo_key) and CargoReuse.wanted(record.cargo_key)) then
      if limit and tries >= limit then return end
      tries = tries + 1
      local sent, missing = Depot.send_service(train, record.network)
      if sent then
        Depot.remove(id)
      elseif record.stop and record.stop.valid then
        -- Kein passendes/freies Cleanup: aus dem Pool nehmen, warnen und später erneut versuchen
        -- (Depot.retry_cargo) – sonst rechnet UTL das alle 10 Sekunden neu durch.
        Depot.remove(id)
        if missing then
          Alerts.raise("cargo", "cargo", record.stop,
            { "utl-alert.no-cleanup", Alerts.train_name(train), CleanupRoute.rich(missing) }, "no-cleanup:" .. id)
        end
        storage.trains.cargo_waiting[id] = { train = train, stop = record.stop, network = record.network }
      end
    end
  end
end

--- Züge mit Restladung, für die gerade kein Cleanup frei war, erneut losschicken (höchstens
--- `limit` Versuche). Wer nicht mehr wartend im Depot steht, fällt heraus.
function Depot.retry_cargo(limit)
  local waiting = storage.trains.cargo_waiting
  local tries = 0
  for id, entry in pairs(waiting) do
    local train = entry.train
    if not (train.valid and entry.stop.valid and train.station == entry.stop
      and train.state == defines.train_state.wait_station) then
      waiting[id] = nil
    elseif not Depot.has_cargo(train) then
      waiting[id] = nil
      Depot.scan_stop(entry.stop)
    elseif CargoReuse.applies(train) then
      waiting[id] = nil -- die Ware wird inzwischen gebraucht: neu erfassen, dann liefert er sie (GitHub #13)
      Depot.scan_stop(entry.stop)
    else
      if tries >= limit then return end
      tries = tries + 1
      if Depot.send_service(train, entry.network) then waiting[id] = nil end
    end
  end
end

--- Alle Depots neu prüfen: wartende Züge mit Restladung/ohne Treibstoff bekommen eine
--- Dienstfahrt (z. B. nachdem eine Cleanup- oder Tankstelle gebaut wurde).
function Depot.rescan_all()
  for _, station in pairs(storage.stations.by_unit) do
    if station.config.roles.depot then Depot.scan(station) end
  end
end

--- Alle Züge einer Depot-Haltestelle aus dem Pool nehmen (Station weg oder umgestellt).
function Depot.forget(stop_unit)
  for id, record in pairs(storage.trains.by_id) do
    if record.stop_unit == stop_unit or not record.stop.valid then Depot.remove(id) end
  end
end

--- Einstellungen geändert (Rolle, Netzwerk): Züge dieser Station neu erfassen.
function Depot.refresh_station(station)
  Depot.invalidate_names()
  if station.stop_unit then Depot.forget(station.stop_unit) end
  if station.config.roles.depot then
    Depot.scan(station)
  elseif station.stop and station.stop.valid then
    -- Depot-Rolle weggenommen: dort wartender Zug zieht in ein echtes Depot gleichen Namens um.
    local train = station.stop.get_stopped_train()
    if train and train.state == defines.train_state.wait_station then Depot.stray(train, station.stop) end
  end
end

-- Namen aller Depots (nur Lua-Zwischenspeicher, aus storage abgeleitet; bei Änderungen verworfen).
local depot_names = nil

function Depot.invalidate_names()
  depot_names = nil
end

local function names()
  if not depot_names then
    depot_names = {}
    for _, station in pairs(storage.stations.by_unit) do
      local stop = station.stop
      if station.config.roles.depot and stop and stop.valid then depot_names[stop.backer_name] = true end
    end
  end
  return depot_names
end

function Depot.no_free_depot(train, stop)
  Log.info("Zug " .. train.id .. " steht an „" .. stop.backer_name .. "“ ohne Depot-Rolle, kein freies Depot gefunden.")
  Alerts.raise("train", "no_path", stop, { "utl-alert.no-depot", Alerts.train_name(train), stop.backer_name },
    "no-depot:" .. train.id)
end

--- Zug ohne Auftrag wartet an einer Haltestelle ohne Depot-Rolle. Heißt sie wie ein Depot
--- (Depot-Halt im Fahrplan hat sie gewählt), in ein freies echtes Depot gleichen Namens umsetzen.
function Depot.stray(train, stop)
  if Held.is(train.id) then return end
  if not names()[stop.backer_name] then return end
  local id = train.id
  local service = storage.trains.service[id]
  if service == "relocate" or service == "relocate-serviced" then
    storage.trains.service[id] = nil -- schon einmal versucht: nicht pendeln
    Depot.no_free_depot(train, stop)
    return
  end
  -- Kommt er von einer Dienstfahrt, im Depot nicht gleich wieder tanken/aufräumen schicken.
  if not Depot.relocate(train, stop, nil, service ~= nil) then Depot.no_free_depot(train, stop) end
end

return Depot
