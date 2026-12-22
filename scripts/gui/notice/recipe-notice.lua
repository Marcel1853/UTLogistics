--- Notice window "Recipes changed": since 0.0.9 the UTL parts need more
--- ingredients. Machines that make them do not get the new ingredients by themselves – without a
--- notice many a factory would stand still. Once per player after an update from a
--- version before that; not for a new game. The recipe lines come from the prototypes.
local Events = require("scripts.core.events")
local News = require("scripts.core.news")

local Notice = {}

local NAME = "utl_recipe_notice"
-- versions with changed recipes, newest first (0.0.33: train stop = vanilla train stop + station combinator, GitHub #11)
local STEPS = { "0.0.33", "0.0.9" }
-- only what existed before 0.0.9 (network combinator and UTL port are new)
local RECIPES = { "utl-train-stop", "utl-station-combinator" }

--- "[item=utl-train-stop]  ←  1 × [item=train-stop]  10 × [item=electronic-circuit] …"
local function recipe_line(name)
  local recipe = prototypes.recipe[name]
  if not recipe then return nil end
  local parts = { "[item=" .. name .. "]  ←  " }
  for _, ingredient in ipairs(recipe.ingredients) do
    parts[#parts + 1] = ("%d × [%s=%s]   "):format(ingredient.amount, ingredient.type, ingredient.name)
  end
  return table.concat(parts)
end

--- Open the window for a player (also via remote, for viewing and for tests).
function Notice.show(player)
  if not (player and player.valid) then return end
  local screen = player.gui.screen
  if screen[NAME] then screen[NAME].destroy() end
  local frame = screen.add({ type = "frame", name = NAME, direction = "vertical", caption = { "utl-notice.recipes-title",
    storage.recipe_notice and storage.recipe_notice.since or STEPS[1] } })
  frame.auto_center = true
  local inner = frame.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  inner.style.maximal_width = 620
  local text = inner.add({ type = "label", caption = { "utl-notice.recipes-text" } })
  text.style.single_line = false
  for _, name in ipairs(RECIPES) do
    local line = recipe_line(name)
    if line then inner.add({ type = "label", caption = line }).style.top_margin = 6 end
  end
  -- link to "New in UTL" (Tips & tricks); mods cannot open the tips themselves, hence a rich text link
  local news = inner.add({ type = "label", caption = { "utl-notice.news-link", "[tip=utl-news]" } })
  news.style.single_line = false
  news.style.top_margin = 10
  local bar = frame.add({ type = "flow", style = "dialog_buttons_horizontal_flow" })
  bar.add({ type = "button", caption = { "utl-notice.news-button" }, tooltip = { "utl-notice.news-button-tooltip" },
    tags = { utl_notice = "news" } })
  bar.add({ type = "empty-widget", style = "flib_horizontal_pusher" })
  bar.add({ type = "button", style = "confirm_button", caption = { "utl-notice.ok" }, tags = { utl_notice = "close" } })
  player.opened = frame
end

local function close(player)
  local frame = player.gui.screen[NAME]
  if frame then frame.destroy() end
end

--- Open notice for a player who has not seen it yet.
local function show_pending(player)
  local notice = storage.recipe_notice
  if not (notice and player and player.valid) or notice.seen[player.index] then return end
  notice.seen[player.index] = true
  Notice.show(player)
end

Events.on_configuration_changed(function(data)
  local change = data.mod_changes and data.mod_changes[script.mod_name]
  if not (change and change.old_version and change.new_version) then return end -- newly added: no notice
  -- only when jumping over a version with new recipes (old version before it, new one from it on)
  local since
  for _, step in ipairs(STEPS) do
    if News.newer(step, change.old_version) and not News.newer(step, change.new_version) then since = step; break end
  end
  if not since then return end
  storage.recipe_notice = { seen = {}, since = since }
  log(('UTL: Update %s -> %s, notice "recipes changed" queued'):format(change.old_version, change.new_version))
  for _, player in pairs(game.connected_players) do show_pending(player) end
end)

Events.on(defines.events.on_player_joined_game, function(event)
  show_pending(game.get_player(event.player_index))
end)

Events.on(defines.events.on_gui_click, function(event)
  local tags = event.element.valid and event.element.tags
  if not tags then return end
  local player = game.get_player(event.player_index)
  if tags.utl_notice == "close" then close(player)
  elseif tags.utl_notice == "news" and player then
    -- link in the chat: there it can be clicked and opens the page "New in UTL"
    player.print({ "utl-news.chat", script.active_mods[script.mod_name], { "utl-news.highlights" }, "[tip=utl-news]" })
    close(player)
  end
end)

Events.on(defines.events.on_gui_closed, function(event)
  if event.element and event.element.valid and event.element.name == NAME then
    close(game.get_player(event.player_index))
  end
end)

return Notice
