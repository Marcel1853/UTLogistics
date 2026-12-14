-- GUI styles in the vanilla style, with flib.
local styles = data.raw["gui-style"].default

-- Icon in front of a settings row.
styles.utl_entry_sprite = {
  type = "image_style",
  parent = "image",
  size = 32,
  stretch_image_to_widget_size = true,
}

-- Colour button of the train stop window and the colour inside it.
styles.utl_color_button = {
  type = "button_style",
  parent = "tool_button",
  size = 28,
  padding = 0, -- the swatch starts 4 px from the edge anyway: 4 + 20 + 4 = centred
}
styles.utl_color_swatch = {
  type = "progressbar_style",
  parent = "progressbar",
  width = 20,
  bar_width = 20,
  natural_height = 20,
}

-- Right-aligned number field of a settings row.
styles.utl_entry_text = {
  type = "textbox_style",
  parent = "short_number_textfield",
  width = 80,
  horizontal_align = "right",
  horizontally_stretchable = "off",
}

-- Section heading ("General", "Provider" …).
styles.utl_header_label = {
  type = "label_style",
  parent = "caption_label",
  top_margin = 4,
  bottom_margin = 4,
}

-- Small grey button "reset to default" in front of every row (only active if changed).
styles.utl_reset_button = {
  type = "button_style",
  parent = "tool_button",
  size = 20,
  padding = 0,
}

-- Label of a settings row: fixed width so that all fields line up.
styles.utl_entry_label = {
  type = "label_style",
  parent = "caption_label",
  minimal_width = 190,
  horizontally_stretchable = "on",
  single_line = true,
}

-- Confirm / discard in the amount editor.
styles.utl_confirm_button = {
  type = "button_style",
  parent = "green_button",
  size = 28,
  padding = 0,
  top_margin = 1,
}
styles.utl_cancel_button = {
  type = "button_style",
  parent = "red_button",
  size = 28,
  padding = 0,
  top_margin = 1,
}

-- Number at the bottom right of a slot. The label is inside a button: count_label inherits from "label"
-- parent_hovered_font_color = black, so the number stays white here when hovered.
styles.utl_slot_count = {
  type = "label_style",
  parent = "count_label",
  parent_hovered_font_color = { 1, 1, 1 },
  size = 36,
  horizontal_align = "right",
  vertical_align = "bottom",
  right_padding = 2,
}

-- Extra network in the station window: narrow button with the network name (a click removes it).
styles.utl_net_chip = {
  type = "button_style",
  parent = "button",
  height = 26,
  minimal_width = 0,
  left_padding = 8,
  right_padding = 8,
  font = "default-small",
}

-- Pencil next to the network selection: as high as the drop-down.
styles.utl_net_edit_button = {
  type = "button_style",
  parent = "tool_button",
  size = 28,
  padding = 2,
}

-- Button "New" next to the list "Add network".
styles.utl_net_new_button = {
  type = "button_style",
  parent = "button",
  height = 28,
  minimal_width = 60,
  left_padding = 8,
  right_padding = 8,
}
