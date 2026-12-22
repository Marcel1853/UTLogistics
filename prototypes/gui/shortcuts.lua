-- Button in the shortcut bar (bottom right) for the manager window.
data:extend({
  {
    type = "shortcut",
    name = "utl-toggle-manager",
    action = "lua",
    toggleable = true,
    associated_control_input = "utl-toggle-manager",
    -- UTL logo (from thumbnail.png) instead of the locomotive – that way it differs from the planner
    icon = "__UTLogistics__/graphics/icons/utl-logo.png",
    icon_size = 64,
    small_icon = "__UTLogistics__/graphics/icons/utl-logo.png",
    small_icon_size = 64,
    order = "u[utl]-a[manager]",
  },
  -- Pause everything (GitHub #10): no new deliveries in any network, trains stay in the depot after their last
  -- trip; another click and everything continues.
  {
    type = "shortcut",
    name = "utl-pause-all",
    action = "lua",
    toggleable = true,
    -- UTL logo with a small pause badge (graphics/icons/badges/pause.png), already composed
    icon = "__UTLogistics__/graphics/icons/utl-pause-all.png",
    icon_size = 64,
    small_icon = "__UTLogistics__/graphics/icons/utl-pause-all.png",
    small_icon_size = 64,
    order = "u[utl]-b[pause-all]",
  },
})
