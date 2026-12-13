-- Shared values for prototypes (names, colour).
return {
  station_combinator = "utl-station-combinator",
  train_stop = "utl-train-stop",
  utl_port = "utl-port", -- only with Cargo Ships
  station_output = "utl-station-output",
  depot_output = "utl-depot-output",
  station_settings = "utl-station-settings", -- hidden settings combinator (blueprint parameters)
  network_combinator = "utl-network-combinator",
  -- network combinator: amber so that it differs from the (blue) station combinator
  network_tint = { r = 1.0, g = 0.72, b = 0.3, a = 1.0 },
  tint = { r = 0.55, g = 0.8, b = 1.0, a = 1.0 },
  -- depot output: green so that it differs from the (blue) job output
  depot_tint = { r = 0.5, g = 1.0, b = 0.55, a = 1.0 },
  stop_color = { r = 0.1, g = 0.55, b = 1.0, a = 1.0 },
}
