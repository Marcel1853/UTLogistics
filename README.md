# Unified Train Logistics (UTL)

[![Factorio](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMarcel1853%2FUTLogistics%2Fmain%2Finfo.json&query=%24.factorio_version&label=Factorio&color=green)](https://factorio.com)
[![Version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMarcel1853%2FUTLogistics%2Fmain%2Finfo.json&query=%24.version&label=version&color=orange)](https://mods.factorio.com/mod/UTLogistics)
[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://github.com/Marcel1853/UTLogistics/blob/main/LICENSE)

> **Beta of 0.1.0 – updated to beta 2 (14 December 2026):** [download it on GitHub](https://github.com/Marcel1853/UTLogistics/releases/tag/v0.1.0-beta-2). It is not on the mod portal.
> New in beta 2: the UTL train stop has its own window, including the circuit connection with red and green wire.
>
> ⚠️ **Don't switch back and forth between the beta and the normal version with the same save**, this can cause errors.
> Make an extra copy of your save for the beta or start a new game. Please report bugs as a [GitHub issue](https://github.com/Marcel1853/UTLogistics/issues).

A train dispatcher for Factorio 2.1. You tell your stations what they have and what they need, and
UTL sends empty trains from the depot to pick it up and drop it off. Fuel stops, cleanup of leftover
cargo and an overview window are built in, so you need only this one mod.

I don't compare UTL with other train dispatchers, and I won't. Modding isn't a competition for me. I build
UTL because I enjoy it and want trains to work the way I like. Every dispatcher has its own ideas, so use
the one you have the most fun with.

*Deutsch: [README-de.md](https://github.com/Marcel1853/UTLogistics/blob/main/README-de.md)*

**The [wiki](https://github.com/Marcel1853/UTLogistics/wiki) explains everything with pictures.** This page is the short version.

- Needs Factorio 2.1 and [flib](https://mods.factorio.com/mod/flib). Space Age is optional.
- Languages: English and German. Russian, Chinese, French, Spanish, Polish and Brazilian Portuguese are
  AI translations – corrections are welcome on GitHub.
- Research **“UTL: Station combinator”** to start, then **“Unified Train Logistics”** for the UTL train
  stop. Extras come with later research. If you don't want to research the extras, turn off the map
  setting “UTL features need research”.

## Quick start

1. Build a **UTL train stop** and tick **Depot**. This is where empty trains wait.
2. Give a train a schedule with only that depot stop and set it to automatic. The train must be empty.
3. Build a second UTL train stop, tick **Provider** and connect a chest to the stop with a red or green
   wire. Inserters load the train.
4. Build a third one, tick **Requester**, click a request slot and enter what you want, e.g. 8000 iron
   plates. Inserters unload the train.

That's it. When the requester runs low, a train drives depot → provider → requester → depot.

Shift + right-click a station and Shift + left-click another to copy the settings. Blueprints and
Ctrl + C / Ctrl + V keep them too.

## Stations

You can use a **UTL train stop** (replaces the normal one, you can build it on top) or put a **UTL
station combinator** next to a normal train stop and wire its output to the stop. Both work the same
and need no power.

Each station gets a role:

- **Provider** – offers what is in its chests (positive signals).
- **Requester** – asks for goods. The amount is the stock you want to have, not the amount per train:
  UTL only brings what is missing, minus what is already on the way.
- **Provider and requester** at once – a buffer.
- **Active provider** – gets emptied even if nobody asks: first to requesters, then to storages,
  the rest to cleanup.
- **Depot** – empty trains wait here.
- **Fuel station** – trains go here when a locomotive drops below 40 %. If you like, it orders
  its own fuel or offers fuel to other stations.
- **Cleanup** – trains that still have cargo get emptied here.
- **Storage** – keeps a stock between a minimum and a maximum: below the minimum it requests, above it
  it offers.

Per station you can set train length, max. trains, thresholds, priorities and a minimum load per trip
(for example “only leave with at least 70 % of the train filled”). Number fields accept
math like `4000*2`.

The station window tells you what's still missing (a “next step”, e.g. a wire to the chests) and why a good is
waiting (e.g. “provider only has 1200, request threshold 10000”). The hints can be turned off per player.

## Networks

Every station has a network name. Stations only work with others of the same name, so you can run
separate systems on one map, each with its own depots. Leave the field empty and everything is in one
network.

With research you can link networks so they share trains, depots, fuel and cleanup stations.

Rebuilding? Pause everything with the pause button in the shortcut bar, one network in the UTL Manager or a
single station in its window. Running deliveries finish, then the trains wait in the depot. Pausing networks or
everything is for admins and team leaders; they can give other players that right in the manager's **Rights** tab.
[Wiki – Networks](https://github.com/Marcel1853/UTLogistics/wiki/Networks)

## How trains run

- UTL doesn't replace your schedule. Provider and requester are added as temporary stops and removed
  after the train leaves. Train groups and interrupts keep working.
- The train waits at the provider until the order is loaded and at the requester until it is empty.
- One train can carry several items. Fluids work too (one fluid per trip).
- UTL picks a free train that fits the most in one trip and is close by, and checks that it can reach
  both stations.
- Requests with the same priority are served oldest first.
- The vanilla train limit of the stop still counts.

Trains low on fuel visit the nearest fuel station first. If there is none, they keep driving until 10 %
and then stay in the depot with an alert. Trains with leftover cargo go to a cleanup station. A cleanup
can offer its contents again, like a provider.
[Wiki – Fuel, cleanup and depots](https://github.com/Marcel1853/UTLogistics/wiki/Fuel-cleanup-and-depots)

## Mixed chests

A provider can keep several goods in one chest. During a delivery UTL sets the wagon filters to the
ordered goods, so a plain inserter loads only those. Next to every stop there is a small **order
output** with the current job as signals – use it for filter inserters, pumps or lamps.
[Wiki – Mixed providers and job output](https://github.com/Marcel1853/UTLogistics/wiki/Mixed-providers-and-job-output)

## UTL Manager

Open it with the locomotive button in the shortcut bar or Ctrl + Shift + U. It shows depots, stations,
networks, what is in stock, the last 100 deliveries, statistics and alerts. Click a station to see it
on the map, click a train to follow it.

The Filter button next to the magnifier filters everything by one item or fluid – or just click a good's
icon. Right-click the button to clear. You can set the window size yourself: Settings → Mod settings → Per
player. Something wrong? **Report a problem** in the Alerts tab (or `/utl-report`) checks the usual settings
first and builds a report for a GitHub issue. `/utl-log` writes all trains with a job to a file you can
attach: what they wait for, their cargo and what the provider has. Admins can watch the same live with `/utl-debug`.

![UTL Manager filtered by copper plate: only the two stations with copper plates are listed](https://raw.githubusercontent.com/wiki/Marcel1853/UTLogistics/images/utl-manager-ware-filter.png)

**Pipette (Q)** works on every goods icon in the UTL windows: you get that good in your hand. Click the
Filter button or an empty request slot with it, and it's entered there.

![Pipette in the station window: hover over a good, press Q, and it's in your hand](https://raw.githubusercontent.com/wiki/Marcel1853/UTLogistics/images/utl-pipette.png)

UTL also uses normal Factorio alerts: no train available, leftover cargo, train stuck and so on. Each
can be turned off.
[Wiki – UTL Manager and alerts](https://github.com/Marcel1853/UTLogistics/wiki/UTL-Manager-and-alerts)

## Status display

Wire a normal display panel to a UTL station and it shows what is going on: blue = train on the way,
green = train at the stop, cyan = train waiting in the depot, yellow = nothing to do, red = stop
disabled. Above it you see the train number and its cargo.

![Display panels at UTL stations in the five colors](https://raw.githubusercontent.com/wiki/Marcel1853/UTLogistics/images/utl-status-display.png)

## Train stop look

UTL train stops look like normal ones by default. In the startup settings you can switch to the UTL
look: a lattice mast with a control cabinet and cables. You can switch back any time.

![The UTL look of the train stop in all four directions](https://raw.githubusercontent.com/wiki/Marcel1853/UTLogistics/images/utl-stop-look.png)

## More features

- **Blueprints with parameters** – goods, amounts and role can be asked when you place a blueprint.
  The UTL parameter planner in the shortcut bar makes this easy.
- **Network combinator** – puts the state of a network on the circuit network: stock, demand,
  shortage, trains.
- **Teams and planets** are kept apart. Every planet needs its own depots and trains.
- **Top up while loading** (off by default) – if the requester needs more while the train is still
  loading, it is added to the same trip.
- **Second provider** (off by default) – if one provider doesn't have enough, the train picks up the
  rest at a second one on the way.
- **Next job right away** – after unloading, a train can take the next job without going back to the
  depot first.

All settings: [Wiki – Settings](https://github.com/Marcel1853/UTLogistics/wiki/Settings)

## Other mods

- **“Trains” tab in the crafting menu:** UTL collects rails, signals, train stops, locomotives, wagons and
  train combinators – also from other mods – in its own “Trains” tab. If another mod already has a train
  tab, the UTL items go there instead. **Don't want it?** Settings → Mod settings → Startup → **“Trains”
  tab** → *Off*: nothing is re-sorted, only the UTL items stay in the UTL tab.
- **[Cargo Ships](https://mods.factorio.com/mod/cargo-ships):** ports become UTL stations and ships
  deliver like trains. A shortcut button turns a rail blueprint into a waterway blueprint.
- **[Space Exploration](https://mods.factorio.com/mod/space-exploration):** trains can deliver
  through the space elevator between a planet and its orbit.
  [Wiki – Space elevator](https://github.com/Marcel1853/UTLogistics/wiki/Space-elevator)
- **Mod authors:** there is a remote interface, events and an add-on API.
  [Wiki – For mod authors](https://github.com/Marcel1853/UTLogistics/wiki/For-mod-authors)

## Performance

UTL does its work in small steps and only looks at stations that changed. In the load test (384 trains,
880 stations, no factory around it) UTL needs about 0.24 ms per tick on average. Most of the time goes
to the game's own train movement and pathfinding.

## Learn it in the game

- **Scenarios** (New game → Scenarios): small examples you can watch, plus the load test.
  [Wiki – Scenarios and tips](https://github.com/Marcel1853/UTLogistics/wiki/Scenarios-and-tips)
- **Tips & tricks** has a UTL category with seventeen short scenes.
- After an update, one line in the chat says what is new.
- Questions: [Wiki – FAQ](https://github.com/Marcel1853/UTLogistics/wiki/FAQ-and-troubleshooting) or the
  [discussion](https://mods.factorio.com/mod/UTLogistics/discussion).

## How UTL is made

I'm Marcel. UTL is written with AI (Claude by Anthropic) – the code and most of the texts. I decide what
it should do and test every version myself in my own saves before it goes online. There are also
automated tests in [`tools/`](https://github.com/Marcel1853/UTLogistics/tree/main/tools). I play and
test on a Ryzen 7 5700G with no graphics card.

Bug reports and ideas help a lot – post them in the
[discussion](https://mods.factorio.com/mod/UTLogistics/discussion). Want to work on UTL yourself? Start with
[CONTRIBUTING.md](https://github.com/Marcel1853/UTLogistics/blob/main/CONTRIBUTING.md).

## Thanks

UTL gets better through the people who play it and tell me what's missing. Thank you!

- **takacshello** – pull requests #15, #17 and #18: the pipette (Q) on filled request slots, amounts
  that stay readable on hover, and k/M/G in number fields (“16k”).
- **ttomiczek** – many detailed bug reports and ideas on GitHub: pausing networks and stations, quality
  on goods icons, coordinates in the manager, trains that reuse their leftover cargo, locked slots per
  good, the job output per train and its position, lowering the order to the stock on arrival, fuel
  stations that offer fuel, the alert for unevenly loaded wagons, the role filter in the manager, the
  developer documentation and more.
- **momift** – mixed chests: wagon filters and the job output.
- **NightWolf_89** – the “Active provider” role and the job output in blueprints.
- **Darnax** – support for Cargo Ships and the Space Exploration space elevator.
- **Serjevski** – the goods filter in the UTL Manager.
- **AlanVncs** – the Brazilian Portuguese translation.
- **HonkTm** – a readable description instead of AI filler.
- Bug reports and feedback: hechang27, jrivard, Lt_Tinkle, CapnSudz, 00swinter, roffl8, dzbanek.

## License

[Apache License 2.0](https://github.com/Marcel1853/UTLogistics/blob/main/LICENSE). You may use and
change UTL, also in your own mods, as long as you keep `LICENSE` and `NOTICE` and link to
[github.com/Marcel1853/UTLogistics](https://github.com/Marcel1853/UTLogistics).
