# Infra

Planned:

- `export/`: iOS and Android export presets and signing notes.
- `testing/`: device and simulator test drivers that follow the shared rules
  in the parent `AGENTS.md`.

Built so far:

- `testing/ios_simulator_smoke.sh` exports a project for iOS, builds it for
  the simulator, launches it and saves a screenshot. It needs `IOS_TEST_UDID`;
  on this machine, run it inside the shared session runner, which owns the
  simulator:

  ```sh
  python3 ../herelater/scripts/mobile-session.py ios -- \
    sh infra/testing/ios_simulator_smoke.sh blueprints/placement-builder
  ```

  `SMOKE_ARGS="--text-size=largest --no-save"` starts the game with those
  launch options. What the app prints is kept in `app.log`; it is read
  through `simctl`, because the simulator may not write into a checkout
  kept under Desktop or Documents.

- `testing/android_emulator_smoke.sh` exports a debug APK, installs it on the
  emulator named by `ANDROID_SERIAL`, launches it and saves a screenshot. On
  this machine the test emulator is the AVD `Automation_Blueprints`; start it
  with the script below, then run through the session runner, which checks
  the AVD name and removes the package afterwards:

  ```sh
  sh infra/testing/start_android_emulator.sh &
  python3 ../herelater/scripts/mobile-session.py android --serial emulator-5580 \
    --package com.example.placementbuilder -- \
    sh infra/testing/android_emulator_smoke.sh blueprints/placement-builder
  ```

- `testing/phone_install.sh` puts debug builds of the games on one Android
  phone, named by its serial, for a person to play; `make phone SERIAL=...`
  runs it. It is not for automated runs. See
  [the phone pass](../docs/PHONE_PASS.md).

- `testing/start_android_emulator.sh` starts a test-only emulator with
  hardware Vulkan. Without it the macOS emulator draws Vulkan on the
  processor, and the game takes 20 to 45 seconds to appear and runs at about
  24 frames a second; with it, about 5 seconds and 60.

- `testing/generated_copy_acceptance.sh` generates a blueprint outside the
  checkout and checks the copy; `make acceptance` runs it.

Export presets currently live in each blueprint's `export_presets.cfg`.
