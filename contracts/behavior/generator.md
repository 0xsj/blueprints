# Generator

Status: implemented in `cli`. Checked by its unit tests under Node 24 and by
`infra/testing/generated_copy_acceptance.sh` on 2026-11-24.

The generator reads `blueprints.starters.json` and copies one blueprint, with
the addons it uses, into a new directory that no longer depends on this
repository.

## Registry

- An addon has an id, a layer, a path and the addons it requires. An addon
  whose layer is `module` is optional. A project has an id, a kind, a path,
  the addons it uses and, optionally, the modules it offers as `options`. A blueprint is a project
  of kind `blueprint` and also has a name and a summary.
- Ids are lowercase letters, digits and hyphens.
- Every addon and every blueprint has a contract at
  `contracts/behavior/<id>.md`.
- `check` reports every problem it finds, in one run, and exits 1 if there is
  any: unreadable entries, duplicate ids, paths that do not exist, required or
  used addons that are not registered, options that are not registered or are
  not modules, blueprints without a name, summary or contract.
- A directory without a registry, or with one that is not a JSON object, is
  refused outright.

## init

`init <name>` creates `<output>/<name>`.

Admission, before anything is written:

- The name is 1 to 50 lowercase letters, digits and single hyphens, starting
  with a letter and not ending with a hyphen.
- The app ID has at least two dot-separated parts of lowercase letters and
  digits, each starting with a letter. It is used as both the iOS bundle ID
  and the Android package, so hyphens and underscores are refused.
- The display name is 1 to 50 characters with no quotes, backslashes or line
  breaks.
- An Apple team ID is 10 capital letters and digits. Without one, the
  placeholder `REPLACE_TEAM_ID` is written and the project's README says so.
- The generated README says how to replace the synthesised sounds and
  music with files in `audio/`, and the generated Makefile has
  `make listen`, which writes them all as WAV files into `.cache/listen/`
  to be heard. Acceptance runs it in every copy and looks for the files.
- The generated README says that the smoke scripts can take more pictures
  than the menu's, with `SMOKE_SHOTS` and the `--show` launch option.
- The blueprint must be registered with kind `blueprint`. With no
  `--blueprint`, the only blueprint is used; with several, one must be named.
- Each module named with `--with` must be one the blueprint offers. Naming
  one twice is naming it once. `--with` may be repeated, or given several
  ids separated by commas.
- The source registry must have no problems.
- The output directory must exist, the project directory must not, and the
  destination must be outside the source repository.

What is written:

- The blueprint's files, except engine caches and its own README.
- A kit is an addon like any other here: it is copied when the blueprint
  lists it. Block topple, crate push, tower defence and circuit racer are
  generated with the `levels` kit.
- Each addon in the blueprint's closure (its addons, the modules asked for
  and everything they require) as a real directory under `addons/`, tests
  included. A module that was not asked for is not copied.
- The contract for the blueprint and for each copied addon, without the
  opening status paragraph, which describes the source repository.
- The engine version pin, Git attributes, lint settings, the iOS and Android
  smoke scripts, and a generated README, AGENTS file, Makefile, Git ignore
  file and `RELEASING.md`, a guide to shipping that project, which names its
  app ID and says what any module it was generated with collects.
- `TRANSLATING.md`, a guide to adding a language to that project, and a
  `make language CODE=fr` target that starts one.
- The display name in `project.godot`; the app ID, display name and team in
  `export_presets.cfg`. The Android app ID and display name must each be
  there twice, once for the preset that makes APKs and once for the one
  that makes the app bundle; every other such line exactly once. Otherwise
  generation fails.
- A `make export-android-bundle` target, which builds a signed app bundle
  for Google Play with the key given in the environment, installing
  Godot's Android build template into `android/build` the first time.
- `blueprints.json`: generator version, name, identity, blueprint, addons,
  the options asked for,
  engine, creation time, and the source revision, whether the source had
  uncommitted changes, the number of files written and a digest of them.

Guarantees:

- The result contains no symbolic links and no path of the source repository.
- Every relative Markdown link in the result resolves.
- The same source and options give the same file digest.
- The source repository is not modified.
- A symbolic link in the blueprint other than its registered addon links, a
  real directory among those links, a Git LFS pointer in place of a real file,
  or a missing identity line stops generation.
- If generation fails after the project directory was created, that directory
  is removed. An existing directory is never touched.

Exit codes: 0 for success, 1 for a problem with the source repository, 2 for a
problem with what was asked.

## Releasing a generated project

The generated Makefile carries the release path, so it travels with the
project.

- `make set-version VERSION=1.2.0 BUILD=7` writes the version players see
  and the build number to both platforms' export settings. A version that is
  not numbers and dots, or a build that is not a whole number above 0, is
  refused and nothing is written.
- `make export-android-release` writes an APK signed with the key named by
  `ANDROID_KEYSTORE`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. Without
  all three, or without a file at the keystore's path, it is refused. The
  key and its password are read from the environment and written nowhere.
- `make export-ios-release` writes an Xcode project to archive and upload
  from Xcode. It is refused while the Apple team is still the placeholder.

## Acceptance

`infra/testing/generated_copy_acceptance.sh` generates a blueprint into a
temporary directory outside the checkout and requires: no links, no mention of
the checkout path, passing tests, passing lint, and a debug Android APK that
contains the addons and no test code. It then walks the release path: the
version is set and bad versions refused; a release is refused without a key;
with a key made for the run and thrown away after, the APK is signed by that
key, carries the version, is not debuggable, and the key's password is
nowhere in the project; the iOS release is refused with the placeholder team
and, with a team, the Xcode project carries the version, the team and a
privacy manifest. With a disposable simulator or a
test-only emulator supplied, it also launches the copy there.

## Not provided

- Updating an existing project from a newer blueprint, and interactive
  prompts.
- Installing the command globally.
- Initialising Git in the new project.
- An icon drawn for the new game: the copy has the blueprint's, and
  `make icon` to draw another from its own models.
- Uploading to Google Play, signing or uploading for iOS, and store
  listings. `RELEASING.md` says how each is done by hand.
