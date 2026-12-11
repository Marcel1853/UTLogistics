-- Tastenkürzel für das Manager-Fenster (im Spiel unter Einstellungen → Steuerung änderbar).
data:extend({
  -- Klick auf einen UTL-Kombinator außerhalb der Reichweite (scripts/gui/common/open-distant.lua)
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
    -- Unter Linux fängt IBus Strg + Umschalt + U ab (Unicode-Eingabe) – deshalb eine zweite Taste.
    alternative_key_sequence = "CONTROL + ALT + U",
    order = "a",
  },
})
