--- Networks: every station has a home network (`cfg.network`, default "default"). Networks can
--- be linked to a **star**: one centre and up to three partners (depending on research).
---
---   * Centre and partners help each other: trains, depots, fuel stations and cleanups of
---     one also serve the other.
---   * Partners do **not** help each other.
---   * A network belongs to at most one star – as centre or as partner. A partner cannot have
---     partners of its own and cannot be a partner anywhere else. So there are no chains.
---   * The number of networks is unlimited; only the number of partners per centre is limited.
---   * Stars apply per place = surface + team: you can build your own ones on Vulcanus, and every
---     team has its own (networks of different teams with the same name never work together).
---
--- The functions take a **place** (`Networks.place`) instead of a surface.
--- Storage: storage.network_links[place] = {
---   partners = { [centre] = { [partner] = true } },
---   center_of = { [partner] = centre },
--- }
local Networks = {}

-- Place = surface * 2^20 + team. Force indexes keep growing with every force that is created and
-- are never reused, hence plenty of room (Lua is exact up to 2^53).
local FORCES = 1048576

--- Place from surface and team (force index).
function Networks.place(surface_index, force_index)
  return surface_index * FORCES + force_index
end

--- Place of a train stop/locomotive.
function Networks.place_of(entity)
  return entity.surface_index * FORCES + entity.force_index
end

--- Surface and team of a place.
function Networks.split_place(place)
  return math.floor(place / FORCES), place % FORCES
end

local function links_of(surface_index, create)
  local all = storage.network_links
  if not all then
    if not create then return nil end
    all = {}
    storage.network_links = all
  end
  local links = all[surface_index]
  if not links and create then
    links = { partners = {}, center_of = {} }
    all[surface_index] = links
  end
  return links
end

local function count(set)
  local n = 0
  for _ in pairs(set or {}) do n = n + 1 end
  return n
end

--- Do two networks work together? Same network or centre ↔ partner.
function Networks.related(surface_index, a, b)
  if a == b then return true end
  local links = links_of(surface_index)
  if not links then return false end
  local center_of = links.center_of
  return center_of[a] == b or center_of[b] == a
end

--- The network itself and all networks that help it (for the train pools of the dispatcher).
function Networks.related_list(surface_index, name)
  local list = { name }
  local links = links_of(surface_index)
  if not links then return list end
  local center = links.center_of[name]
  if center then
    list[#list + 1] = center
  else
    for partner in pairs(links.partners[name] or {}) do list[#list + 1] = partner end
  end
  return list
end

--- Role of a network: { role = "center" | "partner" | nil, center = …, partners = { … } }.
--- Partners sorted alphabetically.
function Networks.star(surface_index, name)
  local links = links_of(surface_index)
  local result = { partners = {} }
  if not links then return result end
  local center = links.center_of[name]
  if center then
    result.role, result.center = "partner", center
    return result
  end
  for partner in pairs(links.partners[name] or {}) do result.partners[#result.partners + 1] = partner end
  table.sort(result.partners)
  if #result.partners > 0 then result.role, result.center = "center", name end
  return result
end

--- Can `partner` be linked to `center`? Returns true or a locale key with
--- the reason (utl-gui.link-…).
function Networks.can_link(surface_index, center, partner, limit)
  if not partner or partner == "" or partner == center then return "link-self" end
  local links = links_of(surface_index)
  if links then
    if links.center_of[center] then return "link-center-is-partner" end
    if links.center_of[partner] then return "link-partner-taken" end
    if count(links.partners[partner]) > 0 then return "link-partner-is-center" end
    if count(links.partners[center]) >= limit then return "link-limit" end
  elseif limit < 1 then
    return "link-limit"
  end
  return true
end

--- Link two networks (centre ↔ partner). Returns true or the reason.
function Networks.link(surface_index, center, partner, limit)
  local ok = Networks.can_link(surface_index, center, partner, limit)
  if ok ~= true then return ok end
  local links = links_of(surface_index, true)
  if not links then return "link-limit" end
  links.partners[center] = links.partners[center] or {}
  links.partners[center][partner] = true
  links.center_of[partner] = center
  return true
end

--- Remove the link between two networks (no matter in which direction it is given).
function Networks.unlink(surface_index, a, b)
  local links = links_of(surface_index)
  if not links then return false end
  local center, partner = a, b
  if links.center_of[a] == b then center, partner = b, a end
  if links.center_of[partner] ~= center then return false end
  links.center_of[partner] = nil
  local set = links.partners[center]
  if set then
    set[partner] = nil
    if next(set) == nil then links.partners[center] = nil end
  end
  return true
end

--- Text for manager and station list, e.g. "Iron ↔ Copper, Coal" or "Copper → Iron";
--- empty if the network is not in a star.
function Networks.link_text(surface_index, name)
  local star = Networks.star(surface_index, name)
  if star.role == "partner" then return "→ " .. star.center end
  if star.role == "center" then return "↔ " .. table.concat(star.partners, ", ") end
  return ""
end

--- Sorted list of all network names: home networks of the stations and all linked networks.
--- Deliberately without a Lua cache: after a player joins, it would be different from the one on
--- the server, and drop-downs built from it would desync in multiplayer.
--- It is only called when windows are opened/refreshed.
function Networks.known()
  local set = { default = true }
  for _, station in pairs(storage.stations.by_unit) do
    local cfg = station.config
    if cfg and cfg.network then set[cfg.network] = true end
  end
  for _, links in pairs(storage.network_links or {}) do
    for center, partners in pairs(links.partners) do
      set[center] = true
      for partner in pairs(partners) do set[partner] = true end
    end
  end
  local known = {}
  for name in pairs(set) do known[#known + 1] = name end
  table.sort(known)
  return known
end

return Networks
