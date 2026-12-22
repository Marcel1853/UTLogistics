--- Explanation window for the scenarios (not for the mod itself): explains step by step what is
--- happening right now and shows it in a camera that follows an object – usually a train.
---
---   ┌ Title ─────────────────────────── [▾] ┐   title bar: move, collapse
---   │ Introduction (several lines)          │
---   │ Headline               [Button]       │   e.g. "Round 2: top up ON" + mode selection
---   │ ✓ Step 1                              │   done
---   │ » Step 2                              │   current (highlighted)
---   │   Step 3                              │   still to come
---   │ ┌─────── camera ───────┐              │   follows `follow`
---   │ └──────────────────────┘              │
---   │ Big line                              │   e.g. manifest
---   │ Note                                  │   e.g. counters
---   └───────────────────────────────────────┘
---
--- Usage:
---   Explain.create(player, { name = "…", title = {…}, intro = {…}, button = { action = "…", tooltip = {…} } })
---   Explain.update(player, "…", { headline = {…}, button = {…}, steps = { {…}, … }, current = 2,
---     legend = false, follow = entity, big = {…}, note = {…} })
---   `legend = true`: the steps are not a sequence but a legend – only the current one is
---   highlighted, nothing counts as "done" (e.g. "what can be seen right now").
---   in on_gui_click: local action = Explain.on_click(event)  → own button pressed, otherwise nil
---
--- All texts are LocalisedStrings (each player sees their own language). The collapsed state is
--- remembered per window and player (`storage.explain`). Only what is passed is refreshed, and
--- nothing while the window is collapsed.
local Explain = {}

local TAG = "utl_explain"
local WIDTH = 340

local COLOR = {
  current = { 1, 0.8, 0.3 },
  done = { 0.6, 0.9, 0.6 },
  open = { 0.7, 0.7, 0.7 },
}

--- Memory of the "collapsed" state for a window.
local function collapsed(name)
  storage.explain = storage.explain or { collapsed = {} }
  local map = storage.explain.collapsed
  map[name] = map[name] or {}
  return map[name]
end

local function frame_of(player, name)
  local frame = player.gui.screen[name]
  return frame and frame.valid and frame or nil
end

local function wrapped(parent, name)
  local label = parent.add({ type = "label", name = name })
  label.style.single_line = false
  label.style.maximal_width = WIDTH
  return label
end

--- Create the window (an existing one with the same name is replaced).
--- `spec` = { name, title, intro?, button? = { action, tooltip? }, camera? (default true),
---   zoom? (default 0.35), location? (default { 20, 120 }) }
function Explain.create(player, spec)
  local old = frame_of(player, spec.name)
  if old then old.destroy() end
  local frame = player.gui.screen.add({ type = "frame", name = spec.name, direction = "vertical" })
  frame.location = spec.location or { 20, 120 }

  local bar = frame.add({ type = "flow", name = "bar", style = "flib_titlebar_flow" })
  bar.drag_target = frame
  bar.add({ type = "label", style = "frame_title", caption = spec.title, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_titlebar_drag_handle", ignored_by_interaction = true })
  bar.add({ type = "sprite-button", name = "collapse", style = "frame_action_button", sprite = "utility/collapse",
    tooltip = { "utl-explain.collapse" }, mouse_button_filter = { "left" }, tags = { [TAG] = "collapse" } })

  -- Row spacing only exists on flows, not on frames → flow inside the frame
  local box = frame.add({ type = "frame", name = "box", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  local inner = box.add({ type = "flow", name = "inner", direction = "vertical" })
  inner.style.vertical_spacing = 6
  if spec.intro then wrapped(inner, "intro").caption = spec.intro end

  local head = inner.add({ type = "flow", name = "head", direction = "horizontal" })
  head.style.vertical_align = "center"
  head.add({ type = "label", name = "headline" }).style.font = "default-bold"
  head.add({ type = "empty-widget" }).style.horizontally_stretchable = true
  if spec.button then
    head.add({ type = "button", name = "button", tooltip = spec.button.tooltip, tags = { [TAG] = spec.button.action } })
  end

  local steps = inner.add({ type = "flow", name = "steps", direction = "vertical" })
  steps.style.vertical_spacing = 0

  if spec.camera ~= false then
    local camera = inner.add({ type = "camera", name = "camera", position = { 0, 0 }, surface_index = 1,
      zoom = spec.zoom or 0.35 })
    camera.style.width = WIDTH
    camera.style.height = 190
  end

  inner.add({ type = "label", name = "big" }).style.font = "default-large-bold"
  wrapped(inner, "note")

  if collapsed(spec.name)[player.index] then Explain.toggle(player, spec.name, true) end
end

--- Refresh the content. Only the fields that are passed change.
--- `state` = { headline?, button?, steps? = { LocalisedString … }, current?, legend?,
---   follow? (LuaEntity), big?, note? }
function Explain.update(player, name, state)
  local frame = frame_of(player, name)
  if not (frame and frame.box.visible) then return end
  local inner = frame.box.inner
  if state.headline then inner.head.headline.caption = state.headline end
  if state.button and inner.head.button then inner.head.button.caption = state.button end

  if state.steps then
    local flow = inner.steps
    if #flow.children ~= #state.steps then
      flow.clear()
      for i = 1, #state.steps do flow.add({ type = "label", name = "s" .. i }) end
    end
    local current = state.current or 0
    for i, text in ipairs(state.steps) do
      local label = flow["s" .. i]
      local is_current = i == current
      local is_done = not state.legend and i < current
      -- Characters that are certain to exist in the game font: "»" and the check mark as an image
      label.caption = { "", is_current and "» " or (is_done and "[img=utility/check_mark] " or "     "), text }
      label.style.font = is_current and "default-bold" or "default"
      label.style.font_color = is_current and COLOR.current or (is_done and COLOR.done or COLOR.open)
    end
  end

  local camera = inner.camera
  local follow = state.follow
  if camera and follow and follow.valid then
    camera.surface_index = follow.surface_index
    if camera.entity ~= follow then camera.entity = follow end
  end
  if state.big then inner.big.caption = state.big end
  if state.note then inner.note.caption = state.note end
end

--- Collapse or expand; when collapsed only the title bar remains. `value` forces a state.
function Explain.toggle(player, name, value)
  local frame = frame_of(player, name)
  if not frame then return end
  if value == nil then value = frame.box.visible end
  frame.box.visible = not value
  local button = frame.bar.collapse
  button.sprite = value and "utility/expand" or "utility/collapse"
  button.tooltip = { value and "utl-explain.expand" or "utl-explain.collapse" }
  collapsed(name)[player.index] = value or nil
end

--- Call in on_gui_click. It handles collapsing itself; for an own button it returns its
--- `action` (otherwise nil).
function Explain.on_click(event)
  local element = event.element
  if not (element and element.valid) then return nil end
  local action = element.tags and element.tags[TAG]
  if not action then return nil end
  if action == "collapse" then
    local frame = element.parent and element.parent.parent
    local player = game.get_player(event.player_index)
    if player and frame then Explain.toggle(player, frame.name) end
    return nil
  end
  return action
end

return Explain
