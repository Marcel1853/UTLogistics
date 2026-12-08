local C = require("prototypes.constants")

data:extend({
  {
    type = "recipe",
    name = C.train_stop,
    enabled = false,
    -- eine normale Haltestelle plus ein UTL-Stations-Kombinator (GitHub #11: gleicher Preis wie beides einzeln,
    -- schlüssiger Bauweg; das Recycling ergibt sich daraus)
    ingredients = {
      { type = "item", name = "train-stop", amount = 1 },
      { type = "item", name = C.station_combinator, amount = 1 },
    },
    results = { { type = "item", name = C.train_stop, amount = 1 } },
  },
})
