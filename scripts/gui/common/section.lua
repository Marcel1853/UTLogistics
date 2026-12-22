--- Box in the vanilla style: light frame with a dark header (title) and content with padding.
--- For the manager tabs "Settings" and "Inventory".
local Section = {}

--- Returns `frame, title, body`: `title` is the label in the header (text can be changed), `body` the content.
function Section.add(parent, caption)
  local frame = parent.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
  frame.style.horizontally_stretchable = true
  local head = frame.add({ type = "frame", style = "subheader_frame" })
  head.style.horizontally_stretchable = true
  local title = head.add({ type = "label", style = "subheader_caption_label", caption = caption })
  local body = frame.add({ type = "flow", direction = "vertical" })
  body.style.padding = { 8, 12, 12, 12 }
  body.style.vertical_spacing = 6
  return frame, title, body
end

return Section
