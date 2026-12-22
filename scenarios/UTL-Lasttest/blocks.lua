--- Block lengths in the rail network of the load test: a chain signal into a junction,
--- a normal signal out of it, and behind every normal signal at least room for a large
--- train (locomotive + 4 wagons). The block signals of the corridors from the city block are 32 tiles apart –
--- too short. This step removes corridor signals that are too close together; exit signals behind a
--- switch always stay (there is no other way there). The roundabouts themselves stay as they
--- are (they are already signalled properly): only signals on the corridors are removed.
---
--- API (lua-api.factorio.com, LuaEntity): a signal is the *exit* of the segment whose
--- rail it is attached to (get_rail_segment_signal(dir, false)); the block behind it starts at the next
--- rail. A segment ends at switches, signals and train stops, a block only at signals.
local Blocks = {}

Blocks.MIN_LENGTH = 35 -- locomotive + 4 wagons of 7 tiles each

local D = defines.rail_direction
local CONN = { defines.rail_connection_direction.left, defines.rail_connection_direction.straight,
  defines.rail_connection_direction.right }
local RAILS = { "straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail" }
local SIGNALS = { "rail-signal", "rail-chain-signal" }

local function is_fork(rail)
  for _, d in ipairs({ D.front, D.back }) do
    local n = 0
    for _, c in ipairs(CONN) do
      if rail.get_connected_rail({ rail_direction = d, rail_connection_direction = c }) then n = n + 1 end
    end
    if n > 1 then return true end
  end
  return false
end

--- Rails after the end of the segment of `rail` in the direction `dir`, each as { rail, direction }.
local function step(rail, dir)
  local e, edir = rail.get_rail_segment_end(dir)
  local out = {}
  for _, c in ipairs(CONN) do
    local n = e.get_connected_rail({ rail_direction = edir, rail_connection_direction = c })
    if n then
      for _, x in ipairs({ D.front, D.back }) do
        for _, c2 in ipairs(CONN) do
          if n.get_connected_rail({ rail_direction = x, rail_connection_direction = c2 }) == e then
            out[#out + 1] = { n, x == D.front and D.back or D.front }
          end
        end
      end
    end
  end
  return out
end

--- Length of the block behind `sig` and the signal at its end; nil if the block branches right
--- away or ends in nothing (edge of the map). If it ends at a switch whose chain signal is exactly
--- on the switch rail (so the segment query does not recognise it), it returns length, nil, true.
local function block_after(sig)
  for _, rail in pairs(sig.get_connected_rails()) do
    for _, d in ipairs({ D.front, D.back }) do
      local o = rail.get_rail_segment_signal(d, false)
      if o and o.unit_number == sig.unit_number then
        local nexts = step(rail, d)
        if #nexts ~= 1 then return nil end
        local r, dir, len = nexts[1][1], nexts[1][2], 0
        for _ = 1, 100 do
          len = len + r.get_rail_segment_length()
          local last = r.get_rail_segment_signal(dir, false)
          if last then return len, last end
          nexts = step(r, dir)
          if #nexts > 1 then return len, nil, true end
          if #nexts == 0 then return nil end
          r, dir = nexts[1][1], nexts[1][2]
        end
        return nil
      end
    end
  end
  return nil
end

local BLOCK = 224  -- grid size of the city blocks
local CROSSING = 96 -- roundabout: 0 … 96 tiles from the corner of the block, in both directions

--- Are all entrances into the block in front of `sig` guarded by chain signals? Then a train never
--- stops there, and `sig` may be removed in front of an entrance even if it is an exit.
local function chained_before(sig)
  for _, rail in pairs(sig.get_connected_rails()) do
    for _, d in ipairs({ D.front, D.back }) do
      local o = rail.get_rail_segment_signal(d, false)
      if o and o.unit_number == sig.unit_number then
        local inbound = rail.get_inbound_signals()
        if #inbound == 0 then return false end
        for _, other in pairs(inbound) do
          if other.name ~= "rail-chain-signal" then return false end
        end
        return true
      end
    end
  end
  return false
end

--- Merge blocks that are too short in the area `area` (`origin` = corner of the grid). Returns the number
--- of removed signals.
function Blocks.fit(surface, area, origin)
  local function in_crossing(sig)
    local x, y = (sig.position.x - origin[1]) % BLOCK, (sig.position.y - origin[2]) % BLOCK
    return x <= CROSSING and y <= CROSSING
  end
  -- exits: signals that leave a block with a switch – they stay
  local exits = {}
  for _, rail in pairs(surface.find_entities_filtered({ area = area, type = RAILS })) do
    if is_fork(rail) then
      for _, sig in pairs(rail.get_outbound_signals()) do exits[sig.unit_number] = true end
    end
  end
  local removed = 0
  local function remove(sig)
    sig.destroy()
    removed = removed + 1
  end
  -- From the start of every row of signals in the direction of travel: if the block behind is too short, the next
  -- corridor signal is removed; in front of an entrance (chain signal) the short signal itself is removed.
  -- In the direction of travel so that both directions of a corridor are divided in the same way.
  -- Start of every row of signals: normal signals that no other normal signal leads to
  local signals = surface.find_entities_filtered({ area = area, name = "rail-signal" })
  local reached = {}
  for _, sig in pairs(signals) do
    local _, last = block_after(sig)
    if last and last.valid and last.name == "rail-signal" then reached[last.unit_number] = true end
  end
  for _, start in pairs(signals) do
    local current = start.valid and not reached[start.unit_number] and start or nil
    for _ = 1, 50 do
      if not current then break end
      local len, last, fork = block_after(current)
      if not len then break end
      local next_name = last and last.valid and last.name
      if fork or next_name == "rail-chain-signal" then
        local plain = not exits[current.unit_number] or chained_before(current)
        if len < Blocks.MIN_LENGTH and plain and not in_crossing(current) then remove(current) end
        break
      elseif not (next_name and last) then
        break
      elseif len < Blocks.MIN_LENGTH and not exits[last.unit_number] and not in_crossing(last) then
        remove(last) -- the block gets longer, measure it once more right away
      else
        current = last
      end
    end
  end
  return removed
end

Blocks.block_after = block_after
Blocks.SIGNALS = SIGNALS

return Blocks
