#!/bin/sh
# Export a Godot project for iOS, build it for the simulator, launch it on the
# simulator owned by the current mobile session and save a screenshot.
#
# It never chooses a simulator. IOS_TEST_UDID must name a disposable simulator
# created for this run, so an everyday preview device is never touched:
#
#   IOS_TEST_UDID=<udid> sh infra/testing/ios_simulator_smoke.sh PROJECT_DIR
#
# Through the shared session runner, which creates and deletes the simulator:
#
#   python3 ../herelater/scripts/mobile-session.py \
#     --device-type com.apple.CoreSimulator.SimDeviceType.iPhone-16 \
#     --runtime com.apple.CoreSimulator.SimRuntime.iOS-18-5 \
#     ios -- sh infra/testing/ios_simulator_smoke.sh PROJECT_DIR
#
# Set SMOKE_LOCALE=es-ES to show the app in that language. This sets the
# language of the whole simulator, which is why it must be a disposable one.
#
# Set SMOKE_ARGS="--text-size=largest --language=es" to start the game with
# those launch options, as a capture does on the desktop.
# Set SMOKE_SHOTS="fight=--show=debug_fight:40 setup=--show=debug_setup,--text-size=largest"
# to start the game again for each word, with --no-save and the options
# after the "=" (commas between them), and save a picture named for the
# word, SMOKE_SHOT_SECONDS (default 60: a slow start otherwise shows the menu) after starting. --show opens a
# debug build straight into a state; see contracts/behavior/app.md.
#
# Output goes to .cache/ios-smoke/<project name>/ beside the infra directory:
# screenshot.png of the app, and home.png of the home screen after it, where
# its icon can be seen.
set -eu

if [ "$#" -ne 1 ] || [ ! -f "$1/project.godot" ]; then
  echo "usage: $0 GODOT_PROJECT_DIR" >&2
  exit 2
fi
if [ -z "${IOS_TEST_UDID:-}" ]; then
  echo "IOS_TEST_UDID is not set. Create a disposable simulator for this run" >&2
  echo "and pass its UDID; this script never picks a simulator itself." >&2
  exit 2
fi

root=$(cd "$(dirname "$0")/../.." && pwd)
project=$(cd "$1" && pwd)
name=$(basename "$project")
engine_version=$(cat "$root/.godot-version")
godot=${GODOT:-/Applications/Godot_${engine_version}.app/Contents/MacOS/Godot}
# The Intel build under Rosetta takes up to a minute to draw its first frame.
wait_seconds=${SMOKE_WAIT_SECONDS:-60}
# Godot's official export templates ship the simulator library for Intel
# only, so the app is built for x86_64 and runs under Rosetta. That needs a
# simulator runtime that still runs Intel apps (iOS 18 does). Set
# IOS_SIM_ARCH=arm64 when using templates built with an arm64 simulator slice.
sim_arch=${IOS_SIM_ARCH:-x86_64}

bundle_id=$(sed -n 's/^application\/bundle_identifier="\(.*\)"$/\1/p' "$project/export_presets.cfg" | head -1)
if [ -z "$bundle_id" ]; then
  echo "No application/bundle_identifier in $project/export_presets.cfg" >&2
  exit 2
fi

out="$root/.cache/ios-smoke/$name"
rm -rf "$out/export"
mkdir -p "$out/export"

echo "== export ($("$godot" --version))"
"$godot" --headless --path "$project" --export-debug "iOS" "$out/export/app.xcodeproj" \
  > "$out/export.log" 2>&1 || { tail -20 "$out/export.log"; exit 1; }

echo "== build for simulator $IOS_TEST_UDID"
xcodebuild -project "$out/export/app.xcodeproj" -scheme app -configuration Debug \
  -sdk iphonesimulator -destination "id=$IOS_TEST_UDID" \
  -derivedDataPath "$out/DerivedData" CODE_SIGNING_ALLOWED=NO \
  ARCHS="$sim_arch" ONLY_ACTIVE_ARCH=NO build \
  > "$out/build.log" 2>&1 || { tail -30 "$out/build.log"; exit 1; }

app=$(find "$out/DerivedData/Build/Products" -maxdepth 2 -name '*.app' | head -1)
if [ -z "$app" ]; then
  echo "The build produced no .app" >&2
  exit 1
fi

if [ -n "${SMOKE_LOCALE:-}" ]; then
  echo "== simulator language: $SMOKE_LOCALE"
  language=${SMOKE_LOCALE%%-*}
  region=$(printf '%s' "$SMOKE_LOCALE" | tr '-' '_')
  xcrun simctl spawn "$IOS_TEST_UDID" defaults write "Apple Global Domain" AppleLanguages -array "$language"
  xcrun simctl spawn "$IOS_TEST_UDID" defaults write "Apple Global Domain" AppleLocale -string "$region"
  # A running simulator goes on telling apps the language it started with.
  xcrun simctl shutdown "$IOS_TEST_UDID"
  xcrun simctl boot "$IOS_TEST_UDID"
  xcrun simctl bootstatus "$IOS_TEST_UDID" -b > /dev/null
  echo "simulator says: $(xcrun simctl spawn "$IOS_TEST_UDID" defaults read "Apple Global Domain" AppleLanguages | tr -d '\n ')"
fi

echo "== install and launch $bundle_id"
xcrun simctl install "$IOS_TEST_UDID" "$app"
# What the app prints comes back through simctl, which stays attached until
# the app stops, and is written here by this script. Asking the simulator
# to write the log itself (--stdout) fails where macOS guards the folder
# this checkout is in, as it does Desktop and Documents: the launch is then
# refused with "Operation not permitted".
# SMOKE_ARGS is split into words on purpose: each is one argument.
# shellcheck disable=SC2086
xcrun simctl launch --console-pty "$IOS_TEST_UDID" "$bundle_id" \
  ${SMOKE_ARGS:+-- $SMOKE_ARGS} > "$out/app.log" 2>&1 &
sleep "$wait_seconds"

if ! xcrun simctl spawn "$IOS_TEST_UDID" launchctl list | grep -q "$bundle_id"; then
  echo "The app is no longer running after $wait_seconds s." >&2
  tail -30 "$out/app.log" >&2 || true
  exit 1
fi
xcrun simctl io "$IOS_TEST_UDID" screenshot "$out/screenshot.png"
xcrun simctl terminate "$IOS_TEST_UDID" "$bundle_id" || true
for shot in ${SMOKE_SHOTS:-}; do
  label=${shot%%=*}
  # Split at the commas on purpose: each option is one argument.
  # shellcheck disable=SC2046
  xcrun simctl launch --console-pty "$IOS_TEST_UDID" "$bundle_id" \
    -- --no-save $(printf '%s' "${shot#*=}" | tr ',' ' ') > "$out/app-$label.log" 2>&1 &
  sleep "${SMOKE_SHOT_SECONDS:-60}"
  if ! xcrun simctl spawn "$IOS_TEST_UDID" launchctl list | grep -q "$bundle_id"; then
    echo "The app stopped while showing $label." >&2
    tail -30 "$out/app-$label.log" >&2 || true
    exit 1
  fi
  xcrun simctl io "$IOS_TEST_UDID" screenshot "$out/$label.png" > /dev/null 2>&1
  echo "shot: $out/$label.png"
  xcrun simctl terminate "$IOS_TEST_UDID" "$bundle_id" || true
  sleep 2
done
# With the app closed the simulator shows its home screen, and the icon on it.
sleep 3
xcrun simctl io "$IOS_TEST_UDID" screenshot "$out/home.png" > /dev/null 2>&1 \
  && echo "home screen: $out/home.png"
echo "== ok: $out/screenshot.png"
