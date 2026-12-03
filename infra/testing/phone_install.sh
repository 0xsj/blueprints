#!/bin/sh
# Put debug builds of the games on one Android phone, for a person to play.
#
#   sh infra/testing/phone_install.sh SERIAL [BLUEPRINT ...]
#   sh infra/testing/phone_install.sh --remove SERIAL [BLUEPRINT ...]
#
# SERIAL is the phone's, from `adb devices`. It is never chosen for you: with
# none given, or one that is not connected, nothing is done. With no
# blueprint named, every blueprint is installed. An emulator is refused
# unless it is one kept for automated tests (its AVD name begins with
# "Automation"), so an everyday preview emulator is never touched.
#
# The builds are debug builds under each blueprint's placeholder package,
# such as com.example.dungeonrun. Installing replaces an earlier copy and
# keeps its saved games; --remove uninstalls them, saved games and all, and
# removes nothing else.
#
# This is for a person holding the phone. Automated runs use the smoke
# scripts and a test emulator; they do not use this.
set -eu

remove=0
if [ "${1:-}" = "--remove" ]; then
  remove=1
  shift
fi
if [ "$#" -lt 1 ] || [ -z "$1" ]; then
  echo "usage: $0 [--remove] SERIAL [BLUEPRINT ...]" >&2
  echo "SERIAL is the phone's, from 'adb devices'. It is never chosen for you." >&2
  exit 2
fi
serial=$1
shift

root=$(cd "$(dirname "$0")/../.." && pwd)
engine_version=$(cat "$root/.godot-version")
godot=${GODOT:-/Applications/Godot_${engine_version}.app/Contents/MacOS/Godot}
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
adb="$sdk/platform-tools/adb"

state=$("$adb" devices | awk -v serial="$serial" '$1 == serial { print $2 }')
if [ "$state" != "device" ]; then
  echo "'$serial' is not a connected device that allows debugging (adb says: ${state:-not listed})." >&2
  echo "Connected now:" >&2
  "$adb" devices | sed 1d >&2
  exit 2
fi
case "$serial" in
  emulator-*)
    avd=$("$adb" -s "$serial" emu avd name 2>/dev/null | head -1 | tr -d '\r')
    case "$avd" in
      Automation-*|Automation_*) ;;
      *)
        echo "Refusing '$serial' (${avd:-an emulator}): only an emulator kept for tests," >&2
        echo "named Automation-..., is used. This script is meant for a phone." >&2
        exit 2
        ;;
    esac
    ;;
esac

if [ "$#" -eq 0 ]; then
  set -- $(cd "$root/blueprints" && ls -d */ | tr -d '/')
fi

out="$root/.cache/phone"
mkdir -p "$out"
for name in "$@"; do
  project="$root/blueprints/$name"
  if [ ! -f "$project/project.godot" ]; then
    echo "There is no blueprint called '$name'." >&2
    exit 2
  fi
  package=$(sed -n 's/^package\/unique_name="\(.*\)"$/\1/p' "$project/export_presets.cfg" | head -1)
  if [ -z "$package" ]; then
    echo "No package/unique_name in $project/export_presets.cfg" >&2
    exit 2
  fi
  if [ "$remove" -eq 1 ]; then
    if "$adb" -s "$serial" shell pm list packages "$package" | grep -q "package:$package$"; then
      "$adb" -s "$serial" uninstall "$package" > /dev/null
      echo "removed $name ($package)"
    else
      echo "$name was not installed"
    fi
    continue
  fi
  apk="$out/$name.apk"
  rm -f "$apk"
  echo "== $name: export"
  "$godot" --headless --path "$project" --export-debug "Android" "$apk" \
    > "$out/$name-export.log" 2>&1 || { tail -20 "$out/$name-export.log"; exit 1; }
  [ -s "$apk" ] || { echo "The export produced no APK; see $out/$name-export.log" >&2; exit 1; }
  echo "== $name: install $package on $serial"
  "$adb" -s "$serial" install -r "$apk" > "$out/$name-install.log" 2>&1 \
    || { tail -10 "$out/$name-install.log"; exit 1; }
done
if [ "$remove" -eq 0 ]; then
  echo "Installed: $*"
  echo "Open them from the phone. To take them off again:"
  echo "  make phone-remove SERIAL=$serial"
fi
