--- Wagon filters and job output: new fields per station and two new tables in storage.
--- Runs once per save and before on_configuration_changed, so check everything first.
--- The output entities themselves are created by on_configuration_changed (`game` is safe to use there).
if not storage then return end

if storage.trains then
  storage.trains.filtered = storage.trains.filtered or {}
end
if storage.deliveries then
  storage.deliveries.output_dirty = storage.deliveries.output_dirty or {}
end

if storage.stations and storage.stations.by_unit then
  for _, station in pairs(storage.stations.by_unit) do
    local cfg = station.config
    if cfg then
      -- Default: both on – as given by the map settings.
      if cfg.filter_load == nil then cfg.filter_load = true end
      if cfg.output == nil then cfg.output = true end
    end
  end
end
