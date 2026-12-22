-- Player settings: warnings can be switched off per group.
data:extend({
  {
    type = "bool-setting",
    name = "utl-alerts-no-train",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "a-a",
  },
  {
    type = "bool-setting",
    name = "utl-alerts-cargo",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "a-b",
  },
  {
    type = "bool-setting",
    name = "utl-alerts-trains",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "a-c",
  },
  -- After an update, a short line in the chat about what is new (with a link to Tips & tricks)
  {
    type = "bool-setting",
    name = "utl-news",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "b-a",
  },
  -- Short hints in the station window and network check in the manager ("next step"); can be switched off by players who prefer to figure it out themselves
  {
    type = "bool-setting",
    name = "utl-show-hints",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "b-b",
  },
  -- Size of the UTL Manager (content in pixels at 100 % UI scale); too large for the screen → smaller
  {
    type = "int-setting",
    name = "utl-manager-width",
    setting_type = "runtime-per-user",
    default_value = 1040,
    minimum_value = 800,
    maximum_value = 3000,
    order = "c-a",
  },
  {
    type = "int-setting",
    name = "utl-manager-height",
    setting_type = "runtime-per-user",
    default_value = 620,
    minimum_value = 450,
    maximum_value = 2000,
    order = "c-b",
  },
})
