-- Knopf in der Shortcut-Leiste (unten rechts) für das Manager-Fenster.
data:extend({
  {
    type = "shortcut",
    name = "utl-toggle-manager",
    action = "lua",
    toggleable = true,
    associated_control_input = "utl-toggle-manager",
    -- UTL-Logo (aus thumbnail.png) statt der Lok – so unterscheidet man ihn vom Planer
    icon = "__UTLogistics__/graphics/icons/utl-logo.png",
    icon_size = 64,
    small_icon = "__UTLogistics__/graphics/icons/utl-logo.png",
    small_icon_size = 64,
    order = "u[utl]-a[manager]",
  },
  -- Alles pausieren (GitHub #10): keine neuen Lieferungen in allen Netzen, Züge bleiben nach der letzten Fahrt im
  -- Depot; noch ein Klick, und alles läuft weiter.
  {
    type = "shortcut",
    name = "utl-pause-all",
    action = "lua",
    toggleable = true,
    -- UTL-Logo mit kleinem Pause-Abzeichen (graphics/icons/badges/pause.png), fertig zusammengesetzt
    icon = "__UTLogistics__/graphics/icons/utl-pause-all.png",
    icon_size = 64,
    small_icon = "__UTLogistics__/graphics/icons/utl-pause-all.png",
    small_icon_size = 64,
    order = "u[utl]-b[pause-all]",
  },
})
