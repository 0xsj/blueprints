# Simulators and emulators

## The iOS simulator needs iOS 18

Godot's official 4.7.2 export template ships its simulator library for Intel
only. A simulator app is therefore built for x86_64 and runs under Rosetta,
which needs a runtime that still runs Intel apps. iOS 18.5 does; the default
iPhone 17 Pro on iOS 26.2 refused the app as incompatible.

So the smoke runs name both: `--device-type …iPhone-16 --runtime …iOS-18-5`.

Consequences worth remembering:

- The first frame takes 25 to 75 seconds, so the wait is set to 75.
- The engine falls back to OpenGL ES 3. A simulator run says the game builds,
  installs and starts. It says nothing about the Mobile renderer, shadows or
  speed on an iPhone.
- A landscape game's screenshot comes out sideways: the picture is of the
  device, which is upright.

## The Android emulator needs the host's Vulkan

Started plainly, the emulator drew a few frames a second. Started with
`ANDROID_EMU_VK_ICD=moltenvk` and `-gpu host` it ran at 60. Shadows were still
missing there.

`-no-snapshot` does not wipe the emulator's data: apps and their saves are
still there after a restart.

## Keeping other people's devices out of it

Every script that touches a device refuses to choose one. The Android script
takes only `emulator-NNNN` serials, so a phone can never be picked by
accident; the iOS one needs the ID of a simulator made for the run. The
session runner in the sibling repository makes and deletes that simulator and
holds one lock for the whole machine. When the lock is busy the right move is
to do something else and come back, not to go round it.
