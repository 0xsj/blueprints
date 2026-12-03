#!/bin/sh
# Export a Godot project as a debug Android APK, install it on the emulator
# named by ANDROID_SERIAL, launch it and save a screenshot.
#
# It never chooses a device. ANDROID_SERIAL must name a running emulator kept
# only for automated tests, so an everyday preview emulator or a phone is
# never touched. The caller removes the installed package afterwards:
#
#   ANDROID_SERIAL=emulator-NNNN sh infra/testing/android_emulator_smoke.sh PROJECT_DIR
#
# Set KEEP_RUNNING=1 to leave the app open after the screenshot.
# Set SMOKE_LOCALE=es-ES to show this one app in that language; the
# emulator's own language is left alone, and unset puts the app back.
# Set SMOKE_TAPS="0.5,0.45 0.5,0.6" to tap those points, given as shares of
# the screen's width and height, after the first frame; a second picture,
# screenshot-after-taps.png, is taken two seconds after the last.
# Set SMOKE_ARGS="--text-size=largest --language=es" to start the game with
# those launch options, as a capture does on the desktop.
# Set SMOKE_SHOTS="fight=--show=debug_fight:40 setup=--show=debug_setup,--text-size=largest"
# to start the game again for each word, with --no-save and the options
# after the "=" (commas between them), and save a picture named for the
# word, SMOKE_SHOT_SECONDS (default 12) after starting. --show opens a
# debug build straight into a state; see contracts/behavior/app.md.
#
# Output goes to .cache/android-smoke/<project name>/ beside the infra directory.
set -eu

if [ "$#" -ne 1 ] || [ ! -f "$1/project.godot" ]; then
  echo "usage: $0 GODOT_PROJECT_DIR" >&2
  exit 2
fi
case "${ANDROID_SERIAL:-}" in
  emulator-[0-9]*) ;;
  *)
    echo "ANDROID_SERIAL must name a running test emulator (emulator-NNNN)." >&2
    echo "This script never picks a device itself and never uses a phone." >&2
    exit 2
    ;;
esac

root=$(cd "$(dirname "$0")/../.." && pwd)
project=$(cd "$1" && pwd)
name=$(basename "$project")
engine_version=$(cat "$root/.godot-version")
godot=${GODOT:-/Applications/Godot_${engine_version}.app/Contents/MacOS/Godot}
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
adb="$sdk/platform-tools/adb"
wait_seconds=${SMOKE_WAIT_SECONDS:-90}

package=$(sed -n 's/^package\/unique_name="\(.*\)"$/\1/p' "$project/export_presets.cfg" | head -1)
if [ -z "$package" ]; then
  echo "No package/unique_name in $project/export_presets.cfg" >&2
  exit 2
fi

out="$root/.cache/android-smoke/$name"
mkdir -p "$out"
apk="$out/app-debug.apk"
rm -f "$apk"

echo "== export ($("$godot" --version))"
"$godot" --headless --path "$project" --export-debug "Android" "$apk" \
  > "$out/export.log" 2>&1 || { tail -20 "$out/export.log"; exit 1; }
[ -s "$apk" ] || { echo "The export produced no APK" >&2; tail -20 "$out/export.log" >&2; exit 1; }

echo "== install $package on $ANDROID_SERIAL"
"$adb" -s "$ANDROID_SERIAL" install -r "$apk" > "$out/install.log" 2>&1 \
  || { tail -10 "$out/install.log"; exit 1; }

# The language is the app's alone (Android 13 and later), so nothing else on
# the emulator changes. It is set either way: a run without one must not
# inherit the last run's.
"$adb" -s "$ANDROID_SERIAL" shell cmd locale set-app-locales "$package" --user 0 \
  --locales "${SMOKE_LOCALE:-}" > "$out/locale.log" 2>&1 \
  || echo "could not set the app's language; see $out/locale.log" >&2

echo "== launch${SMOKE_LOCALE:+ in $SMOKE_LOCALE}"
# An idle emulator turns its screen off, which makes every screenshot black.
"$adb" -s "$ANDROID_SERIAL" shell input keyevent KEYCODE_WAKEUP || true
"$adb" -s "$ANDROID_SERIAL" shell wm dismiss-keyguard || true
"$adb" -s "$ANDROID_SERIAL" logcat -c || true
activity=$("$adb" -s "$ANDROID_SERIAL" shell cmd package resolve-activity --brief \
  -c android.intent.category.LAUNCHER "$package" | tr -d '\r' | tail -1)
case "$activity" in
  "$package"/*) ;;
  *) echo "No launcher activity found for $package" >&2; exit 1 ;;
esac
# An exported game takes nothing from the intent that starts it, so launch
# options are left in the file a debug build reads them from, inside the
# app's own storage. It is taken away again whatever happens next.
options_file=files/launch_options.txt
set_options() {
  "$adb" -s "$ANDROID_SERIAL" shell run-as "$package" rm -f "$options_file" || true
  [ -z "$1" ] || printf '%s\n' "$1" | tr ', ' '\n\n' \
    | "$adb" -s "$ANDROID_SERIAL" shell run-as "$package" sh -c "'mkdir -p files && cat > $options_file'"
}
trap 'set_options ""' EXIT
set_options "${SMOKE_ARGS:-}"
"$adb" -s "$ANDROID_SERIAL" shell am start -W -n "$activity" > "$out/launch.log" 2>&1 \
  || { tail -10 "$out/launch.log"; exit 1; }
if grep -q "^Error" "$out/launch.log"; then
  tail -10 "$out/launch.log" >&2
  exit 1
fi
# The first frame can take half a minute on a software-rendered emulator, and
# the screen is black until then. A black screenshot compresses to a few
# kilobytes, so poll until the image is clearly not blank.
waited=0
drawn=0
while [ "$waited" -lt "$wait_seconds" ]; do
  "$adb" -s "$ANDROID_SERIAL" shell sleep 5
  waited=$((waited + 5))
  if [ -z "$("$adb" -s "$ANDROID_SERIAL" shell pidof "$package" | tr -d '\r')" ]; then
    break
  fi
  "$adb" -s "$ANDROID_SERIAL" exec-out screencap -p > "$out/screenshot.png"
  if [ "$(wc -c < "$out/screenshot.png")" -gt 30000 ]; then
    drawn=1
    break
  fi
done

"$adb" -s "$ANDROID_SERIAL" logcat -d -s godot:V GodotEngine:V AndroidRuntime:E > "$out/app.log" 2>&1 || true
if [ -z "$("$adb" -s "$ANDROID_SERIAL" shell pidof "$package" | tr -d '\r')" ]; then
  echo "The app stopped within $waited s of launching." >&2
  tail -30 "$out/app.log" >&2 || true
  exit 1
fi
if [ "$drawn" -ne 1 ]; then
  echo "The app drew nothing within $wait_seconds s; the screen stayed blank." >&2
  exit 1
fi
echo "first frame within $waited s"
if [ -n "${SMOKE_TAPS:-}" ]; then
  # "Physical size: 2400x1080", or an override on a later line.
  screen=$("$adb" -s "$ANDROID_SERIAL" shell wm size | tr -d '\r' | tail -1 | sed 's/.*: //')
  wide=${screen%x*}
  high=${screen#*x}
  # The game is played sideways, so the longer side is the width.
  if [ "$high" -gt "$wide" ]; then
    swap=$wide; wide=$high; high=$swap
  fi
  for tap in $SMOKE_TAPS; do
    x=$(awk -v share="${tap%,*}" -v size="$wide" 'BEGIN { printf "%d", share * size }')
    y=$(awk -v share="${tap#*,}" -v size="$high" 'BEGIN { printf "%d", share * size }')
    "$adb" -s "$ANDROID_SERIAL" shell input tap "$x" "$y"
    "$adb" -s "$ANDROID_SERIAL" shell sleep 1
  done
  "$adb" -s "$ANDROID_SERIAL" shell sleep 2
  "$adb" -s "$ANDROID_SERIAL" exec-out screencap -p > "$out/screenshot-after-taps.png"
  echo "tapped: $out/screenshot-after-taps.png"
fi
for shot in ${SMOKE_SHOTS:-}; do
  label=${shot%%=*}
  "$adb" -s "$ANDROID_SERIAL" shell am force-stop "$package"
  set_options "--no-save,${shot#*=}"
  "$adb" -s "$ANDROID_SERIAL" shell am start -W -n "$activity" > "$out/launch-$label.log" 2>&1 \
    || { tail -10 "$out/launch-$label.log"; exit 1; }
  "$adb" -s "$ANDROID_SERIAL" shell sleep "${SMOKE_SHOT_SECONDS:-12}"
  if [ -z "$("$adb" -s "$ANDROID_SERIAL" shell pidof "$package" | tr -d '\r')" ]; then
    echo "The app stopped while showing $label." >&2
    exit 1
  fi
  "$adb" -s "$ANDROID_SERIAL" exec-out screencap -p > "$out/$label.png"
  echo "shot: $out/$label.png"
done
if [ "${KEEP_RUNNING:-0}" = "1" ]; then
  echo "left running: $package"
else
  "$adb" -s "$ANDROID_SERIAL" shell am force-stop "$package" || true
fi
echo "== ok: $out/screenshot.png"
