#!/usr/bin/env bash
# Big graphical test (opens a Factorio window, Steam asks for permission!).
# Usage: tools/testtools.sh SCENARIO [de|en]   SCENARIO: UTL-Beispiele or UTL-Schiffe (is in the
# tool mod, needs Cargo Ships)
# Own data folder with UTL, flib, Cargo Ships (only linked) and the tool mod
# tools/testtools/utl-testtools. Result: [TT] lines in the log, pictures in
# $WORK/data/script-output/utl-tt/, copied to docs/screenshots/testtools/<date>-<scenario>/. At the end exactly this Factorio is closed.
set -euo pipefail
SCENARIO="$1"; LANG_CODE="${2:-de}"
MOD_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FACTORIO="${FACTORIO:-/mnt/6459bc3a-dd91-42e5-8723-71427d99d0ba/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
WORK="${WORK:-$HOME/.cache/utl-testtools}"
mkdir -p "$WORK/mods" "$WORK/data"
ln -sfn "$MOD_DIR" "$WORK/mods/UTLogistics"
rm -rf "$WORK/mods/utl-testtools_0.0.1" && cp -r "$(dirname "$0")/testtools/utl-testtools_0.0.1" "$WORK/mods/"
for pattern in flib_ cargo-ships_ cargo-ships-graphics_ Robot256Lib_; do
  dep="$(ls "$MOD_DIR"/../${pattern}*.zip 2>/dev/null | sort -V | tail -1)"
  [ -n "$dep" ] && ln -sfn "$(realpath "$dep")" "$WORK/mods/$(basename "$dep")"
done
printf '[path]\nread-data=__PATH__executable__/../../data\nwrite-data=%s/data\n[general]\nlocale=%s\n' "$WORK" "$LANG_CODE" > "$WORK/config.ini"
rm -f "$WORK/data/factorio-current.log"
# never delete pictures (keep them for mod page and wiki): move old pictures away instead of clearing
if [ -d "$WORK/data/script-output/utl-tt" ]; then mv "$WORK/data/script-output/utl-tt" "$WORK/data/script-output/utl-tt-$(date +%Y%m%d-%H%M%S)"; fi
# Steam ends this start and starts the game again itself once permission is given
# UTL-Schiffe is in the tool mod (not in the published UTL), the others are in the mod itself
OWNER=UTLogistics
[ -d "$(dirname "$0")/testtools/utl-testtools_0.0.1/scenarios/$SCENARIO" ] && OWNER=utl-testtools
"$FACTORIO" -c "$WORK/config.ini" --mod-directory "$WORK/mods" --load-scenario "$OWNER/$SCENARIO" > "$WORK/run.log" 2>&1 || true
for _ in $(seq 1 120); do
  grep -q "TT\] fertig" "$WORK/data/factorio-current.log" 2>/dev/null && break
  sleep 10
done
sleep 5
grep -oE "\[TT\] .*" "$WORK/data/factorio-current.log" | grep -v " bild " || true
grep -A6 "Error while" "$WORK/data/factorio-current.log" | head -8 || true
PID=$(pgrep -f "x64_/factorio -c $WORK/config.ini" || pgrep -f "factorio -c $WORK/config.ini" || true)
[ -n "$PID" ] && kill -TERM $PID
# copy into the mod folder (docs/ is not pushed), a folder of its own per run
KEEP_DIR="$MOD_DIR/docs/screenshots/testtools/$(date +%Y-%m-%d_%H%M)-$SCENARIO"
mkdir -p "$KEEP_DIR" && cp -n "$WORK/data/script-output/utl-tt/"*.png "$KEEP_DIR/" 2>/dev/null || true
echo "Bilder: $KEEP_DIR"
