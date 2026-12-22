#!/usr/bin/env bash
# Experiment blueprint parameters WITH graphics (opens a Factorio window, Steam asks for permission!).
# Loads the scenario utl-paramtest/paramtest: UTL train stop (requester) with request parameter-1 = 500;
# its blueprint is in the inventory. To test, place the blueprint and choose item/amount/role in the dialog.
# The log ([PARAM] lines) is in $WORK/data/factorio-current.log. You close Factorio yourself.
set -euo pipefail
MOD_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FACTORIO="${FACTORIO:-/mnt/6459bc3a-dd91-42e5-8723-71427d99d0ba/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
WORK="${WORK:-$HOME/.cache/utl-paramtest}"
mkdir -p "$WORK/mods" "$WORK/data"
ln -sfn "$MOD_DIR" "$WORK/mods/UTLogistics"
ln -sfn "$MOD_DIR/tools/paramtest/utl-paramtest_0.0.1" "$WORK/mods/utl-paramtest_0.0.1"
# Creative Mod (if installed): ghosts from blueprints are built at once
for dep in "$MOD_DIR"/../creative-mod_*.zip; do [ -e "$dep" ] && ln -sfn "$(realpath "$dep")" "$WORK/mods/$(basename "$dep")"; done
for dep in "$MOD_DIR"/../flib_*.zip; do [ -e "$dep" ] && ln -sfn "$(realpath "$dep")" "$WORK/mods/$(basename "$dep")"; done
printf '[path]\nread-data=__PATH__executable__/../../data\nwrite-data=%s/data\n[general]\nlocale=de\n' "$WORK" > "$WORK/config.ini"
rm -f "$WORK/data/factorio-current.log"
SCEN="${1:-paramtest}"   # paramshots = picture tour (copy the pictures to docs/screenshots afterwards)
LANG_CODE="${2:-de}"
sed -i "s/^locale=.*/locale=$LANG_CODE/" "$WORK/config.ini"
"$FACTORIO" -c "$WORK/config.ini" --mod-directory "$WORK/mods" --load-scenario "utl-paramtest/$SCEN" > "$WORK/run.log" 2>&1 || true
