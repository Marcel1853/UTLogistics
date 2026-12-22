-- Self-test R61 (GitHub #29): history of the deliveries. The file of UTL works on the `storage` of the mod that loads it,
-- here that is the self-test – so the limit can be checked without hundreds of real deliveries.
local History = require("__UTLogistics__/scripts/deliveries/history")

local Round = {}

local IRON, COPPER = "item|iron-plate|normal", "item|copper-plate|normal"

function Round.run(check)
  storage.history = {}
  for i = 1, History.SIZE + 10 do
    History.add({ from = "Mine " .. i, to = "Schmelze", depot = "Depot Nord", finished = i,
      manifest = { [i % 100 == 0 and COPPER or IRON] = i } })
  end
  local list = storage.history
  check("R61 verlauf behält 500 einträge", History.SIZE == 500 and #list == 500, #list)
  check("R61 neueste zuerst, die ältesten fallen weg", list[1].finished == 510 and list[500].finished == 11,
    serpent.line({ list[1].finished, list[500].finished }))
  local copper = 0
  for _, entry in ipairs(list) do
    if History.manifest(entry)[COPPER] then copper = copper + 1 end
  end
  check("R61 seltene ware ist noch zu finden", copper == 5, copper)
  local entry = list[1]
  check("R61 suche nach anbieter, abnehmer und depot", History.matches(entry, "mine 510") and History.matches(entry, "schmelze")
    and History.matches(entry, "nord") and History.matches(entry, "") and not History.matches(entry, "hafen"))
  check("R61 alte einträge ohne ladeliste", History.manifest({ key = IRON, amount = 7 })[IRON] == 7
    and next(History.manifest({})) == nil)
  storage.history = nil
end

return Round
