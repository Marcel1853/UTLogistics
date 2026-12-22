--- Update notice: after an update of UTL every player gets one short line in the chat with the most
--- important points of the new version. The tag [tip=utl-news] in it can be clicked and opens
--- Tips & tricks on the page "New in UTL" – a chat text cannot open a window of its own,
--- a tip link can. Not for a new game, only when the version changes.
--- Can be switched off per player: setting "Update notices in chat".
local Events = require("scripts.core.events")

local News = {}

local SETTING = "utl-news"

--- "0.0.8" → { 0, 0, 8 }
local function parse(version)
  local parts = {}
  for number in string.gmatch(version or "", "%d+") do parts[#parts + 1] = tonumber(number) end
  return parts
end

--- Is version a newer than b?
function News.newer(a, b)
  local pa, pb = parse(a), parse(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

--- Notice to one player, at most once per version.
function News.show(player)
  local news = storage.news
  if not (news and player.valid) then return end
  storage.news_seen = storage.news_seen or {}
  if storage.news_seen[player.index] == news.version then return end
  storage.news_seen[player.index] = news.version
  local setting = player.mod_settings[SETTING]
  if setting and setting.value == false then return end
  player.print({ "utl-news.chat", news.version, { "utl-news.highlights" }, "[tip=utl-news]" })
end

Events.on_configuration_changed(function(data)
  local change = data.mod_changes and data.mod_changes[script.mod_name]
  if not (change and change.old_version and change.new_version) then return end -- newly added: no notice
  if not News.newer(change.new_version, change.old_version) then return end
  storage.news = { version = change.new_version }
  storage.news_seen = {}
  log(("UTL: Update %s -> %s, notice in the chat"):format(change.old_version, change.new_version))
  for _, player in pairs(game.connected_players) do News.show(player) end
end)

-- Players who were away during the update (or, in single player, connect only afterwards) get it when they join
Events.on(defines.events.on_player_joined_game, function(event)
  local player = game.get_player(event.player_index)
  if player then News.show(player) end
end)

return News
