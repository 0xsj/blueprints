#!/bin/sh
# Generate a project from a blueprint into a temporary directory outside this
# checkout and prove the copy stands on its own: no links, no reference to
# this repository, passing tests and lint, and a debug Android export that
# contains the addons.
#
#   sh infra/testing/generated_copy_acceptance.sh [BLUEPRINT_ID]
#
# Set WITH to optional modules, separated by commas, to generate with them.
# Set WITH_BUNDLE=1 to also build the app bundle for Google Play, which needs
# Java 17 and takes over a gigabyte while it runs.
#
# With IOS_TEST_UDID set to a disposable simulator, or ANDROID_SERIAL set to a
# test-only emulator, it also launches and screenshots the copy there. The
# Android package it installs is com.example.blueprintsacceptance. Set KEEP=1 to keep the generated project
# after a pass; it is always kept after a failure.
set -eu

blueprint=${1:-placement-builder}
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/blueprints-acceptance.XXXXXX")
name="accept-$blueprint"
copy="$work/$name"

fail() {
  echo "FAIL: $1" >&2
  echo "The generated project was kept at $copy" >&2
  exit 1
}

case "$work/" in
  "$root"/*) fail "the temporary directory is inside the checkout" ;;
esac

with=${WITH:-}
echo "== generate $blueprint into $work${with:+ with $with}"
"$root/bin/blueprints" init "$name" --blueprint "$blueprint" --output "$work" \
  --app-id com.example.blueprintsacceptance ${with:+--with "$with"}

for module in $(echo "$with" | tr ',' ' '); do
  [ -d "$copy/addons/$module" ] || fail "the copy has no addons/$module"
done

echo "== independence"
links=$(find "$copy" -type l | head -5)
[ -z "$links" ] || fail "the copy contains symbolic links: $links"
if grep -rIl -- "$root" "$copy" >/dev/null 2>&1; then
  fail "a file in the copy mentions the source checkout: $(grep -rIl -- "$root" "$copy" | head -3)"
fi

echo "== tests"
make -C "$copy" test > "$work/test.log" 2>&1 || { tail -30 "$work/test.log"; fail "make test"; }
tail -1 "$work/test.log"

echo "== balance"
make -C "$copy" balance RUNS=2 > "$work/balance.log" 2>&1 || { tail -30 "$work/balance.log"; fail "make balance"; }
grep -q "^| Measure | Runs |" "$work/balance.log" || { tail -30 "$work/balance.log"; fail "make balance printed no table"; }
grep -m1 "^## " "$work/balance.log"

echo "== start a translation"
make -C "$copy" language CODE=fr > "$work/language.log" 2>&1 || { tail -20 "$work/language.log"; fail "make language"; }
[ -f "$copy/locale/fr.po" ] || fail "make language wrote no locale/fr.po"
[ "$(grep -c '^msgid ' "$copy/locale/fr.po")" = "$(grep -c '^msgid ' "$copy/locale/es.po")" ] \
  || fail "the new language has not the messages of the old"
grep -q '^msgstr "[^"]' "$copy/locale/fr.po" && fail "the new language starts with translations in it"
[ -f "$copy/TRANSLATING.md" ] || fail "the copy has no TRANSLATING.md"
# Left in place it would be a third, untranslated language in every later step.
find "$copy/locale" "$copy/addons" -name fr.po -type f -delete
grep -c "^wrote" "$work/language.log" | sed 's/$/ files started, then removed/'

echo "== write the sounds to listen to"
make -C "$copy" listen > "$work/listen.log" 2>&1 || { tail -20 "$work/listen.log"; fail "make listen"; }
for heard in tap.wav finish.wav music_calm.wav; do
  [ -s "$copy/.cache/listen/$heard" ] || fail "make listen wrote no $heard"
done
grep -c "^wrote" "$work/listen.log" | sed 's/$/ sounds and tunes written/'

echo "== lint"
make -C "$copy" lint > "$work/lint.log" 2>&1 || { tail -30 "$work/lint.log"; fail "make lint"; }
tail -1 "$work/lint.log"

echo "== android debug export"
make -C "$copy" export-android > "$work/android.log" 2>&1 || { tail -30 "$work/android.log"; fail "make export-android"; }
apk="$copy/.cache/export/android/$name-debug.apk"
[ -s "$apk" ] || fail "no APK at $apk"
contents=$(unzip -l "$apk")
for needed in assets/addons/kernel/ assets/project.binary; do
  echo "$contents" | grep -q "$needed" || fail "the APK has no $needed"
done
if echo "$contents" | grep -qE "assets/(addons/testing|tests|tools)/"; then
  fail "the APK contains test code"
fi
# The launcher's icon is the game's own layers, not one picture in a frame.
for needed in res/mipmap-anydpi-v26/icon.xml icon_foreground icon_background icon_monochrome; do
  echo "$contents" | grep -q "$needed" || fail "the APK has no $needed for its icon"
done
# A game that is translated must carry its translations, and the addons'.
for translation in "$copy"/locale/*.po; do
  [ -e "$translation" ] || continue
  code=$(basename "$translation")
  echo "$contents" | grep -q "assets/locale/$code" || fail "the APK has no locale/$code"
  echo "$contents" | grep -q "assets/addons/shell/locale/$code" || fail "the APK has no shell translation $code"
  echo "language in apk: ${code%.po}"
done
echo "apk ok: $(du -h "$apk" | cut -f1)"

echo "== version"
make -C "$copy" set-version VERSION=1.2.3 BUILD=7 > "$work/version.log" 2>&1 || { cat "$work/version.log"; fail "make set-version"; }
for line in 'version/name="1.2.3"' 'version/code=7' 'application/short_version="1.2.3"' 'application/version="7"'; do
  grep -qxF "$line" "$copy/export_presets.cfg" || fail "set-version did not write $line"
done
if make -C "$copy" set-version VERSION=1.2.x BUILD=7 > /dev/null 2>&1; then
  fail "set-version took a version that is not numbers and dots"
fi
if make -C "$copy" set-version VERSION=1.2.3 BUILD=0 > /dev/null 2>&1; then
  fail "set-version took a build number of 0"
fi

echo "== android release export"
if env -u ANDROID_KEYSTORE make -C "$copy" export-android-release > /dev/null 2>&1; then
  fail "a release was exported with no key given"
fi
build_tools=$(ls -d "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"/build-tools/* 2>/dev/null | tail -1)
if command -v keytool > /dev/null 2>&1 && [ -x "$build_tools/apksigner" ]; then
  # A key made for this run and thrown away with it.
  keytool -genkeypair -keystore "$work/throwaway.keystore" -alias acceptance -keyalg RSA \
    -keysize 2048 -validity 2 -storepass acceptance1 -keypass acceptance1 \
    -dname "CN=Blueprints Acceptance Throwaway" > /dev/null 2>&1 || fail "keytool could not make a key"
  ANDROID_KEYSTORE="$work/throwaway.keystore" ANDROID_KEY_ALIAS=acceptance ANDROID_KEY_PASSWORD=acceptance1 \
    make -C "$copy" export-android-release > "$work/release.log" 2>&1 || { tail -30 "$work/release.log"; fail "make export-android-release"; }
  release="$copy/.cache/export/android/$name-release.apk"
  [ -s "$release" ] || fail "no release APK at $release"
  "$build_tools/apksigner" verify --print-certs "$release" 2>/dev/null \
    | grep -q "CN=Blueprints Acceptance Throwaway" || fail "the release APK is not signed with the key given"
  badging=$("$build_tools/aapt" dump badging "$release" 2>/dev/null || true)
  echo "$badging" | grep -q "versionCode='7' versionName='1.2.3'" || fail "the release APK does not carry version 1.2.3 (7)"
  if echo "$badging" | grep -q "application-debuggable"; then
    fail "the release APK is debuggable"
  fi
  if grep -rIl -- "acceptance1" "$copy" --exclude-dir=.cache > /dev/null 2>&1; then
    fail "the key's password was written into the project"
  fi
  echo "release apk ok: signed, version 1.2.3 (7), not debuggable"

  # The app bundle is a Gradle build of over a gigabyte, so it is made only
  # when asked for: `make ci` asks once, for the copy with every module.
  if [ "${WITH_BUNDLE:-0}" = "1" ]; then
    echo "== android app bundle"
    if env -u ANDROID_KEYSTORE make -C "$copy" export-android-bundle > /dev/null 2>&1; then
      fail "a bundle was exported with no key given"
    fi
    ANDROID_KEYSTORE="$work/throwaway.keystore" ANDROID_KEY_ALIAS=acceptance ANDROID_KEY_PASSWORD=acceptance1 \
      make -C "$copy" export-android-bundle > "$work/bundle.log" 2>&1 || { tail -30 "$work/bundle.log"; fail "make export-android-bundle"; }
    bundle="$copy/.cache/export/android/$name-release.aab"
    [ -s "$bundle" ] || fail "no app bundle at $bundle"
    keytool -printcert -jarfile "$bundle" 2>/dev/null \
      | grep -q "CN=Blueprints Acceptance Throwaway" || fail "the app bundle is not signed with the key given"
    inside=$(unzip -l "$bundle")
    for needed in base/manifest/AndroidManifest.xml BundleConfig.pb assets/addons/kernel/ lib/arm64-v8a/libgodot_android.so; do
      echo "$inside" | grep -q "$needed" || fail "the app bundle has no $needed"
    done
    if echo "$inside" | grep -qE "assets/(addons/testing|tests|tools)/"; then
      fail "the app bundle contains test code"
    fi
    if grep -rIl -- "acceptance1" "$copy" --exclude-dir=.cache > /dev/null 2>&1; then
      fail "the key's password was written into the project by the bundle build"
    fi
    grep -qx "android/build/" "$copy/.gitignore" || fail ".gitignore does not leave out android/build"
    rm -rf "$copy/android/build"
    echo "app bundle ok: signed, $(du -h "$bundle" | cut -f1)"
  fi
else
  echo "release apk: skipped (keytool or apksigner not found)"
fi

echo "== ios release project"
if make -C "$copy" export-ios-release > /dev/null 2>&1; then
  fail "an iOS release was exported with the placeholder team"
fi
perl -pi -e 's{^application/app_store_team_id=".*"$}{application/app_store_team_id="ACCEPT1234"}' "$copy/export_presets.cfg"
make -C "$copy" export-ios-release > "$work/ios-release.log" 2>&1 || { tail -30 "$work/ios-release.log"; fail "make export-ios-release"; }
ios="$copy/.cache/export/ios"
[ -d "$ios/$name.xcodeproj" ] || fail "no Xcode project in $ios"
[ -f "$ios/PrivacyInfo.xcprivacy" ] || fail "the iOS export has no privacy manifest"
project="$ios/$name.xcodeproj/project.pbxproj"
grep -q "MARKETING_VERSION = 1.2.3;" "$project" || fail "the iOS project does not carry version 1.2.3"
grep -q "CURRENT_PROJECT_VERSION = 7;" "$project" || fail "the iOS project does not carry build 7"
grep -q "ACCEPT1234" "$project" || fail "the iOS project does not carry the team"
perl -pi -e 's{^application/app_store_team_id=".*"$}{application/app_store_team_id="REPLACE_TEAM_ID"}' "$copy/export_presets.cfg"
echo "ios project ok: version 1.2.3 (7), team set, privacy manifest present"

# A second import must leave the tree as the first one did: nothing in the
# copy may depend on state the checks themselves created.
if [ -n "$(find "$copy" -type l | head -1)" ]; then
  fail "running the checks created symbolic links"
fi

if [ -n "${IOS_TEST_UDID:-}" ]; then
  echo "== ios simulator"
  sh "$copy/infra/testing/ios_simulator_smoke.sh" "$copy" || fail "ios simulator smoke"
  cp "$copy/.cache/ios-smoke/$name/screenshot.png" "$root/.cache/acceptance-$blueprint-ios.png" 2>/dev/null || true
else
  echo "== ios simulator: skipped (IOS_TEST_UDID is not set)"
fi

if [ -n "${ANDROID_SERIAL:-}" ]; then
  echo "== android emulator"
  sh "$copy/infra/testing/android_emulator_smoke.sh" "$copy" || fail "android emulator smoke"
  cp "$copy/.cache/android-smoke/$name/screenshot.png" "$root/.cache/acceptance-$blueprint-android.png" 2>/dev/null || true
else
  echo "== android emulator: skipped (ANDROID_SERIAL is not set)"
fi

echo "PASS: $blueprint generated copy${with:+ with $with}"
if [ "${KEEP:-0}" = "1" ]; then
  echo "kept at $copy"
else
  rm -rf "$work"
fi
