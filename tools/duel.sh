#!/bin/bash
# One move of Leo before one beast, frame by frame.  bash tools/duel.sh wolf combo [columns] [first] [last]   -> renders/duel/wolf_combo.jpg
# FPS=30 EVERY=1 SIDE=60 (camera turned by degrees) RENDERER=mobile RES=640x360 CROP=0.5 (the middle part) MORE=--bright
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
timeout -k 5 "${LIMIT:-300}" "$GD" --fixed-fps "${FPS:-30}" --path . --resolution "${RES:-640x360}" --rendering-method "${RENDERER:-mobile}" -- --tour --hero=leo --duel="$1:$2" --side="${SIDE:-0}" --every="${EVERY:-1}" ${MORE:-} 2>&1 | grep -aE "DUEL|ERROR|   at:"
python tools/sheet.py "renders/duel/$1_$2" "renders/duel/$1_$2.jpg" "${3:-6}" "${4:-0}" "${5:-999}"
