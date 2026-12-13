# Contributing to UTL

Thank you for helping! Bug reports, ideas, translations and pull requests are all welcome.

## Bugs and ideas

Open an [issue](https://github.com/Marcel1853/UTLogistics/issues/new/choose) or write in the
[discussion](https://mods.factorio.com/mod/UTLogistics/discussion) on the mod portal. For a bug, please attach the save and
`factorio-current.log`.

## Pull requests

For anything bigger than a small fix, open an issue first. That way we can check whether it fits before you spend time on it.

UTL should keep doing a few things well:

- Few trains, full loads, short trips
- One mod that does everything; extras can be switched off
- The player's schedule is never overwritten
- UPS and FPS stay stable
- New switches default to the previous behaviour

Please keep to these points:

- One topic per pull request, commit messages in English.
- Texts are needed in English (`locale/en`). Add German if you can; I fill in the rest.
- Changed saved data needs a migration.
- Please don't change the version number; I do that for the release.
- Don't copy code or graphics from other mods.
- AI help is fine, UTL is made with it too. Please check the result yourself.

Contributors are named in the README. By contributing you agree that your work is published under the
[Apache License 2.0](LICENSE).

## Setting up

Clone the repository into Factorio's `mods` folder:

```
git clone --recurse-submodules https://github.com/Marcel1853/UTLogistics.git
```

If you already have a copy without the submodule:

```
git submodule update --init
```

You also need [flib](https://mods.factorio.com/mod/flib). Don't update this copy through Factorio's mod manager: it replaces the
folder, and your changes are gone.

## Documentation

- [dev/architecture.md](dev/architecture.md): how UTL works inside
- [dev/testing.md](dev/testing.md): how to run the tests
- [dev/ideen.md](dev/ideen.md): open ideas (German)
- [dev/pläne/](dev/pläne): plans of the larger changes (German)
- [dev/grafik.md](dev/grafik.md): how the graphics are made (German)
- [AGENTS.md](AGENTS.md): notes for AI assistants

## Factorio modding skill

`dev/skills/factorio-modding-skill` is a link to my Factorio skill: checked Factorio 2.1 knowledge, test templates and tools for
AI assistants. It comes from [MySkillsAi-s](https://github.com/Marcel1853/MySkillsAi-s), branch `factorio-modding-skill`, which holds
only this skill. To use it in Claude Code, copy the folder into your skills:

```
cp -r dev/skills/factorio-modding-skill ~/.claude/skills/
```

The link points to a fixed version and does not update itself.
