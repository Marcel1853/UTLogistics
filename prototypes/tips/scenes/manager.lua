-- Scenes about the UTL Manager: all tabs one after the other and the inventory with a clicked item.
local P = require("__UTLogistics__/prototypes/tips/scenes/common")

local function manager(tab, select)
  local arg = select and (", { ware = \"" .. select .. "\" }") or ""
  return "function() remote.call(\"utl\", \"open_manager\", player.index, \"" .. tab .. "\"" .. arg .. ") end"
end

local SIGN = [[
sign(-3, 6, "manager-open", { type = "item", name = "locomotive" })
]]

-- Example warning: the train arrives in the depot with leftover cargo, there is no cleanup → warning
-- "Leftover cargo, no cleanup" in the "Alerts" tab. Then the wagon is emptied (as if it had been
-- cleared out) and the train runs normally. Without the simulation (tools/tipstest) no leftover cargo, so that
-- the test sees deliveries.
local ALERT = [[
local alert_train = train(-8, 150)
if game.simulation then alert_train.cargo_wagons[1].insert({ name = "copper-plate", count = 100 }) end
function empty_wagon()
  if alert_train.valid then alert_train.cargo_wagons[1].get_inventory(defines.inventory.cargo_wagon).clear() end
end
]]

return {
  -- tabs one after the other, at the end the example warning in the "Alerts" tab
  manager = P.scene({ P.SIMPLE, SIGN, ALERT, "show({\n"
    .. "  { 3, empty_wagon },\n"
    .. "  { 1, " .. manager("depots") .. " },\n"
    .. "  { 4, " .. manager("stations") .. " },\n"
    .. "  { 4, " .. manager("networks") .. " },\n"
    .. "  { 4, " .. manager("inventory") .. " },\n"
    .. "  { 4, " .. manager("history") .. " },\n"
    .. "  { 4, " .. manager("alerts") .. " },\n"
    .. "  { 6, close },\n})\n" }),
  -- inventory: two items; a click on an item shows totals, stations and trains on the right
  manager_inventory = P.scene({ P.REQUESTS, SIGN, "train(-8, 150)", "show({\n"
    .. "  { 3, " .. manager("inventory") .. " },\n"
    .. "  { 3, " .. manager("inventory", "item|iron-plate|normal") .. " },\n"
    .. "  { 5, " .. manager("inventory", "item|copper-plate|normal") .. " },\n"
    .. "  { 5, close },\n})\n" }),
}
