--- Fixed values of the runtime stage.
return {
  station_combinator = "utl-station-combinator",
  train_stop = "utl-train-stop",
  utl_port = "utl-port", -- only with Cargo Ships
  -- Train stops with built-in UTL logic (UTL train stop, UTL port)
  utl_stops = { ["utl-train-stop"] = true, ["utl-port"] = true },
  station_output = "utl-station-output",
  depot_output = "utl-depot-output",
  station_settings = "utl-station-settings", -- hidden settings combinator (blueprint parameters)
  network_combinator = "utl-network-combinator",


  -- Refresh open station windows every N heartbeats (default interval 10 → 60 ticks).
  gui_refresh_every = 6,

  -- Mode of a station. With "station" the provider/requester switches decide
  -- (both on = buffer).
  modes = { "station", "depot", "fuel", "cleanup" },
}
