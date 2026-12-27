#!/usr/bin/env bash
# Take the wiki pictures WITH graphics (opens a Factorio window, Steam asks for permission!).
# Usage: tools/screenshots.sh SCENARIO [de|en]
#   SCENARIO e.g. UTL-Beispiele; which pictures are taken is set per scenario in
#   tools/screenshots/utl-shots_0.0.1/control.lua.
# Copy of the mod and flib, the player's Factorio settings (only read), own data folder.
# The raw pictures end up in $WORK/data/script-output/wiki/, cropped JPGs (tools/wiki-crop.py) in
# docs/screenshots/<date>-wiki-<language>/. At the end exactly this Factorio (own config.ini) is closed.
set -uo pipefail
SCENARIO="$1"; LANG_CODE="${2:-de}"
MOD_DIR="$(cd "$(dirname "$0")/.." && pwd)"
HOME_DIR="$HOME/.factorio"
FACTORIO="${FACTORIO:-/mnt/6459bc3a-dd91-42e5-8723-71427d99d0ba/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
WORK="${WORK:-$HOME/.cache/utl-shots-$LANG_CODE}"
pgrep -f "reaper SteamLaunch AppId=427520" > /dev/null && { echo "Ein anderes Factorio läuft noch."; exit 1; }
mkdir -p "$WORK/mods" "$WORK/data"
rm -rf "$WORK/mods/UTLogistics" "$WORK/mods/utl-shots_0.0.1" "$WORK"/mods/creative-mod_*
mkdir "$WORK/mods/UTLogistics"
rsync -a --exclude docs --exclude .git --exclude dev --exclude tools --exclude dist "$MOD_DIR/" "$WORK/mods/UTLogistics/"
cp -r "$MOD_DIR/tools/screenshots/utl-shots_0.0.1" "$WORK/mods/"
for m in flib_; do  # no creative mod: its question window would be on the pictures
  zip=$(ls "$HOME_DIR"/mods/${m}*.zip 2>/dev/null | sort -V | tail -1)
  [ -n "$zip" ] && ln -sf "$(realpath "$zip")" "$WORK/mods/"
done
cp "$HOME_DIR/mods/mod-settings.dat" "$WORK/mods/"
jq 'del(."service-token")' "$HOME_DIR/player-data.json" > "$WORK/data/player-data.json"
sed "s#^write-data=.*#write-data=$WORK/data#; s#^read-data=.*#read-data=__PATH__executable__/../../data#; s#^; *locale=.*#locale=$LANG_CODE#; s#^locale=.*#locale=$LANG_CODE#" \
  "$HOME_DIR/config/config.ini" > "$WORK/config.ini"
grep -q "^locale=" "$WORK/config.ini" || sed -i "s#^\[general\]#[general]\nlocale=$LANG_CODE#" "$WORK/config.ini"
rm -rf "$WORK/data/factorio-current.log" "$WORK/data/script-output"
setsid nohup "$FACTORIO" -c "$WORK/config.ini" --mod-directory "$WORK/mods" --load-scenario "UTLogistics/$SCENARIO" \
  > "$WORK/run.log" 2>&1 < /dev/null &
echo "Gestartet – Steam fragt jetzt nach der Freigabe."
for _ in $(seq 1 120); do
  grep -qE "SHOTS\] (fertig|Fehler: kein Plan)" "$WORK/data/factorio-current.log" 2>/dev/null && break
  grep -qE "Error while|non-recoverable" "$WORK/data/factorio-current.log" 2>/dev/null && break
  sleep 10
done
grep -E "SHOTS\]|Error" "$WORK/data/factorio-current.log" || true
for p in $(pgrep -f "x64_/factorio -c $WORK/config.ini"); do
  [ "$(basename "$(readlink "/proc/$p/exe")")" = factorio ] && kill -TERM "$p"
done
KEEP="$MOD_DIR/docs/screenshots/$(date +%F)-wiki-$LANG_CODE"
python3 "$MOD_DIR/tools/wiki-crop.py" "$WORK/data/script-output/wiki" "$KEEP" || echo "Keine Bilder entstanden."
