--- Events for other mods (IDs via remote.call("utl", "get_event_ids")):
---   on_delivery_created        – delivery created, train sent
---   on_delivery_state_changed  – new state (loading, to_requester, unloading, to_provider with a
---                                second provider)
---   on_delivery_completed      – unloaded at the requester and left
---   on_delivery_canceled       – aborted (field `reason`)
---   on_train_arrived           – train is waiting at a UTL station (train, station, stop, mode, roles,
---                                delivery_id, held_by)
---   on_train_departed          – train leaves a UTL station (same fields)
---   on_train_idle              – train is free in the depot (train, station, stop, network)
---   on_train_rebuilt           – train with UTL data rebuilt (train, old_train_ids, canceled, changing)
---   on_job_finished            – job of an add-on finished or aborted (job_id, mod, train,
---                                train_id, canceled, reason)
---   on_station_created/_changed – station built or settings changed (station, kind, stop,
---                                stop_name, network, mode, roles, addon_role)
---   on_station_removed         – station removed (station, kind)
---   on_alert                   – UTL warning (group, icon, entity, message, key, force, surface)
---   on_request_unserved        – requester has been waiting longer than configured without a train (station, key,
---                                network, since, reason, provider) – at most once per minute and request
--- Data: see `Events.info` (no tables from storage, only copies). Events are always raised only
--- at the end of UTL's own processing so that a receiver does not disturb UTL in the middle of it.
local util = require("util")

local PublicEvents = {}

-- create the IDs in the main chunk: the order there is the same on every load (also in on_load)
PublicEvents.ids = {
  on_delivery_created = script.generate_event_name(),
  on_delivery_state_changed = script.generate_event_name(),
  on_delivery_completed = script.generate_event_name(),
  on_delivery_canceled = script.generate_event_name(),
  -- since the API beta (interface for add-ons, api/remote-addons.lua); always append new IDs at the end
  on_train_arrived = script.generate_event_name(),
  on_train_departed = script.generate_event_name(),
  on_train_idle = script.generate_event_name(),
  on_train_rebuilt = script.generate_event_name(),
  on_job_finished = script.generate_event_name(),
  on_station_created = script.generate_event_name(),
  on_station_removed = script.generate_event_name(),
  on_station_changed = script.generate_event_name(),
  on_alert = script.generate_event_name(),
  on_request_unserved = script.generate_event_name(),
}

--- Public view of a delivery (also for get_deliveries/get_delivery).
function PublicEvents.info(delivery)
  local train = delivery.train
  return {
    id = delivery.id,
    delivery_id = delivery.id,
    train_id = delivery.train_id,
    train = train and train.valid and train or nil,
    provider = delivery.provider,
    requester = delivery.requester,
    second = delivery.second and delivery.second.unit or nil, -- second provider (utl-multi-pickup)
    leg = delivery.leg,
    from = delivery.from,
    to = delivery.to,
    network = delivery.network,
    manifest = util.table.deepcopy(delivery.manifest),
    state = delivery.state,
    started = delivery.started,
    chained = delivery.chained,
    extra_stops = delivery.extra_stops, -- stops inserted by add-ons (count)
  }
end

--- Raise the event `name` for `delivery`; `extra` (optional) is merged into the data.
function PublicEvents.raise(name, delivery, extra)
  local data = PublicEvents.info(delivery)
  if extra then
    for key, value in pairs(extra) do data[key] = value end
  end
  script.raise_event(PublicEvents.ids[name], data)
end

--- Public view of a station (station events).
function PublicEvents.station_info(station)
  local cfg = station.config
  local stop = station.stop
  return {
    station = station.unit,
    kind = station.kind,
    stop = stop and stop.valid and stop or nil,
    stop_name = stop and stop.valid and stop.backer_name or nil,
    network = cfg.network,
    mode = cfg.mode,
    roles = util.table.deepcopy(cfg.roles),
    addon_role = cfg.addon_role,
  }
end

--- Raise the event `name` with finished data (train events; only copies or LuaObjects).
function PublicEvents.raise_data(name, data)
  script.raise_event(PublicEvents.ids[name], data)
end

return PublicEvents
