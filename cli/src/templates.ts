export interface TemplateValues {
  name: string;
  displayName: string;
  appId: string;
  teamIsPlaceholder: boolean;
  blueprintId: string;
  blueprintName: string;
  blueprintSummary: string;
  addons: string[];
  /** Optional modules included when the project was generated. */
  options: string[];
  godot: string;
  generatorVersion: string;
  sourceRevision: string;
}

export function readme(values: TemplateValues): string {
  const team = values.teamIsPlaceholder
    ? "The Apple team in `export_presets.cfg` is still the placeholder `REPLACE_TEAM_ID`. Set\nyour team ID there before building for a device.\n"
    : "";
  const contracts = [values.blueprintId, ...values.addons]
    .map((id) => `- [${id}](contracts/behavior/${id}.md)`)
    .join("\n");
  const options =
    values.options.length > 0
      ? `\nIt was generated with these optional modules: ${values.options.join(", ")}. Each joins the\ngame by being in \`addons/\`; remove its directory to take it out.\n`
      : "";
  return `# ${values.displayName}

Started from the **${values.blueprintName}** blueprint: ${values.blueprintSummary}
${options}
This project is independent. Everything it needs is in this directory, and
nothing here refers back to the repository it was generated from.
[blueprints.json](blueprints.json) records what it was generated from.

## Requirements

- Godot ${values.godot}, the version in \`.godot-version\`, with its export templates.
  The commands look for \`/Applications/Godot_${values.godot}.app\`, then \`godot\` on \`PATH\`,
  then \`/Applications/Godot.app\`. Set \`GODOT=/path/to/godot\` to override.
- gdtoolkit (\`uv tool install gdtoolkit\`) for \`make lint\` and \`make format\`.
- Git LFS (\`git lfs install\`) before committing images, models or audio.
- For Android exports: JDK 17 and the Android SDK, with both paths set in
  Godot's editor settings.

## Commands

\`\`\`sh
make run              # open the game in a window
make test             # run the headless tests
make lint             # check GDScript formatting and lint rules
make format           # rewrite GDScript in the standard format
make balance          # play 20 automatic games and print what came of them
make listen           # write every sound and tune to .cache/listen to hear them
make language CODE=fr # start a translation into another language
make icon             # draw the app icon again after changing tools/icon.gd
make export-android   # write a debug APK to .cache/export/android/
\`\`\`

[RELEASING.md](RELEASING.md) covers version numbers and signed builds for the
stores. [TRANSLATING.md](TRANSLATING.md) covers adding a language.

Open the directory in the Godot editor to work on scenes.

## Identity

| | |
| --- | --- |
| Display name | ${values.displayName} |
| iOS bundle ID and Android package | \`${values.appId}\` |

The name is in \`project.godot\`; the identifiers are in \`export_presets.cfg\`.
The icon is drawn from the game's models by \`make icon\`; \`tools/icon.gd\` says which.
${team}
## Layout

\`\`\`text
rules/      the game's rules, with no scene nodes
game/       scenes, drawing, input and the HUD
data/       content the rules read
art/        3D models
tests/      headless tests for the rules
addons/     shared code this game started with: ${values.addons.join(", ")}
contracts/  what the rules and each addon promise
infra/      test drivers
\`\`\`

The addons are yours to change. They are ordinary directories, copied in when
the project was generated.

## Sounds and music

Every sound and the music are made from arithmetic when the game starts, so
that it has audio before it has audio files. Nobody has listened to them.
\`make listen\` writes each one as a WAV file into \`.cache/listen/\`: the sounds
under the names below, and the tunes as \`music_<mood>.wav\`, of which this
game plays the one named in \`game/main.gd\`. To use your own, make a directory called \`audio/\` beside \`project.godot\`
and put files in it; no code changes.

- A file takes the place of the sound of its name: \`tap\`, \`select\`,
  \`place\`, \`success\`, \`error\`, \`level_up\` and \`finish\`. So
  \`audio/tap.wav\` is what a button press sounds like.
- \`audio/music.ogg\` is the game's music, played round and round.
- A file of any other name is a new sound: \`audio/splash.wav\` can be
  played with \`cue(&"splash")\` on the scene's Feel node.
- Files may be \`.ogg\`, \`.wav\` or \`.mp3\`. Sounds with no file stay
  as they were.

## Contracts

${contracts}

## Running on a simulator or emulator

\`infra/testing/ios_simulator_smoke.sh .\` exports the game, builds it for the
iOS simulator, launches it and saves a screenshot. It refuses to choose a
simulator itself: set \`IOS_TEST_UDID\` to a disposable simulator you created
for the run.

\`infra/testing/android_emulator_smoke.sh .\` does the same with a debug APK on
an Android emulator. Set \`ANDROID_SERIAL\` to an emulator kept only for tests,
and uninstall the package afterwards.

Either can take more pictures than the menu's. A debug build opens straight
into a state when started with \`--show=\` and the name of one of the
\`debug_\` methods in \`game/main.gd\`, and
\`SMOKE_SHOTS="play=--show=debug_METHOD"\` starts the game again that way
and saves \`play.png\`. The header of each script has the details.
`;
}

export function agents(values: TemplateValues): string {
  return `# ${values.displayName} development

- Keep game rules in \`rules/\` as \`RefCounted\` classes with no scene, input,
  file or clock access. Scenes in \`game/\` call them.
- Use \`SeededRng\` for randomness in rules, never Godot's global random
  functions, and return expected failures as \`Outcome\` values.
- Check values that arrive from players, data files and saves at the boundary.
- When behavior changes, update the contract in \`contracts/behavior\` and the
  tests in the same change.
- Run \`make format\`, \`make lint\` and \`make test\` after changing GDScript.
  \`make test\` also compiles every script, tested or not.
- Commit the \`.uid\` and \`.import\` files Godot writes. Do not commit \`.godot/\`.
- Never run device tests on a simulator or emulator used for everyday
  previews. Use a disposable one created for the run.
`;
}

export function makefile(values: TemplateValues): string {
  return String.raw`# Commands for this game. Run from this directory.

ENGINE_VERSION := $(shell cat .godot-version)
# Prefer a side-by-side install named for the pinned version, then PATH, then
# the default application.
GODOT ?= $(shell \
	if [ -x "/Applications/Godot_$(ENGINE_VERSION).app/Contents/MacOS/Godot" ]; then \
	  echo "/Applications/Godot_$(ENGINE_VERSION).app/Contents/MacOS/Godot"; \
	else command -v godot 2>/dev/null || echo /Applications/Godot.app/Contents/MacOS/Godot; fi)
LOG := .cache/test.log
APK := .cache/export/android/${values.name}-debug.apk
RELEASE_APK := .cache/export/android/${values.name}-release.apk
RELEASE_BUNDLE := .cache/export/android/${values.name}-release.aab
IOS_PROJECT := .cache/export/ios/${values.name}.xcodeproj
SCRIPTS := find -P . -name '*.gd' -type f -not -path './.godot/*' -not -path './.cache/*' -print0

.PHONY: help engine-check import test run lint format balance listen language icon export-android \
	set-version export-android-release export-android-bundle export-ios-release

help:
	@echo "make run              open the game in a window"
	@echo "make test             run the headless tests"
	@echo "make lint             check GDScript formatting and lint rules"
	@echo "make format           rewrite GDScript in the standard format"
	@echo "make balance RUNS=20  play automatic games and print what came of them;"
	@echo "                      tools/balance.gd says how one is played"
	@echo "make listen           write every sound and tune as WAV files in .cache/listen"
	@echo "make language CODE=fr start a translation; TRANSLATING.md says what follows"
	@echo "make icon          draw the app icon again from tools/icon.gd (opens a window)"
	@echo "make export-android   write a debug APK to $(APK)"
	@echo "make set-version VERSION=1.2.0 BUILD=7   set the version on both platforms"
	@echo "make export-android-release   write a signed APK; see RELEASING.md"
	@echo "make export-android-bundle    write a signed app bundle for Google Play"
	@echo "make export-ios-release       write an Xcode project to archive; see RELEASING.md"
	@echo ""
	@echo "Pinned engine: Godot $(ENGINE_VERSION). Using: $(GODOT)"
	@echo "Set ALLOW_ENGINE_MISMATCH=1 to run with a different Godot version."

engine-check:
	@actual="$$("$(GODOT)" --version 2>/dev/null)"; \
	case "$$actual" in \
	  $(ENGINE_VERSION).*) ;; \
	  "") echo "Godot not found at '$(GODOT)'. Set GODOT=/path/to/godot."; exit 1 ;; \
	  *) if [ "$(ALLOW_ENGINE_MISMATCH)" = "1" ]; then \
	       echo "warning: using Godot $$actual; this project pins $(ENGINE_VERSION)"; \
	     else \
	       echo "Godot $$actual does not match the pinned $(ENGINE_VERSION)."; \
	       echo "Install $(ENGINE_VERSION) or rerun with ALLOW_ENGINE_MISMATCH=1."; exit 1; \
	     fi ;; \
	esac

# Every script is compiled during import, so an error here means broken code
# even when no test happens to load the broken file.
import: engine-check
	@mkdir -p .cache
	@"$(GODOT)" --headless --path . --import > .cache/import.log 2>&1; \
	status=$$?; \
	if grep -qE "^(SCRIPT )?ERROR:" .cache/import.log; then grep -E -A2 "^(SCRIPT )?ERROR:" .cache/import.log; echo "The import reported an error."; status=1; fi; \
	exit $$status

test: import
	@mkdir -p .cache
	@"$(GODOT)" --headless --path . -s res://addons/testing/run_tests.gd > $(LOG) 2>&1; \
	status=$$?; cat $(LOG); \
	if grep -qE "^(SCRIPT )?ERROR:" $(LOG); then echo "The engine reported an error; treating the run as failed."; status=1; fi; \
	exit $$status

# Automatic games, to judge a change to the game's numbers by more than one
# of them. tools/balance.gd says how a game is played and what is measured.
RUNS ?= 20
FIRST_SEED ?= 1

balance: import
	@mkdir -p .cache
	@"$(GODOT)" --headless --path . -s res://addons/testing/run_balance.gd \
	  -- --runs=$(RUNS) --first-seed=$(FIRST_SEED) $(if $(OUT),--out=$(OUT),) > .cache/balance.log 2>&1; \
	status=$$?; grep -v "^Godot Engine" .cache/balance.log; exit $$status

# Every synthesised sound and tune as a WAV file in .cache/listen (or OUT),
# to hear them or to start a replacement from. They are kept out of the
# project proper so that the engine does not take them for the game's own.
listen: import
	@mkdir -p .cache
	@"$(GODOT)" --headless --path . -s res://addons/feel/write_audio.gd \
	  -- --out="$(if $(OUT),$(OUT),$(CURDIR)/.cache/listen)" > .cache/listen.log 2>&1; \
	status=$$?; grep -E "^(wrote|ERROR|SCRIPT ERROR)" .cache/listen.log; exit $$status

# Starts a translation: an empty file for CODE beside every translation the
# project already has. TRANSLATING.md says what to do next.
language: import
	@test -n "$(CODE)" || { echo "usage: make language CODE=fr"; exit 2; }
	@mkdir -p .cache
	@"$(GODOT)" --headless --path . -s res://addons/testing/new_language.gd \
	  -- --code=$(CODE) $(if $(FROM),--from=$(FROM),) > .cache/language.log 2>&1; \
	status=$$?; grep -v "^Godot Engine" .cache/language.log; exit $$status

# Draws icon.png and the layers of the Android icon from the models
# tools/icon.gd arranges. It draws with the graphics card, so it opens a
# window for a moment and cannot run where there is no screen.
icon: import
	@mkdir -p .cache
	@"$(GODOT)" --path . -s res://addons/testing/make_icon.gd > .cache/icon.log 2>&1; \
	status=$$?; grep -E "^(wrote|ERROR|SCRIPT ERROR)" .cache/icon.log; \
	[ $$status -eq 0 ] || exit $$status
	@"$(GODOT)" --headless --path . --import > /dev/null 2>&1

lint:
	@$(SCRIPTS) | xargs -0 gdformat --check
	@$(SCRIPTS) | xargs -0 gdlint

format:
	@$(SCRIPTS) | xargs -0 gdformat

run: engine-check
	@"$(GODOT)" --path .

export-android: import
	@mkdir -p $(dir $(APK))
	@"$(GODOT)" --headless --path . --export-debug "Android" $(APK)
	@echo "wrote $(APK)"

# The version players see and the build number the stores count, written to
# both platforms' settings at once so they cannot drift apart.
set-version:
	@case "$(VERSION)" in \
	  ''|*[!0-9.]*|.*|*.|*..*) echo "usage: make set-version VERSION=1.2.0 BUILD=7"; exit 2 ;; \
	esac
	@case "$(BUILD)" in \
	  ''|*[!0-9]*|0*) echo "BUILD must be a whole number above 0, higher than the last one uploaded."; exit 2 ;; \
	esac
	@perl -pi -e 's{^version/name=".*"$$}{version/name="$(VERSION)"}; s{^version/code=.*$$}{version/code=$(BUILD)}; s{^application/short_version=".*"$$}{application/short_version="$(VERSION)"}; s{^application/version=".*"$$}{application/version="$(BUILD)"}' export_presets.cfg
	@grep -E '^(version/(name|code)|application/(short_)?version)=' export_presets.cfg

# Signs with your own key, given in the environment so that neither the key
# nor its password is ever written into the project.
export-android-release: import
	@if [ -z "$$ANDROID_KEYSTORE" ] || [ -z "$$ANDROID_KEY_ALIAS" ] || [ -z "$$ANDROID_KEY_PASSWORD" ]; then \
	  echo "Set ANDROID_KEYSTORE, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD to your release key. See RELEASING.md."; exit 2; \
	fi
	@if [ ! -f "$$ANDROID_KEYSTORE" ]; then echo "There is no keystore at $$ANDROID_KEYSTORE."; exit 2; fi
	@mkdir -p $(dir $(RELEASE_APK)) && rm -f $(RELEASE_APK)
	@keystore="$$(perl -MCwd -e 'print Cwd::abs_path(shift)' "$$ANDROID_KEYSTORE")"; \
	GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$$keystore" \
	GODOT_ANDROID_KEYSTORE_RELEASE_USER="$$ANDROID_KEY_ALIAS" \
	GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$$ANDROID_KEY_PASSWORD" \
	"$(GODOT)" --headless --path . --export-release "Android" $(RELEASE_APK) > .cache/export-release.log 2>&1; \
	if [ ! -s $(RELEASE_APK) ]; then tail -20 .cache/export-release.log; echo "No signed APK was written."; exit 1; fi
	@echo "wrote $(RELEASE_APK)"

# Google Play takes an app bundle, which only a Gradle build can make. The
# first run unpacks Godot's Android build template into android/build,
# which .gitignore leaves out; it and the build take over a gigabyte.
export-android-bundle: import
	@if [ -z "$$ANDROID_KEYSTORE" ] || [ -z "$$ANDROID_KEY_ALIAS" ] || [ -z "$$ANDROID_KEY_PASSWORD" ]; then \
	  echo "Set ANDROID_KEYSTORE, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD to your release key. See RELEASING.md."; exit 2; \
	fi
	@if [ ! -f "$$ANDROID_KEYSTORE" ]; then echo "There is no keystore at $$ANDROID_KEYSTORE."; exit 2; fi
	@command -v java > /dev/null 2>&1 || { echo "A Gradle build needs Java 17; none was found."; exit 2; }
	@mkdir -p $(dir $(RELEASE_BUNDLE)) && rm -f $(RELEASE_BUNDLE)
	@keystore="$$(perl -MCwd -e 'print Cwd::abs_path(shift)' "$$ANDROID_KEYSTORE")"; \
	GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$$keystore" \
	GODOT_ANDROID_KEYSTORE_RELEASE_USER="$$ANDROID_KEY_ALIAS" \
	GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$$ANDROID_KEY_PASSWORD" \
	"$(GODOT)" --headless --path . --install-android-build-template \
	  --export-release "Android Bundle" $(RELEASE_BUNDLE) > .cache/export-bundle.log 2>&1; \
	if [ ! -s $(RELEASE_BUNDLE) ]; then tail -30 .cache/export-bundle.log; echo "No app bundle was written."; exit 1; fi
	@echo "wrote $(RELEASE_BUNDLE)"

# Godot writes the Xcode project; signing and uploading are done in Xcode.
export-ios-release: import
	@if grep -q 'application/app_store_team_id="REPLACE_TEAM_ID"' export_presets.cfg; then \
	  echo "Set your Apple team ID in export_presets.cfg first. See RELEASING.md."; exit 2; \
	fi
	@mkdir -p $(dir $(IOS_PROJECT))
	@"$(GODOT)" --headless --path . --export-release "iOS" $(IOS_PROJECT) > .cache/export-ios.log 2>&1; \
	if [ ! -d $(IOS_PROJECT) ]; then tail -20 .cache/export-ios.log; echo "No Xcode project was written."; exit 1; fi
	@echo "wrote $(IOS_PROJECT); open it in Xcode to archive and upload"
`;
}

export function translating(values: TemplateValues): string {
  return `# Translating ${values.displayName}

The game is in English and Spanish. The Spanish was written as an example
and has been read by nobody who speaks it: have it checked before shipping.

A language is offered when \`locale/\` has a file for it. Nothing else lists
the languages: the settings screen, the tests and the exported builds all go
by the files.

## Adding a language

1. Start the files.

   \`\`\`sh
   make language CODE=fr
   \`\`\`

   This writes \`locale/fr.po\` and an \`fr.po\` beside each addon's Spanish
   (\`addons/*/locale/\`), with every message and no translations. Use the
   code of the language, or of the language and region: \`fr\`, \`de\`,
   \`pt_BR\`.

2. Translate each \`msgstr\`. Keep every \`%d\`, \`%s\` and \`%+d\`, in any
   order the language needs. Leave nothing empty.

3. Run the tests.

   \`\`\`sh
   make test
   \`\`\`

   They play the game in every language it has and say:

   - which words are still in English;
   - which translations lost a placeholder, or translate text the game no
     longer says;
   - which buttons and labels no longer fit: cut off, off the screen or out
     of their panel;
   - which letters the typeface cannot draw.

4. Look at it. \`make run\`, then Settings and Language. On a test device:

   \`\`\`sh
   SMOKE_LOCALE=fr-FR ANDROID_SERIAL=emulator-NNNN sh infra/testing/android_emulator_smoke.sh .
   \`\`\`

   The iOS script takes \`SMOKE_LOCALE\` too. The tests cannot judge whether a
   translation reads well, or see text that is drawn by hand.

## When a test fails

- **Words left in English.** The message is missing from the file, or the
  code builds the text without \`tr()\`. A name that is the same in every
  language goes in \`NAMES\` in \`tests/test_translation.gd\`.
- **Text does not fit.** Shorten the translation, or let the control wrap:
  set \`autowrap_mode\` on it, not \`clip_text\`. The tests already hold the
  game to a made-up language two fifths longer than English, so most
  languages fit as it stands.
- **Letters the typeface lacks.** The typeface has Western European letters
  and Hebrew. For Polish, Czech, Turkish, Greek, Russian, Japanese and the
  rest, put a font that has them in a \`fonts/\` directory at the top of the
  project; it is used for whatever the typeface lacks. A second font makes
  every line of text a little taller, so run the tests again and expect to
  adjust a layout or two.

## Text added later

- Text that is a control's whole text needs only the message in each file.
- Text built in code (\`"%s: %d" % ...\`) is translated piece by piece with
  \`tr()\` and built again when the language changes
  (\`NOTIFICATION_TRANSLATION_CHANGED\`).
- The rules stay in English. They hand the scene the names a sentence is
  about, and the HUD words the sentence again.
- Symbols such as arrows are drawn, not written: the typeface has none.

## What nobody has checked

Languages written right to left, languages with more than two plural forms,
and any language at all on a real phone.
`;
}

export function releasing(values: TemplateValues): string {
  const analytics = values.options.includes("analytics")
    ? `- This project includes the analytics module. As shipped it writes what it notes to a
  file on the device, only once the player turns Share play data on, and sends nothing.
  If you point its sink at a service, that is data you collect and must declare.
`
    : "";
  const store = values.options.includes("store")
    ? `- This project includes the store module, and what ships in it only pretends. In a
  release build the stand-in is switched off, so nothing is on offer until you wrap a
  real shop and advert network in a \`StoreBackend\` and give it to \`StorePlugin\`.
  Once you do, the game has purchases and adverts and both stores must be told so:
  products set up in each console and the advert network's own privacy answers. A
  Restore purchases button appears in the settings by itself once the game defines
  anything bought once; your backend's \`purchased\` is what it asks.
`
    : "";
  return `# Releasing ${values.displayName}

What stands between this project and a store, in the order to do it. The
commands are run from this directory.

## 1. Identity

- The identifiers in \`export_presets.cfg\` are \`${values.appId}\` on both platforms. They
  cannot be changed once the game is in a store.
- The icon is four pictures beside \`project.godot\`: \`icon.png\` (1024 by 1024, for the
  stores and iOS; Godot makes the smaller sizes from it), \`icon_foreground.png\` and
  \`icon_background.png\` (432 by 432 each), the two layers an Android launcher cuts to a
  shape of its own, and \`icon_monochrome.png\`, the subject's outline in white, which
  Android tints when the owner has themed icons on. \`make icon\` draws all four from the models that \`tools/icon.gd\`
  arranges, in front of the two colours it names. They are the blueprint's until you
  change that file, or put pictures of your own in their place; the tests check that
  whatever is there is the right size, that \`icon.png\` has no see-through pixel (Apple
  refuses one that has) and that the foreground stays in the middle every launcher shows.
- The colour shown while the game loads is \`boot_splash/bg_color\` in \`project.godot\`.

## 2. Version

\`\`\`sh
make set-version VERSION=1.0.0 BUILD=1
\`\`\`

\`VERSION\` is what players see. \`BUILD\` is a whole number that must go up with
every upload to either store. The command writes both to both platforms.

## 3. Android

Make a key once and keep it, and its passwords, somewhere safe outside this
directory. A game signed with one key can never be updated with another.

\`\`\`sh
keytool -genkeypair -v -keystore ~/keys/${values.name}.keystore -alias ${values.name} \\
  -keyalg RSA -keysize 2048 -validity 10000
\`\`\`

Then, each release:

\`\`\`sh
ANDROID_KEYSTORE=~/keys/${values.name}.keystore ANDROID_KEY_ALIAS=${values.name} \\
  ANDROID_KEY_PASSWORD=... make export-android-release
\`\`\`

This writes a signed APK to \`.cache/export/android/\`. The key and its password are
read from the environment and never written into the project; \`.gitignore\` keeps
keystores out of the repository.

Google Play takes app bundles, not APKs. With the same three settings:

\`\`\`sh
make export-android-bundle
\`\`\`

This writes a signed \`.aab\` beside the APK. It is a Gradle build, so it needs Java 17
and, the first time, a connection to fetch what Gradle wants. It unpacks Godot's Android
build template into \`android/build\`, which \`.gitignore\` leaves out and which grows to
over a gigabyte; delete it whenever you like, and after moving to a new Godot version.

\`export_presets.cfg\` has two Android presets for this: \`Android\`, which makes APKs,
and \`Android Bundle\`. They must agree on everything but how they build, and a test
fails when they do not, so change both together; \`make set-version\` already does.
An APK is still what you install on your own phone to try a build. A bundle built this
way has been made and its signature checked, but none has been uploaded to Google Play.

## 4. iOS

Set your Apple team in \`export_presets.cfg\` in place of \`REPLACE_TEAM_ID\`, then:

\`\`\`sh
make export-ios-release
\`\`\`

This writes an Xcode project to \`.cache/export/ios/\`. Open it, choose Any iOS
Device, and use Product, Archive, then Distribute App. Signing and upload are Xcode's.
Godot puts a privacy manifest, \`PrivacyInfo.xcprivacy\`, in the project.

## 5. What to tell the stores

- The game keeps its saves and settings on the device and nowhere else. It has no
  accounts, no network code, no ads and no purchases.
${analytics}${store}- It asks for one Android permission, to vibrate.

Check each of these again if you add to the game.

## 6. Before you upload

- \`make test\` and \`make lint\` pass.
- The release build has been installed on a real phone of each kind and played:
  \`adb install -r\` the signed APK; run the archive from Xcode.
- Settings has no Show frame time switch in the release build. It is there only in
  debug builds.
`;
}

export const GITIGNORE = `# Godot
.godot/
*.translation
android/build/

# Local build and test output
.cache/

# Signing material never belongs in the repository
*.keystore
*.jks
*.p12
*.mobileprovision

# macOS
.DS_Store
`;
