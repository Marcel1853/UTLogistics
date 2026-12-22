#!/usr/bin/env bash
# Take wiki pictures WITH graphics (opens a Factorio window, Steam asks for permission!).
# Usage: tools/screenshots.sh SCENARIO [de|en] [MOD_FOLDER]
#   SCENARIO e.g. UTL-Beispiele; MOD_FOLDER default: this mod (for older versions give a
#   git worktree, e.g. of main).
# Own data folder, nothing is deleted except its own log. The pictures end up in
# $WORK/data/script-output/utl/ and as a copy in docs/screenshots/<date>-<scenario>-<language>/. At the end exactly this Factorio (own config.ini) is closed.
set -euo pipefail
SCENARIO="$1"; LANG_CODE="${2:-de}"
MOD_DIR="$(cd "${3:-$(dirname "$0")/..}" && pwd)"
FACTORIO="${FACTORIO:-/mnt/6459bc3a-dd91-42e5-8723-71427d99d0ba/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
WORK="${WORK:-$HOME/.cache/utl-shots-$LANG_CODE}"
mkdir -p "$WORK/mods" "$WORK/data"
ln -sfn "$MOD_DIR" "$WORK/mods/UTLogistics"
rm -rf "$WORK/mods/utl-shots_0.0.1" && cp -r "$(dirname "$0")/screenshots/utl-shots_0.0.1" "$WORK/mods/"
for dep in "$MOD_DIR"/../flib_*.zip; do [ -e "$dep" ] && ln -sfn "$(realpath "$dep")" "$WORK/mods/$(basename "$dep")"; done
printf '[path]\nread-data=__PATH__executable__/../../data\nwrite-data=%s/data\n[general]\nlocale=%s\n' "$WORK" "$LANG_CODE" > "$WORK/config.ini"
rm -f "$WORK/data/factorio-current.log"
# Steam ends this start and starts the game again itself once permission is given
"$FACTORIO" -c "$WORK/config.ini" --mod-directory "$WORK/mods" --load-scenario "UTLogistics/$SCENARIO" > "$WORK/run.log" 2>&1 || true
for _ in $(seq 1 90); do
  grep -q "SHOTS\] fertig" "$WORK/data/factorio-current.log" 2>/dev/null && break
  sleep 10
done
grep -E "SHOTS\] (utl-|nauvis|fertig|Fehler)" "$WORK/data/factorio-current.log" || true
PID=$(pgrep -f "x64_/factorio -c $WORK/config.ini" || true)
[ -n "$PID" ] && kill -TERM $PID
# always copy the pictures to docs/screenshots/ too (they do not get lost there)
KEEP="$MOD_DIR/docs/screenshots/$(date +%F)-$SCENARIO-$LANG_CODE"
if ls "$WORK/data/script-output/utl/"*.png > /dev/null 2>&1; then
  mkdir -p "$KEEP" && cp "$WORK/data/script-output/utl/"*.png "$KEEP/"
  echo "Bilder: $KEEP/"
else
  echo "Keine Bilder entstanden ($WORK/data/script-output/utl/)"
fi
