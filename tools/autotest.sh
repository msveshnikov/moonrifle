#!/bin/bash
# Plays the game with a bot. bash tools/autotest.sh            fast, headless, no pictures
#                            bash tools/autotest.sh shots      with pictures in renders/game (slow on a software renderer)
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
F='^(AUTOTEST|SCRIPT ERROR|ERROR|WARNING|   at:|          at:)'
if [ "$1" = shots ]; then
  X=""; [ "$(uname)" = Linux ] && [ -z "$DISPLAY" ] && X="xvfb-run -a -s '-screen 0 1280x720x24'"
  eval timeout "${LIMIT:-7000}" $X '"$GD"' --fixed-fps "${FPS:-15}" --path . --resolution "${RES:-1280x720}" --rendering-method "${RENDERER:-mobile}" -- --autotest --quality="${QUALITY:-2}" --lang="${GAMELANG:-ru}" 2>&1 | grep -E "$F"
else
  timeout -k 5 "${LIMIT:-1200}" "$GD" --headless --fixed-fps 60 --path . -- --autotest --lang=ru 2>&1 | grep -E "$F"
fi
