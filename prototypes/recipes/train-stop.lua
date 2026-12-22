local C = require("prototypes.constants")

data:extend({
  {
    type = "recipe",
    name = C.train_stop,
    enabled = false,
    -- one normal train stop plus one UTL station combinator (GitHub #11: same price as both separately,
    -- consistent way of building; recycling follows from it)
    ingredients = {
      { type = "item", name = "train-stop", amount = 1 },
      { type = "item", name = C.station_combinator, amount = 1 },
    },
    results = { { type = "item", name = C.train_stop, amount = 1 } },
  },
})
