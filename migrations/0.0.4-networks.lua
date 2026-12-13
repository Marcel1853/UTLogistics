--- 0.0.4: networks are linked as a star (storage.network_links, per surface). An early development
--- version stored extra networks per station (`cfg.networks`) – that field is dropped.
--- Runs once per save and before on_configuration_changed, so check everything first.
if not storage then return end
storage.network_links = storage.network_links or {}
if storage.stations and storage.stations.by_unit then
  for _, station in pairs(storage.stations.by_unit) do
    if station.config then station.config.networks = nil end
  end
end
