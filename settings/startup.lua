-- Startup settings (need a restart of the game).
data:extend({
  -- Train tab in the crafting menu: "auto" = own UTL tab, unless another mod already has a train
  -- tab (then the UTL items go there); "utl" = always the UTL tab with all train items;
  -- "off" = do not move anything (UTL items in the UTL tab).
  -- Replaces the switch "utl-own-item-group" (up to 0.0.9).
  {
    type = "string-setting",
    name = "utl-item-group",
    setting_type = "startup",
    default_value = "auto",
    allowed_values = { "auto", "utl", "off" },
    order = "a-a",
  },
  -- Look of the UTL signals: "classic" = vehicle/chest icons of the game with a mark,
  -- "flat" = own flat icons in the style of the vanilla signals
  {
    type = "string-setting",
    name = "utl-signal-style",
    setting_type = "startup",
    default_value = "classic",
    allowed_values = { "classic", "flat" },
    order = "a-b",
  },
  -- Coloured lamps on top of UTL train stops: blue = train is coming, green = train is there, yellow = idle,
  -- red = train stop switched off (colours can be changed). Off by default: only a few pixels on the mast –
  -- the display panel on the wire is the main display. Off: all lamps are removed on load.
  {
    type = "bool-setting",
    name = "utl-station-lamps",
    setting_type = "startup",
    default_value = false,
    order = "a-c",
  },
  -- Look of the UTL train stop: "vanilla" = graphics of the normal train stop, "utl" = own 3D model
  -- (Blender, tools/grafik) with the vanilla parts at the track; the station colour stays free to choose in both
  {
    type = "string-setting",
    name = "utl-stop-style",
    setting_type = "startup",
    default_value = "vanilla",
    allowed_values = { "vanilla", "utl" },
    order = "a-d",
  },
})
