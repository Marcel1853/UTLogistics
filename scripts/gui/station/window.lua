--- Stationsfenster im Aufbau von LTN Combinator Modernized:
---   links:  Status, Vorschau, Netzwerk, Rollen, Mengen-Editor, Anforderungs-Slots, Live-Waren
---   rechts: Abschnitte Allgemein / Anbieter / Abnehmer / Depot mit Symbol-Zeilen
--- UTL-Combinator:  eigenes Fenster, beide Kästen nebeneinander.
--- UTL-Haltestelle: Panel links am Vanilla-Haltestellenfenster (rechts sitzt das Schaltungs-Panel), Kästen untereinander,
---                  ohne Vorschau (die zeigt Vanilla schon).
local C = require("scripts.core.constants")
local Builder = require("scripts.gui.common.builder")
local Main = require("scripts.gui.station.panel-main")
local Values = require("scripts.gui.station.panel-values")
local Options = require("scripts.gui.station.panel-options")
local RequestsSection = require("scripts.gui.station.section-requests")
local Goods = require("scripts.gui.station.section-goods")
local CleanupSection = require("scripts.gui.station.section-cleanup")
local StorageSection = require("scripts.gui.station.section-storage")
local Addons = require("scripts.api.addons")
local Registry = require("scripts.stations.registry")
local Fields = require("scripts.stations.fields")

local Window = {}

local NAME = "utl_station_window"
-- Im freien Modus: kleines Panel am Vanilla-Haltestellenfenster nur mit den Positions-Knöpfen. Das freie Fenster
-- liegt nach dem Öffnen hinter dem Haltestellenfenster (Factorio legt das zuletzt geöffnete/angeklickte nach vorn)
-- – ohne dieses Panel kam man nicht mehr ans Andocken (Fehlermeldung 00swinter, 04.11.2026).
local DOCK = "utl_station_dock"
-- Bei jedem Umbau des Fensters erhöhen: offene Fenster aus alten Spielständen werden dann
-- geschlossen statt mit falschem Aufbau aufgefrischt.
local GUI_VERSION = 24 -- 24: Reiter „Optionen“ (Ausgabe, Platz, pausiert) · 23: Reiter scrollen statt über den Bildschirm hinaus · 22: Schalter „pausiert“ · 21: 21: Hinweise und „Warum kommt kein Zug?“ unter dem Status · 11: Netzwerk-Abschnitt aufgeräumt · 12: Cleanup-Angebot · 13: Lager · 14: Rechnen mit s
-- 20: Andock-Panel im freien Modus (Knöpfe links/rechts/frei am Haltestellenfenster)
-- 19: Rollen und Abschnitte von Add-ons (Schnittstelle für andere Mods)
-- 18: Position des Panels wählbar (links/rechts/frei), Tankstelle „Treibstoff anfordern“
-- 17: Rolle „Aktiver Anbieter“, Rollen im Rahmen
-- 16: Schalter „über den Weltraumaufzug liefern“ (nur mit Space Exploration)
-- 15: Depot-Ausgabe, Panel auch am UTL-Hafen

--- Namen der UTL-Haltestellen, an deren Fenster das Panel hängt – nur die, die es als Prototyp
--- gibt (den UTL-Hafen nur mit Cargo Ships).
local function anchor_names()
  local names = {}
  for name in pairs(C.utl_stops) do
    if prototypes.entity[name] then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end
-- Breiten passend zum Inhalt (Kasten-Innenrand 2 × 12 px):
local LEFT_WIDTH = 10 * 40 + 24 -- 10 Slots
local RIGHT_WIDTH = 380         -- Reset 20 + Symbol 32 + Beschriftung 190 + Feld 80 + Ränder

function Window.is_window(element)
  return element and element.valid and element.name == NAME
end

--- Wo das Panel an der UTL-Haltestelle sitzt (je Spieler, Wunsch Marcel): "left" (Standard),
--- "right" oder "free" (eigenes, verschiebbares Fenster).
local POSITIONS = { "left", "right", "free" }
function Window.position(player_index)
  local p = storage.station_window_pos and storage.station_window_pos[player_index]
  return p and p.side or "left"
end

function Window.set_position(player_index, side)
  storage.station_window_pos = storage.station_window_pos or {}
  local p = storage.station_window_pos[player_index] or {}
  p.side = side
  storage.station_window_pos[player_index] = p
end

function Window.close(player_index)
  local gui = storage.guis[player_index]
  storage.guis[player_index] = nil
  local frame = gui and gui.frame
  if frame and frame.valid then
    -- freies Fenster: Stelle merken
    if gui.free and frame.parent and frame.parent.name == "screen" then
      storage.station_window_pos = storage.station_window_pos or {}
      local p = storage.station_window_pos[player_index] or { side = "free" }
      p.location = frame.location
      storage.station_window_pos[player_index] = p
    end
    frame.destroy()
  end
  if gui and gui.dock and gui.dock.valid then gui.dock.destroy() end
end

--- Alle UTL-Fenster schließen (nach Mod-Update); auch verwaiste ohne storage-Eintrag.
function Window.close_all()
  for player_index in pairs(storage.guis) do Window.close(player_index) end
  for _, player in pairs(game.players) do
    for _, root in ipairs({ player.gui.screen, player.gui.relative }) do
      for _, name in ipairs({ NAME, DOCK }) do
        if root[name] then root[name].destroy() end
      end
    end
  end
end

--- Pfeile „links / rechts / frei“ in der Titelleiste des Haltestellen-Panels (wie Vanilla
--- „zurück/weiter“); die aktive Stellung ist gedrückt.
local function position_buttons(bar, player)
  local side = Window.position(player.index)
  local sprites = { left = "utility/backward_arrow", right = "utility/forward_arrow", free = "utility/expand" }
  for _, p in ipairs(POSITIONS) do
    bar.add({ type = "sprite-button", style = "frame_action_button", sprite = sprites[p], toggled = p == side,
      tooltip = { "utl-gui.window-position-" .. p }, tags = { utl_action = "window_pos", side = p } })
  end
end

--- Andock-Panel am Vanilla-Haltestellenfenster (nur im freien Modus): Titel und die Knöpfe links/rechts/frei.
local function dock_panel(player)
  local panel = player.gui.relative.add({
    type = "frame",
    name = DOCK,
    direction = "vertical",
    anchor = { gui = defines.relative_gui_type.train_stop_gui, position = defines.relative_gui_position.left,
      names = anchor_names() },
  })
  local bar = panel.add({ type = "flow", style = "flib_titlebar_flow" })
  bar.add({ type = "label", style = "frame_title", caption = { "utl-gui.station-title" }, ignored_by_interaction = true })
  bar.add({ type = "empty-widget", style = "flib_horizontal_pusher", ignored_by_interaction = true })
  position_buttons(bar, player)
  return panel
end

--- `standalone`: Haltestellen-Panel als eigenes Fenster statt am Vanilla-Haltestellenfenster (Tipps-
--- Szenen: dort schöbe das Schaltungsfenster der Haltestelle das Panel aus dem Bild).
local function create_frame(player, station, standalone)
  local side = Window.position(player.index)
  if station.kind == "stop" and not standalone and side ~= "free" then
    local panel = player.gui.relative.add({
      type = "frame",
      name = NAME,
      direction = "vertical",
      anchor = {
        gui = defines.relative_gui_type.train_stop_gui,
        -- Standard links (rechts sitzt das Schaltungs-Panel); wählbar über die Knöpfe oben im Panel
        position = side == "right" and defines.relative_gui_position.right or defines.relative_gui_position.left,
        names = anchor_names(), -- UTL-Haltestelle und (mit Cargo Ships) UTL-Hafen
      },
    })
    -- eigene Titelleiste (statt caption): Platz für die Positions-Pfeile wie bei Vanilla „zurück/weiter“
    local bar = panel.add({ type = "flow", style = "flib_titlebar_flow" })
    bar.add({ type = "label", style = "frame_title", caption = { "utl-gui.station-title" }, ignored_by_interaction = true })
    bar.add({ type = "empty-widget", style = "flib_horizontal_pusher", ignored_by_interaction = true })
    position_buttons(bar, player)
    return panel
  end
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  local saved = storage.station_window_pos and storage.station_window_pos[player.index]
  if station.kind == "stop" and side == "free" and saved and saved.location then
    frame.location = saved.location
  elseif station.kind == "stop" and side == "free" and not standalone then
    -- erstes freies Fenster links oben statt mittig: so verdeckt es das Haltestellenfenster nicht
    frame.location = { x = math.floor(24 * player.display_scale), y = math.floor(player.display_resolution.height * 0.12) }
  else
    frame.auto_center = true
  end
  local bar = Builder.titlebar(frame, { "utl-gui.station-title" }, "close")
  frame.bring_to_front() -- freies Fenster: möglichst vor dem Haltestellen-Fenster
  if station.kind == "stop" and not standalone then
    -- Positions-Pfeile vor dem Schließen-Knopf
    local close = bar.children[#bar.children]
    position_buttons(bar, player)
    close.destroy()
    bar.add({ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
      tooltip = { "gui.close-instruction" }, tags = { utl_action = "close" } })
  end
  return frame
end


--- Inhalt eines Reiters: scrollt, statt höher als der Bildschirm zu werden. Sonst schöbe Factorio das
--- Haltestellenfenster nach unten (Lager mit 20 Waren plus Hinweise, Marcel 12.12.2026).
local function tab_page(tabs, player)
  local page = tabs.add({ type = "scroll-pane", direction = "vertical", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto", style = "flib_naked_scroll_pane_no_padding" })
  page.style.maximal_height = math.max(300, math.floor(player.display_resolution.height / player.display_scale) - 260)
  return page
end

local function box(parent, width)
  local frame = parent.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  frame.style.width = width
  frame.style.vertically_stretchable = true
  local flow = frame.add({ type = "flow", direction = "vertical" })
  flow.style.vertical_spacing = 6
  return flow
end

function Window.open(player, station, standalone)
  -- Neuaufbau derselben Station (Enter, ⟲, Rolle …): Reiter und verschobene Position behalten
  local previous = storage.guis[player.index]
  local keep_tab, keep_location = nil, nil
  if previous and previous.unit == station.unit then
    if previous.tabs and previous.tabs.valid then keep_tab = previous.tabs.selected_tab_index end
    local old = previous.frame
    if old and old.valid and old.parent == player.gui.screen then keep_location = old.location end
  end
  Window.close(player.index)
  -- Reste alter Fenster/Panels ohne storage-Eintrag (z. B. aus älteren Spielständen).
  for _, root in ipairs({ player.gui.screen, player.gui.relative }) do
    for _, name in ipairs({ NAME, DOCK }) do
      if root[name] then root[name].destroy() end
    end
  end

  Fields.fill(station.config) -- fehlende Werte älterer Stationen ergänzen
  local is_stop = station.kind == "stop"
  local frame = create_frame(player, station, standalone)
  if keep_location and frame.parent == player.gui.screen then frame.location = keep_location end
  local left_parent, right_parent, options_parent, tabs
  if is_stop then
    -- Panel an der Haltestelle: drei Reiter statt alles untereinander (passt auf den Bildschirm).
    tabs = frame.add({ type = "tabbed-pane" })
    local tab_station = tabs.add({ type = "tab", caption = { "utl-gui.tab-station" } })
    local tab_values = tabs.add({ type = "tab", caption = { "utl-gui.tab-values" } })
    local tab_options = tabs.add({ type = "tab", caption = { "utl-gui.tab-options" } })
    left_parent = tab_page(tabs, player)
    right_parent = tab_page(tabs, player)
    options_parent = tab_page(tabs, player)
    tabs.add_tab(tab_station, left_parent)
    tabs.add_tab(tab_values, right_parent)
    tabs.add_tab(tab_options, options_parent)
    tabs.selected_tab_index = keep_tab or 1
  else
    local boxes = frame.add({ type = "flow", direction = "horizontal" })
    boxes.style.horizontal_spacing = 12
    left_parent, right_parent = boxes, boxes
  end

  local left = box(left_parent, LEFT_WIDTH)
  local main = Main.build(left, station, not is_stop)
  left.add({ type = "line" })
  -- Lager: Mindest/Höchst je Ware statt Anforderungs-Slots
  local requests = nil
  if not StorageSection.build(left, station) then requests = RequestsSection.build(left, station) end
  local goods = Goods.build(left, station)

  local right = box(right_parent, is_stop and LEFT_WIDTH or RIGHT_WIDTH)
  Options.build(options_parent and box(options_parent, LEFT_WIDTH) or right, station, not is_stop)
  Values.build(right, station)
  CleanupSection.build(right, station)
  -- Abschnitte von Add-ons (register_gui_section): leeren Flow übergeben, das Add-on baut darin
  for _, entry in ipairs(Addons.list("sections")) do
    local flow = right.add({ type = "flow", direction = "vertical", tags = { utl_addon = entry.mod } })
    Addons.call(entry.mod, entry.interface, entry.build, flow, station.unit, player.index)
    if flow.valid and #flow.children == 0 then flow.destroy() end
  end

  -- Beim Combinator ersetzt unser Fenster das Vanilla-Fenster.
  if standalone or not is_stop then player.opened = frame end
  local free = station.kind == "stop" and not standalone and Window.position(player.index) == "free"
  storage.guis[player.index] = {
    version = GUI_VERSION, frame = frame, unit = station.unit, main = main, requests = requests, goods = goods,
    tabs = tabs, standalone = standalone, free = free, dock = free and dock_panel(player) or nil,
  }
  Window.refresh(player.index)
end

--- Aktualisiert Status und Live-Waren. Schließt das Fenster, wenn die Station weg ist.
function Window.refresh(player_index)
  local gui = storage.guis[player_index]
  if not gui then return end
  if gui.version ~= GUI_VERSION then -- Fenster aus älterer Mod-Fassung
    Window.close(player_index)
    return
  end
  local station = Registry.get(gui.unit)
  if not (station and station.entity.valid and gui.frame.valid) then
    Window.close(player_index)
    return
  end
  Main.refresh(gui.main, station, game.get_player(player_index))
  Goods.refresh(gui.goods, station)
end

--- Heartbeat-Aufgabe: nur offene Fenster auffrischen.
function Window.refresh_all()
  for player_index in pairs(storage.guis) do
    local player = game.get_player(player_index)
    if player and player.connected then Window.refresh(player_index) end
  end
end

--- Reiter des Haltestellen-Panels wählen (1 = Station, 2 = Werte, 3 = Optionen); der Combinator hat keine Reiter.
function Window.select_tab(player_index, index)
  local gui = Window.get(player_index)
  if gui and gui.tabs and gui.tabs.valid then gui.tabs.selected_tab_index = index end
end

function Window.get(player_index)
  local gui = storage.guis[player_index]
  if gui and gui.version == GUI_VERSION then return gui end
  return nil
end


return Window
