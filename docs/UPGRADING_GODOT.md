# Moving to a new Godot version

This procedure has not been carried out yet: the repository has only ever
been on 4.7.2. Correct it the first time it is.

The version is pinned in two places, which must agree:

- `.godot-version`, which every Makefile reads, here and in generated
  projects;
- `engine.godot` in `blueprints.starters.json`, which the generator writes
  into each project's record.

## Steps

1. Install the new editor beside the old one, as
   `/Applications/Godot_<version>.app`, with its export templates. Keep the
   old one until this is finished.
2. Read the release notes for anything under rendering, GDScript, export and
   input. Note what applies before changing anything.
3. On a branch, change both pins.
4. `make link`, then `make import` for every project. An import is where a
   changed script rule shows first.
5. `make ci`. It lints, runs every test, plays every game's scene, generates
   every blueprint outside the checkout and walks each one's release path.
6. Look at what tests cannot see. Capture each game's menu and play screen
   and compare with the last ones; look hardest at lighting, shadows, haze,
   water and the typeface.
7. Run the generated copies on the iOS simulator and the Android emulator
   through the session runner. Check whether the new export template still
   ships its simulator library for Intel only; if it now includes Apple
   silicon, the iOS 18 requirement in [the notes](../notes/devices.md) can go.
8. Commit whatever the editor rewrote: `project.godot` versions, `.import`
   and `.uid` files.
9. Update the version and the date wherever a contract's status paragraph
   says what it was checked under, and [readiness](READINESS.md).

## If it goes wrong

Change both pins back. Nothing else in the repository records the version,
and the old editor is still installed.
