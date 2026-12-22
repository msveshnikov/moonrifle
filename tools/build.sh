#!/bin/bash
# Exports the game: bash tools/build.sh [windows] [android] [web]     (all three without arguments)
# Android and web are built from a copy in build/stage with lighter textures, see tools/textures.py.
set -e
cd "$(dirname "$0")/.."; ROOT="$PWD"; GD="${GODOT:-godot}"
# signed with the standard debug key; set these three to sign with another one
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$HOME/.android/debug.keystore}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"
mkdir -p build/stage; touch build/.gdignore
stage() {      # stage <profile>
  mkdir -p "build/stage/$1"
  rsync -a --delete --exclude /.godot --exclude /build --exclude /.git --exclude /renders --exclude /concept --exclude /concept_art --exclude /blender --exclude "/Moonrifle*" ./ "build/stage/$1/"
  python3 tools/textures.py "$1" "build/stage/$1"
  "$GD" --headless --path "build/stage/$1" --import >/dev/null 2>&1 || true
}
for t in ${@:-windows android web}; do
  case $t in
    windows) mkdir -p build/windows; "$GD" --headless --export-release "Windows Desktop" "$ROOT/build/windows/Moonrifle.exe" ;;
    android) stage android; mkdir -p build/android; "$GD" --headless --path build/stage/android --export-release "Android" "$ROOT/build/android/Moonrifle.apk" ;;
    web) stage web; mkdir -p build/web; "$GD" --headless --path build/stage/web --export-release "Web" "$ROOT/build/web/index.html" ;;
  esac
done
ls -la build/windows build/android build/web 2>/dev/null | grep -E "Moonrifle|index"
