--- History of the finished deliveries: `storage.history`, newest entry first, shared by all teams.
--- No `require` in here: the self-test loads this file into its own mod.
local History = {}

History.SIZE = 500 -- entries in the savegame; the manager shows them in pages

--- Add an entry at the front; the oldest one is dropped when the history is full.
function History.add(entry)
  local list = storage.history
  table.insert(list, 1, entry)
  for i = #list, History.SIZE + 1, -1 do list[i] = nil end
end

--- Manifest of an entry. Old entries (from before the manifests) have key/amount.
function History.manifest(entry)
  return entry.manifest or (entry.key and { [entry.key] = entry.amount }) or {}
end

--- Does the search text (lower case) occur in the provider, requester or depot? Empty text = always.
function History.matches(entry, search)
  if search == "" then return true end
  for _, name in ipairs({ entry.from or "", entry.to or "", entry.depot or "" }) do
    if string.find(string.lower(name), search, 1, true) then return true end
  end
  return false
end

return History
