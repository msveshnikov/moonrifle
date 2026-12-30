#!/bin/bash
# Exports the game: bash tools/build.sh [windows] [android] [web]     (all three without arguments)
# bash tools/build.sh play: the AAB for Google Play (Gradle, upload key C:/My-progs/Android/keys/moonrifle-upload.jks); needs android/build, see README
# Android and web are built from a copy in build/stage with lighter textures, see tools/textures.py.
set -e
cd "$(dirname "$0")/.."; ROOT="$PWD"; GD="${GODOT:-$(command -v godot || echo "/c/My-progs/Godot/Godot_v4.8-stable_win64.exe")}"
# signed with the standard debug key; set these three to sign with another one
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$HOME/.android/debug.keystore}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"
mkdir -p build/stage; touch build/.gdignore
stage() {      # stage <profile>
  mkdir -p "build/stage/$1"
  if command -v rsync >/dev/null; then rsync -a --delete --exclude /.godot --exclude /build --exclude /.git --exclude /renders --exclude /concept --exclude /concept_art --exclude /blender --exclude "/Moonrifle*" ./ "build/stage/$1/"
  else      # Windows; robocopy says 0 to 7 when all is well
    local W; W="$(cygpath -w "$ROOT")"
    MSYS_NO_PATHCONV=1 robocopy "$W" "$W\\build\\stage\\$1" /MIR /NFL /NDL /NJH /NJS /NP /XF "Moonrifle*" /XD "$W\\.godot" "$W\\build" "$W\\.git" "$W\\renders" "$W\\concept" "$W\\concept_art" "$W\\blender" "$W\\build\\stage\\$1\\.godot" >/dev/null || [ $? -lt 8 ]
  fi
  "$(command -v python3 >/dev/null && python3 -c 1 2>/dev/null && echo python3 || echo python)" tools/textures.py "$1" "build/stage/$1"
  "$GD" --headless --path "build/stage/$1" --import >/dev/null 2>&1 || true
}
for t in ${@:-windows android web}; do
  case $t in
    windows) mkdir -p build/windows; "$GD" --headless --export-release "Windows Desktop" "$ROOT/build/windows/Moonrifle.exe" ;;
    android) stage android; mkdir -p build/android; "$GD" --headless --path build/stage/android --export-release "Android" "$ROOT/build/android/Moonrifle.apk" ;;
    play) stage android; mkdir -p build/play
      K="C:/My-progs/Android/keys/moonrifle-upload"; PW="$(sed -n 's/^store password: //p' "$K.txt" | tr -d '\r')"
      GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(cygpath -m "$K.jks" 2>/dev/null || echo "$K.jks")" GODOT_ANDROID_KEYSTORE_RELEASE_USER=moonrifle GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$PW" \
        "$GD" --headless --path build/stage/android --export-release "Android Play" "$ROOT/build/play/Moonrifle.aab" ;;
    web) stage web; mkdir -p build/web; "$GD" --headless --path build/stage/web --export-release "Web" "$ROOT/build/web/index.html" ;;
  esac
done
ls -la build/windows build/android build/web build/play 2>/dev/null | grep -E "Moonrifle|index"
