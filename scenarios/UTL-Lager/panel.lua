--- Scenario "UTL-Lager": explanation window (scripts/lib/explain-panel.lua) with three parts – storage,
--- loading and unloading at the same station, cleanup gives back. The steps are a legend:
--- what can be seen right now is highlighted; the camera follows the train or inserter involved.
local Explain = require("__UTLogistics__/scripts/lib/explain-panel")

local Panel = {}

local NAME = "utl_lager_panel"
local NEXT = "next"
local CHAPTERS = { "storage", "switch", "cleanup", "two", "rest", "tiers", "multi" }
Panel.CHAPTER_COUNT = #CHAPTERS

local last -- last state from control.lua (for the button between two seconds)

function Panel.create(player)
  Explain.create(player, {
    name = NAME,
    title = { "utl-lager.title" },
    intro = { "utl-lager.intro" },
    button = { action = NEXT, tooltip = { "utl-lager.next-tooltip" } },
  })
  if last then Panel.refresh(player, last) end
end

local function steps(chapter, count)
  local list = {}
  for i = 1, count do list[i] = { "utl-lager." .. chapter .. "-" .. i } end
  return list
end

--- Per part: current step, camera target, big line and note.
local VIEW = {
  storage = function(v)
    local by, current, follow = v.by, 6, v.stops.storage
    if by.into then
      current = (by.into.state == "to_provider" or by.into.state == "loading") and 1 or 2
      follow = v.front(by.into.train_id)
    elseif by.out then
      current, follow = v.out_to_workshop and 5 or 3, v.front(by.out.train_id)
    elseif by.workshop then
      current, follow = 4, v.front(by.workshop.train_id)
    end
    return current, follow, { "utl-lager.storage-big", v.storage_stock },
      { "utl-lager.storage-note", v.counts.into, v.counts.out, v.counts.workshop }
  end,
  switch = function(v)
    -- Saves started before 0.0.8 (turning inserter removed) still have the old
    -- control.lua of the scenario in the save: it returns `revs` instead of `sets`
    local sets = v.sets or v.revs or {}
    local by, current, follow = v.by, 1, sets.storage
    if by.into and by.into.state == "unloading" then
      current = 2
    elseif by.out and by.out.state == "loading" then
      current = 3
    elseif by.returned and by.returned.state == "loading" then
      current, follow = 5, sets.cleanup
    elseif v.rest_train then
      current, follow = 4, sets.cleanup
    end
    local now = (current == 3 or current == 5) and "switch-loading"
      or (current == 2 or current == 4) and "switch-unloading" or "switch-idle"
    return current, follow, { "utl-lager." .. now }, { "utl-lager.switch-note", v.counts.into, v.counts.out }
  end,
  cleanup = function(v)
    local by, current, follow = v.by, 1, v.stops.cleanup
    if by.returned then
      current, follow = 5, v.front(by.returned.train_id)
    elseif v.rest_train then
      current, follow = 3, v.rest_train
    elseif by.copper_a then
      local late = by.copper_a.state == "to_requester" or by.copper_a.state == "unloading"
      current = (late and v.filled == by.copper_a.id) and 2 or 1
      follow = v.front(by.copper_a.train_id)
    elseif v.cleanup_stock > 0 then
      current = 4
    end
    return current, follow, { "utl-lager.cleanup-big", v.cleanup_stock },
      { "utl-lager.cleanup-note", v.counts.rest, v.counts.returned }
  end,
}
-- example lines: examples.lua returns step, camera, big line and note ready to use
for _, key in ipairs({ "two", "rest", "tiers", "multi" }) do
  VIEW[key] = function(v)
    local e = v.examples and v.examples[key]
    if not e then return 1, nil, { "utl-lager.example-missing" }, "" end
    return e.current, e.follow, e.big, e.note
  end
end
local STEP_COUNT = { storage = 6, switch = 5, cleanup = 5, two = 5, rest = 5, tiers = 3, multi = 4 }

function Panel.refresh(player, v)
  local index = storage.lager and storage.lager.chapter or 1
  local chapter = CHAPTERS[index]
  local current, follow, big, note = VIEW[chapter](v)
  Explain.update(player, NAME, {
    headline = { "utl-lager.headline", index, #CHAPTERS, { "utl-lager.chapter-" .. chapter } },
    button = { "utl-lager.next", { "utl-lager.chapter-" .. CHAPTERS[index % #CHAPTERS + 1] } },
    steps = steps(chapter, STEP_COUNT[chapter]),
    current = current,
    legend = true,
    follow = follow and follow.valid and follow or nil,
    big = big,
    note = note,
  })
end

--- `v` = state from control.lua; without `v` the last one (button pressed).
function Panel.refresh_all(v)
  last = v or last
  if not last then return end
  for _, player in pairs(game.connected_players) do Panel.refresh(player, last) end
end

--- Returns true if "Next part" was pressed.
function Panel.on_click(event)
  return Explain.on_click(event) == NEXT
end

return Panel
