#!/bin/bash
# Pictures of chosen places in a window of their own: bash tools/shots.sh <name> "<level:x,y,z,yaw;…>" [flags of --tour]   -> renders/shots/<name>_NN_<level>.png
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
N="$1"; T="$2"; shift 2; mkdir -p renders/shots
timeout -k 5 "${LIMIT:-110}" "$GD" --path . --resolution "${RES:-1280x720}" --rendering-method "${RENDERER:-mobile}" -- --tour="$T" --out="renders/shots/$N" --lang="${GAMELANG:-ru}" "$@" 2>&1 | grep -aE "^(TOUR|SCRIPT ERROR|ERROR|   at:|SCENE)"
