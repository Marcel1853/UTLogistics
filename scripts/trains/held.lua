--- Trains held by another mod (interface `hold_train`): UTL does not send them anywhere,
--- does not put them into the depot pool, aborts nothing and does not report them as stuck.
--- storage.trains.held[train_id] = name of the mod.
local Held = {}

--- Name of the mod that holds the train, otherwise nil.
function Held.owner(train_id)
  local held = storage.trains.held
  return held and held[train_id]
end

function Held.is(train_id)
  return Held.owner(train_id) ~= nil
end

--- Which mod does the train belong to right now? Held (hold_train, job) or free in the depot of an
--- add-on with its own trains (role "mod/name"). nil = nobody (UTL train).
function Held.belongs_to(train_id)
  local owner = Held.owner(train_id)
  if owner then return owner end
  local idle = storage.trains.addon_idle and storage.trains.addon_idle[train_id]
  return idle and idle.role and idle.role:match("^(.-)/") or nil
end

return Held
