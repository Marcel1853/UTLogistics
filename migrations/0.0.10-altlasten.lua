-- 0.0.10: conversions from very old saves that used to be done by state.lua (state.lua now only
-- adds missing tables):
--   storage.trains.refueling → storage.trains.service
--   storage.fuel_stations    → storage.service_stations.fuel
-- Runs once per save, before on_configuration_changed – tables may be missing.
local trains = storage.trains
if trains and trains.refueling then
  trains.service = trains.service or trains.refueling
  trains.refueling = nil
end
if storage.fuel_stations then
  storage.service_stations = storage.service_stations or {}
  storage.service_stations.fuel = storage.service_stations.fuel or storage.fuel_stations
  storage.fuel_stations = nil
end
