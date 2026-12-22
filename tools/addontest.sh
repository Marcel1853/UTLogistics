#!/usr/bin/env bash
# Graphical test of the add-on interface (opens a Factorio window, Steam asks for permission!).
# Loads the scenario utl-addontest/${SCENARIO:-addontest} with the test add-on tools/addontest/utl-addontest_0.0.1:
# own roles, section in the station window, manager tab, shunter by job, delivery from
# the loading bay. Log ([ADDONTEST] lines) in $WORK/data/factorio-current.log.
#   tools/addontest.sh [de|en]          graphical (with Creative Mod, your own game and mod settings)
#   tools/addontest.sh --headless [s]   as a server without a window, s seconds (default 60), for checking first
#   SCENARIO=rangieren tools/addontest.sh …   shunting yard (default: addontest)
#   LOAD=1 tools/addontest.sh …   big load test map (UTLogistics/UTL-Lasttest) with the three test add-ons
#                                  from tools/addons (statistics, workshop, reserve & rush jobs)
set -euo pipefail
MOD_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FACTORIO="${FACTORIO:-/mnt/6459bc3a-dd91-42e5-8723-71427d99d0ba/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
WORK="${WORK:-$HOME/.cache/utl-addontest}"
mkdir -p "$WORK/mods" "$WORK/data"
ln -sfn "$MOD_DIR" "$WORK/mods/UTLogistics"
ln -sfn "$MOD_DIR/tools/addontest/utl-addontest_0.0.1" "$WORK/mods/utl-addontest_0.0.1"
# test add-ons for the load test map (with LOAD=1); otherwise remove old links
for addon in "$MOD_DIR"/tools/addons/utl-addon-*; do
  if [ -n "${LOAD:-}" ]; then ln -sfn "$addon" "$WORK/mods/$(basename "$addon")"; else rm -f "$WORK/mods/$(basename "$addon")"; fi
done
TARGET="utl-addontest/${SCENARIO:-addontest}"
[ -n "${LOAD:-}" ] && TARGET="UTLogistics/UTL-Lasttest"
# flib and the Creative Mod (creative tools for trying things out)
CREATIVE=("$MOD_DIR"/../creative-mod_*.zip); [ -n "${NO_CREATIVE:-}" ] && CREATIVE=()
for dep in "$MOD_DIR"/../flib_*.zip "${CREATIVE[@]}"; do
  [ -e "$dep" ] && ln -sfn "$(realpath "$dep")" "$WORK/mods/$(basename "$dep")"
done
# Take over your own settings: game (graphics, sound, keys …) from ~/.factorio/config/config.ini
# – only the paths point to the test folder – and the mod settings (e.g. signal style).
USER_CONFIG="$HOME/.factorio/config/config.ini"
if [ -f "$USER_CONFIG" ]; then
  sed -e "s|^read-data=.*|read-data=__PATH__executable__/../../data|" -e "s|^write-data=.*|write-data=$WORK/data|" \
    "$USER_CONFIG" > "$WORK/config.ini"
else
  printf '[path]\nread-data=__PATH__executable__/../../data\nwrite-data=%s/data\n[general]\nlocale=de\n' "$WORK" > "$WORK/config.ini"
fi
[ -f "$MOD_DIR/../mod-settings.dat" ] && cp "$MOD_DIR/../mod-settings.dat" "$WORK/mods/mod-settings.dat"
rm -f "$WORK/data/factorio-current.log"
if [ "${1:-}" = "--headless" ]; then
  cat > "$WORK/server.json" <<'JSON'
{ "name": "addontest", "description": "", "tags": [], "max_players": 2, "visibility": { "public": false, "lan": false },
  "username": "", "password": "", "token": "", "game_password": "", "require_user_verification": false,
  "auto_pause": false, "only_admins_can_pause_the_game": true, "autosave_interval": 0, "autosave_slots": 1 }
JSON
  timeout "${2:-60}" "$FACTORIO" -c "$WORK/config.ini" --mod-directory "$WORK/mods" \
    --start-server-load-scenario "$TARGET" --server-settings "$WORK/server.json" > "$WORK/run.log" 2>&1 || true
  grep -E "\[ADDONTEST\]|Error|error" "$WORK/data/factorio-current.log" | sed 's/^ *[0-9.]* //' | head -40
  exit 0
fi
# language only if given (otherwise the one from your own settings)
[ -n "${1:-}" ] && sed -i "s/^locale=.*/locale=$1/" "$WORK/config.ini"
"$FACTORIO" -c "$WORK/config.ini" --mod-directory "$WORK/mods" --load-scenario "$TARGET" > "$WORK/run.log" 2>&1 || true
