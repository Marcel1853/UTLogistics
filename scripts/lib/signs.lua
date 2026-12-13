--- Display panels with explanations for the scenarios (not for the mod itself). A display panel
--- only knows fixed text, and the language of the players is not known yet while building – so
--- rendering.draw_text draws the text from the locale file (utl-sign.<key>) above the panel. That
--- way every player sees it in their own language, also in multiplayer.
local Signs = {}

-- Spots around the wanted position, nearest first
local OFFSETS = {}
for r = 0, 4 do
  for dx = -r, r do
    for dy = -r, r do
      if math.max(math.abs(dx), math.abs(dy)) == r then OFFSETS[#OFFSETS + 1] = { dx, dy } end
    end
  end
end

--- Place a display panel with the icon `icon` (SignalID, optional) and the text utl-sign.<key>.
--- Returns the display panel or nil (no room).
function Signs.place(surface, position, key, icon)
  local x, y = position.x or position[1], position.y or position[2]
  for _, o in ipairs(OFFSETS) do
    local p = { x + o[1], y + o[2] }
    if surface.can_place_entity({ name = "display-panel", position = p, force = "player" }) then
      local panel = surface.create_entity({ name = "display-panel", position = p, force = "player" })
      if panel then
        if icon then panel.display_panel_icon = icon end
        rendering.draw_text({ text = { "utl-sign." .. key }, surface = surface, target = { p[1], p[2] - 0.6 },
          color = { 1, 1, 1 }, scale = 1.5, font = "default-bold", alignment = "center",
          vertical_alignment = "bottom", use_rich_text = true })
        return panel
      end
    end
  end
  return nil
end

return Signs
