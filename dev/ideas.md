# Open ideas

Things that are not decided or planned yet. An entry here is not a promise. Got an idea of your own? Open an
[issue](https://github.com/Marcel1853/UTLogistics/issues/new/choose).

| Idea | What it is about | Open |
|---|---|---|
| Remove surplus trains (#2) | Find trains that a network doesn't need in the long run | How UTL can tell for sure, and what happens to the train then |
| Buffer per wagon | A provider only calls a train once every wagon can be filled | As an option, off by default |
| Rules per station | Own conditions for when a station offers or requests | Must not run while reading the signals (performance) |
| "Fast track" sign | A sign marks tracks for through traffic, UTL routes long trips over them with a waypoint | The track costs belong to the game. Every extra stop costs a path search |
| Terminal stations and train direction | Asymmetric trains stand in a different position depending on how they enter, so inserters miss the wagons | Just a tip, an alert, or a station field "allowed train layout" |
| Fill depots with trains automatically | Together with Train Construction Site: only build new trains when some are really missing | UTL has to calculate whether a train is missing. The upper limit is the number of free depot places |
| Technology for the station combinator | A technology of its own before the UTL train stop, rework the recipe | Existing saves have to get it as well (migration) |
| Skip stations without new signals | Use `LuaEntity::get_signals_changed` (since Factorio 2.1.21) when reading | Changed thresholds still have to trigger a new read, and both wire colours count |
| Self-test on GitHub | Run the game tests for every pull request | Needs Factorio without graphics and flib on GitHub |
| Tests end by themselves | `LuaBootstrap::finish_test()` (since Factorio 2.1.24) instead of a fixed running time | – |
| Split into several mods | Move graphics and, where needed, logic into their own mods | Only once the package grows beyond 200 MB |

## Rejected

| Idea | Reason |
|---|---|
| Networks as a bitmask | Networks with names are easier to understand |
| Extra networks per station | Replaced by linked networks (star) |
| Reversible inserter | It was built and removed again: the signals `utl-loading` and `utl-unloading` are enough to switch inserters yourself |
