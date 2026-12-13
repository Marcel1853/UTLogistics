# Notes for AI assistants

UTL (Unified Train Logistics) is a train dispatcher mod for Factorio 2.1, written in Lua. People should read
[CONTRIBUTING.md](CONTRIBUTING.md); the rules there apply to you as well.

## Read first

- [dev/architecture.md](dev/architecture.md): structure, storage, dispatcher, performance rules
- [dev/testing.md](dev/testing.md): how to run the tests
- `dev/skills/factorio-modding-skill/SKILL.md`: general Factorio 2.1 knowledge and known pitfalls. It is a git submodule; if the
  folder is empty, run `git submodule update --init`.
- The official API: https://lua-api.factorio.com/latest/. Check every API call there. Do not rely on memory, much changed in 2.x.

## The basic idea

Measure every change against these points. If something does not fit, do not build it; ask in an issue first.

1. Few trains, full loads, short trips.
2. One mod that does everything; extras can be switched off.
3. The player's schedule is never overwritten.
4. UPS and FPS stay stable: nothing per tick, fixed amounts of work.
5. Nobody notices a difference without changing a setting: new switches default to the previous behaviour.

## Rules

- Keep files small (below about 400 lines) and put each area in its own folder. Chat commands only in `scripts/commands/`, windows
  only in `scripts/gui/`.
- Every visible text goes into `locale/`, in all eight languages, with the same keys, placeholders (`__1__`) and rich text tags.
- Comments and log messages are in English. German texts (`locale/de`) use real umlauts. Identifiers in the code are ASCII.
- Changed `storage` data needs a migration. A changed window needs a higher `GUI_VERSION`.
- Never modify other mods and never copy code or graphics from them.
- Do not mention other train dispatcher mods in code, comments or texts.
- Do not change the version in `info.json`. Releases are made by the maintainer.
- Commit messages are in English.
- Run `tools/pr-check.py` and, if Factorio is available, `tools/test-all.sh`. Report honestly what you ran and what failed.
