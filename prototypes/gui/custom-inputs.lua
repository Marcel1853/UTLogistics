-- Hotkeys for the manager window (can be changed in the game under Settings → Controls).
data:extend({
  -- click on a UTL combinator out of reach (scripts/gui/common/open-distant.lua)
  {
    type = "custom-input",
    name = "utl-open-distant",
    key_sequence = "",
    linked_game_control = "open-gui",
    consuming = "none",
  },
  {
    type = "custom-input",
    name = "utl-toggle-manager",
    key_sequence = "CONTROL + SHIFT + U",
    -- On Linux IBus intercepts Ctrl + Shift + U (Unicode input) – hence a second key.
    alternative_key_sequence = "CONTROL + ALT + U",
    order = "a",
  },
  -- Pipette (Q) on item fields in UTL windows (scripts/gui/common/pipette.lua): the game's pipette skips
  -- locked choose buttons and icon buttons – UTL handles it there itself.
  {
    type = "custom-input",
    name = "utl-pipette",
    key_sequence = "",
    linked_game_control = "pipette",
    consuming = "none",
  },
})
