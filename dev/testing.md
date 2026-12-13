# Testing

The game tests start a real Factorio without graphics. Each one uses its own temporary data folder; your saves and settings are
not touched. Output of the tests is German.

## What you need

- Linux with bash, Python 3, `jq`, `zip` and `rsync`
- Factorio 2.1. Set the path to the program: `export FACTORIO=/path/to/factorio/bin/x64/factorio`
- The repository as a folder in Factorio's `mods` folder, next to `flib_*.zip`
- For the ship test also the zips of Cargo Ships, its graphics mod and Robot256Lib
- For lint: the submodule `dev/skills/factorio-modding-skill` and VS Code with the Lua and Factorio Modding Tool Kit (FMTK) extensions

## Before a pull request

```
tools/pr-check.py          no Factorio needed: Lua syntax, JSON, translations, changelog, README length
tools/test-all.sh          lint, self test, ship test, elevator test
tools/test-all.sh --tips   also the tips & tricks scenes
```

GitHub runs `tools/pr-check.py` and the packaging for every pull request. It cannot run the game tests, so please say in the
pull request whether you ran them. If you can't, that's fine; just mention it.

## All tests

| Script | What it does |
|---|---|
| `tools/selftest.sh` | More than 350 checks with real trains: stations, deliveries, refuelling, cleanup, blueprints, remote interface |
| `tools/shiptest.sh` | Deliveries by ship with Cargo Ships |
| `tools/setest.sh` | Deliveries through a space elevator, with a stand-in for the Space Exploration interface |
| `tools/tipstest.sh` | Runs every tips & tricks scene; pick some with `SCENES="basic fuel"` |
| `tools/loadtest.sh [ticks]` | Large map, measures the time per tick |
| `tools/updatetest.sh` | Loads saves of the version on `main` with your version |
| `tools/testtools.sh`, `tools/addontest.sh` | Open the game with graphics to look at windows and scenarios |

`KEEP=1` keeps the temporary folder of most tests, including the log.

## Adding a test

The self test is a small mod in `tools/selftest/`. Each `rounds-*.lua` file holds one or more rounds (R1, R2, …). A round builds its own
track or surface, so it does not disturb the others. `rounds-place.lua` is a short example.

For a bug fix, run the new round once against the old code. It has to fail there; otherwise it does not test the bug.

Windows need a player and can't be tested without graphics. Please look at them in the game and add a screenshot to the pull
request.
