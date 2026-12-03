# Releasing

Found while building the release path into generated projects.

- **Godot takes the release key from the environment.**
  `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD` are read at
  export, so the key and its password never need to be in
  `export_presets.cfg` or the editor's settings. The generated Makefile maps
  three shorter names onto them. The path must be absolute.
- **The prebuilt template makes APKs only.** An app bundle for Google Play
  needs the Android build template installed in the project and a Gradle
  build. `--install-android-build-template` on the same command line as
  `--export-release` does the first without the editor, into
  `android/build`.
- **A bundle is a second preset.** Nothing on the command line overrides a
  preset's options, so the APK and the bundle each have one, alike but for
  `gradle_build/use_gradle_build` and `gradle_build/export_format=1`. Two
  copies drift, so a test compares them.
- **A variable given to `make` reaches every `make` under it.** `make ci`
  passed `BUNDLE=1` to the acceptance, which runs the generated project's
  Makefile, where `BUNDLE` was the file to write; the bundle was exported
  to a file called `1` and refused. Names that cross that boundary must not
  be names the generated Makefile uses.
- **`apksigner` does not read a bundle.** `keytool -printcert -jarfile`
  shows who signed one.
- **The iOS version is in the Xcode project, not the Info.plist.** Look for
  `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.pbxproj`.
- **Godot writes a privacy manifest** into the iOS export without being
  asked.
- **`aapt dump badging` can exit with an error on a good APK.** In a script
  run with `set -e`, take its output and ignore its status.
- **Android's version had no setting until one was added.** Without
  `version/name` and `version/code` in the preset, an export is 1.0.0 (1)
  whatever the iOS preset says.
- **A key for a check should be made for the check.** The acceptance run
  makes a keystore with `keytool`, signs with it, verifies the signer, and
  deletes it with the rest of its temporary directory.

## Selling things

Found while building the store module.

- **The game must not name the module, yet only the game knows what a
  purchase gives.** So the seam is in the foundation: the game defines
  offers and is called back when one is owed; a module supplies whatever
  can make good on them. With no module the offers are simply never
  available, and no screen needs an `if`.
- **A stand-in that gives things away must not reach a release build.** It
  is off unless the build is a debug one. Nothing then is on offer, which
  is the same as having no store, and is the safe way to be wrong.
- **Give at the callback, with what was promised bound in.** The amount to
  double is passed with the request, not read when the advert ends: by
  then the player may have been away again and the number changed.
- **Something bought once is not given at the callback.** It can arrive
  three ways: paid for now, remembered from last time, or found by Restore
  purchases. So the game does not give it when the payment ends; it asks
  what is owned whenever the offers change and makes itself agree. One path
  then covers all three, and a refund or a build with no store takes it
  away again by the same path.
- **Coins that were bought are not coins that were earned.** Counting them
  as takings would let a goal be bought.

## The icon

- Android shows an app's icon as two layers cut to a shape the launcher
  chooses. With only `icon.png`, the picture sits small inside a white
  circle. With `launcher_icons/adaptive_foreground_432x432` and
  `adaptive_background_432x432` set in the Android preset, it fills the
  shape. Only the middle 66 parts in 108 of the foreground are sure to be
  shown.
- Godot's export puts a single-colour layer in the app only when one is
  named (`adaptive_monochrome_432x432`). It is the foreground's outline in
  one colour; the launcher tints it.
- `simctl terminate` leaves the simulator on its home screen, so a
  screenshot taken then shows the icon as iOS draws it.
- A box round a model is a poor guide to how large it will be drawn. The
  icon is drawn once, the drawn pixels are measured (`Image.get_used_rect`),
  and the camera is moved and resized by that.
- In a `SceneTree` script's `_initialize`, nodes added under the root are
  not yet in the tree, so `look_at_from_position` and `global_basis` fail.
  Set the camera's `transform` directly.
- Apple refuses an icon with see-through pixels; save `icon.png` without an
  alpha channel.
