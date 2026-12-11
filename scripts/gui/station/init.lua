--- Verdrahtet das Stationsfenster mit den GUI-Events.
local C = require("scripts.core.constants")
local Rights = require("scripts.core.rights")
local Events = require("scripts.core.events")
local Heartbeat = require("scripts.core.heartbeat")
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Window = require("scripts.gui.station.window")
local Main = require("scripts.gui.station.panel-main")
local Values = require("scripts.gui.station.panel-values")
local Fields = require("scripts.stations.fields")
local RequestsSection = require("scripts.gui.station.section-requests")
local CleanupSection = require("scripts.gui.station.section-cleanup")
local StorageSection = require("scripts.gui.station.section-storage")
local Networks = require("scripts.stations.networks")
local Nets = require("scripts.gui.station.section-networks")
local Unlocks = require("scripts.core.unlocks")
local Elevators = require("scripts.compat.se-elevators")

local function tags_of(element)
  if not (element and element.valid) then return nil end
  local tags = element.tags
  return tags and tags.utl_action and tags or nil
end

--- Station neu lesen und Fenster auffrischen; `rebuild` baut es komplett neu auf.
local function changed(event, station, rebuild)
  Reader.read(station)
  Registry.config_changed(station)
  -- auch bei anderen Spielern, die dieselbe Station offen haben – sonst überschreiben sie mit
  -- einem veralteten Fenster die Änderung (z. B. denselben Anforderungs-Slot)
  for player_index, gui in pairs(storage.guis) do
    if gui.unit == station.unit then
      local player = game.get_player(player_index)
      if player and rebuild then
        Window.open(player, station, gui.standalone)
      elseif player then
        Window.refresh(player_index)
      end
    end
  end
end

--- Kontext für ein Event aus unserem Fenster: tags, gui, station (alle drei oder keiner).
local function context(event)
  local tags = tags_of(event.element)
  if not tags then return nil end
  local gui = Window.get(event.player_index)
  local station = gui and Registry.get(gui.unit)
  if not station then return nil end
  return tags, gui, station
end

local function is_station_entity(entity)
  if not (entity and entity.valid) then return false end
  local name = entity.name
  return name == C.station_combinator or C.utl_stops[name] == true
end

Events.on(defines.events.on_gui_opened, function(event)
  local entity = event.entity
  if not is_station_entity(entity) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local station = Registry.get_or_add(entity)
  if station then Window.open(player, station) end
end)

Events.on(defines.events.on_gui_closed, function(event)
  -- Eigenes Fenster (Combinator) oder Vanilla-Haltestellenfenster mit unserem Panel.
  -- Nicht beim Combinator-Entity: das Vanilla-Fenster schließt, weil wir es ersetzen.
  local entity = event.entity
  local utl_stop_closed = entity and entity.valid and C.utl_stops[entity.name] == true
  if Window.is_window(event.element) or utl_stop_closed then
    Window.close(event.player_index)
  end
end)

--- Heimatnetz dieser Station mit einem anderen Netz verbinden (Stern, je Oberfläche). Die Grenze
--- kommt aus der Forschung; Networks.link prüft auch, dass keine Kette entsteht. Einen Grund für
--- ein Nein zeigt der Spieler als Hinweis.
local function link_home(event, station, partner)
  local stop = station.stop
  if not (stop and stop.valid and partner and partner ~= "") then return false end
  local player = game.get_player(event.player_index)
  if player and not Rights.may(player, "links", station.config.network) then
    player.create_local_flying_text({ text = { "utl-manager.links-not-allowed" }, create_at_cursor = true })
    return false
  end
  local limit = Unlocks.networks_limit(Unlocks.force_of(station))
  local ok = Networks.link(Networks.place_of(stop), station.config.network, partner, limit)
  if ok ~= true then
    local player = game.get_player(event.player_index)
    if player then player.create_local_flying_text({ text = { "utl-gui." .. ok, partner }, create_at_cursor = true }) end
    return false
  end
  return true
end

--- Eingegebenen Netznamen übernehmen: entweder als Heimatnetz oder als neues Zusatznetz.
local function apply_network_name(event, gui, station, target)
  local refs = gui.main.net
  local name = Nets.edit_text(refs, target)
  Nets.stop_edit(refs, target)
  if target == "home" then
    Nets.apply_home(station.config, name)
  elseif not link_home(event, station, name) then
    return
  end
  changed(event, station, true)
end

Events.on(defines.events.on_gui_click, function(event)
  local tags, gui, station = context(event)
  if not (tags and gui and station) then return end
  local action, cfg = tags.utl_action, station.config
  if action == "close" then
    Window.close(event.player_index)
  elseif action == "window_pos" then
    -- Panel links / rechts / frei (je Spieler): an der neuen Stelle neu aufbauen
    Window.close(event.player_index)
    Window.set_position(event.player_index, tags.side --[[@as string]])
    local player = game.get_player(event.player_index)
    if player then Window.open(player, station) end
  elseif action == "reset" then
    if Values.reset(cfg, tags.key) then changed(event, station, true) end
  elseif action == "req_slot" then
    if event.button == defines.mouse_button_type.right then
      RequestsSection.clear(gui.requests, cfg, tags.slot)
      changed(event, station, false)
    elseif cfg.requests[tags.slot] then
      RequestsSection.select(gui.requests, cfg, tags.slot)
    end
  elseif action == "req_confirm" then
    if RequestsSection.confirm(gui.requests, cfg) then changed(event, station, false) end
  elseif action == "req_cancel" then
    RequestsSection.select(gui.requests, cfg, nil)
  elseif action == "cleanup_all" then
    if CleanupSection.toggle(cfg, tags.key) then changed(event, station, true) end
  elseif action == "network_chip" then
    -- Verbindung lösen (bei einem Partner: aus dem Stern seines Zentrums austreten)
    local stop = station.stop
    local player = game.get_player(event.player_index)
    if player and not Rights.may(player, "links", cfg.network) then
      player.create_local_flying_text({ text = { "utl-manager.links-not-allowed" }, create_at_cursor = true })
    elseif stop and stop.valid and Networks.unlink(Networks.place_of(stop), cfg.network, tags.network) then
      changed(event, station, true)
    end
  elseif action == "network_rename" then
    Nets.start_edit(gui.main.net, "home", cfg.network)
  elseif action == "network_new" then
    Nets.start_edit(gui.main.net, "extra", "")
  elseif action == "network_confirm" then
    apply_network_name(event, gui, station, tags.target)
  elseif action == "network_cancel" then
    Nets.stop_edit(gui.main.net, tags.target)
  end
end)

Events.on(defines.events.on_gui_elem_changed, function(event)
  local tags, gui, station = context(event)
  if not (tags and gui and station) then return end
  local action = tags.utl_action
  if action == "req_slot" then
    RequestsSection.on_elem_changed(gui.requests, station.config, tags.slot, event.element.elem_value)
    changed(event, station, false)
  elseif action == "storage_signal" then
    local value = event.element.elem_value
    StorageSection.set_signal(station.config, tags.slot, type(value) == "table" and value or nil)
    changed(event, station, true)
  elseif action == "cleanup_item" or action == "cleanup_fluid" then
    local value = event.element.elem_value
    CleanupSection.set(station.config, action, tags.slot, type(value) == "string" and value or nil)
    changed(event, station, false)
  end
end)

Events.on(defines.events.on_gui_checked_state_changed, function(event)
  local tags, _, station = context(event)
  if not (tags and station) then return end
  if tags.utl_action == "role" then
    Main.apply_role(station.config, tags.role, event.element.state)
    changed(event, station, true)
  elseif tags.utl_action == "toggle" then
    if Values.toggle(station.config, tags.key, event.element.state) then
      local toggle = Fields.toggles[tags.key]
      changed(event, station, toggle ~= nil and toggle.rebuild == true) -- neue Abschnitte → Fenster neu
    end
  elseif tags.utl_action == "storage_leftover" then
    StorageSection.set_leftover(station.config, event.element.state)
    changed(event, station, true)
  elseif tags.utl_action == "cleanup_offer" then
    CleanupSection.set_offer(station.config, event.element.state)
    changed(event, station, true)
  elseif tags.utl_action == "elevator_network" then
    -- gilt fürs ganze Netz des Teams, nicht nur für diese Station
    local stop = station.stop
    if stop and stop.valid then
      Elevators.set_enabled(stop.force_index, station.config.network, event.element.state)
      changed(event, station, true)
    end
  end
end)

-- Auswahllisten des Netzwerk-Abschnitts: Heimatnetz und „Netz hinzufügen“.
Events.on(defines.events.on_gui_selection_state_changed, function(event)
  local tags, gui, station = context(event)
  if not (tags and gui and station) then return end
  local action, element = tags.utl_action, event.element
  if action == "network_pick" then
    local name = element.get_item(element.selected_index)
    if type(name) == "string" then
      Nets.apply_home(station.config, name)
      changed(event, station, true)
    end
  elseif action == "cleanup_offer_tier" then
    if CleanupSection.set_tier(station.config, element.selected_index) then changed(event, station, false) end
  elseif action == "network_add_pick" then
    local index = element.selected_index
    if index > 0 then
      local name = element.get_item(index)
      if type(name) == "string" and link_home(event, station, name) then
        changed(event, station, true)
      end
    end
  end
end)

Events.on(defines.events.on_gui_text_changed, function(event)
  local tags, gui, station = context(event)
  if not (tags and gui and station) then return end
  local action, cfg = tags.utl_action, station.config
  if action == "value" then
    if Values.apply(cfg, tags.key, event.element.text) then changed(event, station, false) end
  elseif action == "req_stacks" or action == "req_items" then
    RequestsSection.sync(gui.requests, cfg, action)
  elseif action == "storage_min" or action == "storage_max" then
    -- kein Neuaufbau: sonst verlöre das Feld beim Tippen den Fokus
    if StorageSection.set_number(cfg, action, tags.slot, event.element.text) then changed(event, station, false) end
  end
end)

Events.on(defines.events.on_gui_confirmed, function(event)
  local tags, gui, station = context(event)
  if not (tags and gui and station) then return end
  local action = tags.utl_action
  if action == "req_stacks" or action == "req_items" then
    if RequestsSection.confirm(gui.requests, station.config) then changed(event, station, false) end
  elseif action == "value" then
    changed(event, station, true) -- Reset-Knöpfe an/aus neu setzen
  elseif action == "network_name" then
    apply_network_name(event, gui, station, tags.target)
  end
end)

-- Einstellungen per Shift-Klick eingefügt: offene Fenster dieser Station neu aufbauen.
Events.on(defines.events.on_entity_settings_pasted, function(event)
  local entity = event.destination
  if not (entity and entity.valid and entity.unit_number) then return end
  local station = Registry.get(entity.unit_number)
  if not station then return end
  for player_index, gui in pairs(storage.guis) do
    local player = game.get_player(player_index)
    if player and gui.unit == station.unit then Window.open(player, station) end
  end
end)

--- Pipette (Q) über einem gefüllten Anforderungs-Slot. Nur gesperrte Slots: die übergeht die Pipette
--- des Spiels; bei allen anderen Knöpfen pipettiert das Spiel selbst (sonst doppelt).
local function on_pipette(event)
  local element = event.element
  if not (element and element.valid and element.type == "choose-elem-button" and element.locked) then return false end
  local tags, _, station = context(event)
  if not (tags and station and tags.utl_action == "req_slot") then return false end
  local player = game.get_player(event.player_index)
  return player ~= nil and RequestsSection.pipette(player, station.config, tags.slot)
end
Events.on("utl-pipette", on_pipette)

-- Nach einem Mod-Update alle Fenster schließen; sie werden beim nächsten Klick neu gebaut.
Events.on_configuration_changed(Window.close_all)

Heartbeat.add_task("station-gui-refresh", C.gui_refresh_every, Window.refresh_all)

return { on_pipette = on_pipette } -- für den Test-Aufruf pipette_request_slot (remote.lua)
