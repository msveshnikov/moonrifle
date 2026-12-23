#!/bin/bash
# Plays the game with a bot. bash tools/autotest.sh            Selena: fast, headless, no pictures
#                            bash tools/autotest.sh leo        Leo: the same for the sword
#                            bash tools/autotest.sh [leo] shots      with pictures in renders/game (slow on a software renderer)
set -o pipefail
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
F='^(AUTOTEST|SCRIPT ERROR|ERROR|WARNING|   at:|          at:)'
CHECK='{print} /SCRIPT ERROR/{e=1} /AUTOTEST PASSED/{p=1} END{if(e||!p){print "AUTOTEST NOT PASSED: a script error, or it did not get to the end"; exit 1}}'
U="$PWD/build/autotest"; mkdir -p "$U"; export XDG_DATA_HOME="$U"; command -v cygpath > /dev/null && export APPDATA="$(cygpath -w "$U")"      # not the saves of a player on this computer
HERO=""; if [ "$1" = leo ]; then HERO="--hero=leo"; shift; fi
[ -d .godot/imported ] || "$GD" --headless --path . --import > /dev/null 2>&1        # a fresh clone: without the import nothing loads
if [ "$1" = shots ]; then
  X=""; [ "$(uname)" = Linux ] && [ -z "$DISPLAY" ] && X="xvfb-run -a -s '-screen 0 1280x720x24'"
  eval timeout "${LIMIT:-7000}" $X '"$GD"' --fixed-fps "${FPS:-15}" --path . --resolution "${RES:-1280x720}" --rendering-method "${RENDERER:-mobile}" -- --autotest $HERO --quality="${QUALITY:-2}" --lang="${GAMELANG:-ru}" 2>&1 | grep -E "$F" | awk "$CHECK"
else
  if [ -n "$EXE" ]; then RUN=("$EXE" --headless); else RUN=("$GD" --headless --path .); fi      # EXE=build/windows/Moonrifle.exe: the packed game
  timeout -k 5 "${LIMIT:-1200}" "${RUN[@]}" --fixed-fps "${FPS:-60}" -- --autotest $HERO --lang=ru 2>&1 | grep -E "$F" | awk "$CHECK"
fi
