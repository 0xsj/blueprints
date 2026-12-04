# Blueprints repository commands. Run from the repository root.

ENGINE_VERSION := $(shell cat .godot-version)
# Prefer a side-by-side install named for the pinned version, then PATH, then
# the default application.
GODOT ?= $(shell \
	if [ -x "/Applications/Godot_$(ENGINE_VERSION).app/Contents/MacOS/Godot" ]; then \
	  echo "/Applications/Godot_$(ENGINE_VERSION).app/Contents/MacOS/Godot"; \
	else command -v godot 2>/dev/null || echo /Applications/Godot.app/Contents/MacOS/Godot; fi)
PROJECT ?= catalog
LOG := .cache/test-$(subst /,-,$(PROJECT)).log
IMPORT_LOG := .cache/import-$(subst /,-,$(PROJECT)).log

GDSCRIPT_DIRS := foundation modules kits blueprints catalog
# One blueprint is also generated with every optional module, so that a
# module is proved in a game and not only in the catalog.
OPTION_BLUEPRINT ?= aquarium
OPTIONS ?= analytics,store
BLUEPRINT ?= placement-builder
PROJECTS := $(shell python3 scripts/link_addons.py --paths)
BLUEPRINTS := $(shell python3 scripts/link_addons.py --blueprints)

BLENDER ?= /Applications/Blender.app/Contents/MacOS/Blender
CARGO ?= cargo
BACKEND_MANIFEST := backend/rust/Cargo.toml

.PHONY: phone phone-remove help engine-check link check import test run lint format cli-check cli-test acceptance ci models balance balance-record language icon listen backend-toolchain-check backend-run backend-test

help:
	@echo "make link          create or repair addon links in registered projects"
	@echo "make check         check the registry, addon links and local tools"
	@echo "make import        build Godot's script and asset cache for PROJECT"
	@echo "make test          run headless tests for PROJECT (default: catalog)"
	@echo "make run           open PROJECT in a window"
	@echo "make listen        write every sound and tune as WAV files into listen/ (or OUT) to hear them"
	@echo "make balance       play RUNS automatic games of BLUEPRINT and print what came of them"
	@echo "make balance-record  do that for every blueprint and keep the tables in docs/balance"
	@echo "make language      start a translation of PROJECT into CODE (fr, de, pt_BR)"
	@echo "make icon          draw PROJECT's app icon again from its tools/icon.gd (opens a window)"
	@echo "make lint          check GDScript formatting and lint rules"
	@echo "make format        rewrite GDScript files in the standard format"
	@echo "make cli-test      typecheck and test the generator (needs Node 24)"
	@echo "make backend-run   run the local in-memory Rust leaderboard service"
	@echo "make backend-test  check Rust formatting, lint and tests (needs Cargo, rustfmt, Clippy)"
	@echo "make acceptance    generate BLUEPRINT outside the checkout and verify the copy;"
	@echo "                   WITH=a,b adds optional modules, WITH_BUNDLE=1 builds the app bundle"
	@echo "make ci            every check above for every registered project"
	@echo "make models        rebuild every blueprint's 3D models with Blender"
	@echo "make phone         put debug builds on the Android phone SERIAL (from adb devices);"
	@echo "                   GAMES=\"a b\" for only some. make phone-remove takes them off"
	@echo ""
	@echo "Pinned engine: Godot $(ENGINE_VERSION). Using: $(GODOT)"
	@echo "Set ALLOW_ENGINE_MISMATCH=1 to run with a different Godot version."

engine-check:
	@actual="$$("$(GODOT)" --version 2>/dev/null)"; \
	case "$$actual" in \
	  $(ENGINE_VERSION).*) ;; \
	  "") echo "Godot not found at '$(GODOT)'. Set GODOT=/path/to/godot."; exit 1 ;; \
	  *) if [ "$(ALLOW_ENGINE_MISMATCH)" = "1" ]; then \
	       echo "warning: using Godot $$actual; this repository pins $(ENGINE_VERSION)"; \
	     else \
	       echo "Godot $$actual does not match the pinned $(ENGINE_VERSION)."; \
	       echo "Install $(ENGINE_VERSION) or rerun with ALLOW_ENGINE_MISMATCH=1."; exit 1; \
	     fi ;; \
	esac

link:
	@python3 scripts/link_addons.py

check:
	@python3 scripts/link_addons.py --check
	@git lfs version >/dev/null 2>&1 || echo "warning: git-lfs is not installed; do not commit models, textures or audio until it is"

# Every script is compiled during import, so an error here means broken code
# even when no test happens to load the broken file.
import: engine-check check
	@mkdir -p .cache
	@"$(GODOT)" --headless --path $(PROJECT) --import > $(IMPORT_LOG) 2>&1; \
	status=$$?; \
	if grep -qE "^(SCRIPT )?ERROR:" $(IMPORT_LOG); then grep -E -A2 "^(SCRIPT )?ERROR:" $(IMPORT_LOG); echo "The import reported an error."; status=1; fi; \
	exit $$status

test: import
	@mkdir -p .cache
	@"$(GODOT)" --headless --path $(PROJECT) -s res://addons/testing/run_tests.gd > $(LOG) 2>&1; \
	status=$$?; cat $(LOG); \
	if grep -qE "^(SCRIPT )?ERROR:" $(LOG); then echo "The engine reported an error; treating the run as failed."; status=1; fi; \
	exit $$status

# Automatic games, to judge a change to a game's numbers by more than one of
# them. RUNS games are played, with seeds from FIRST_SEED up.
RUNS ?= 20
FIRST_SEED ?= 1
BALANCE_BLUEPRINT ?= $(if $(BLUEPRINT),$(BLUEPRINT),placement-builder)

balance:
	@$(MAKE) --no-print-directory import PROJECT=blueprints/$(BALANCE_BLUEPRINT) > /dev/null
	@mkdir -p .cache
	@"$(GODOT)" --headless --path blueprints/$(BALANCE_BLUEPRINT) -s res://addons/testing/run_balance.gd \
	  -- --runs=$(RUNS) --first-seed=$(FIRST_SEED) $(if $(OUT),--out=$(OUT),) > .cache/balance.log 2>&1; \
	status=$$?; grep -v "^Godot Engine" .cache/balance.log; exit $$status

# Starts a translation: an empty file for CODE beside every translation
# the project already has. docs/TRANSLATING.md says what to do next.
language: import
	@test -n "$(CODE)" || { echo "usage: make language PROJECT=blueprints/<name> CODE=fr"; exit 2; }
	@mkdir -p .cache
	@"$(GODOT)" --headless --path $(PROJECT) -s res://addons/testing/new_language.gd \
	  -- --code=$(CODE) $(if $(FROM),--from=$(FROM),) > .cache/language.log 2>&1; \
	status=$$?; grep -v "^Godot Engine" .cache/language.log; exit $$status

# Draws icon.png and the layers of the Android icon from the models the
# project's tools/icon.gd arranges. It draws with the graphics card, so it
# opens a window for a moment and is no part of `make ci`.
icon: import
	@mkdir -p .cache
	@"$(GODOT)" --path $(PROJECT) -s res://addons/testing/make_icon.gd > .cache/icon.log 2>&1; \
	status=$$?; grep -E "^(wrote|ERROR|SCRIPT ERROR)" .cache/icon.log; \
	[ $$status -eq 0 ] || exit $$status
	@"$(GODOT)" --headless --path $(PROJECT) --import > /dev/null 2>&1

balance-record:
	@mkdir -p docs/balance
	@for blueprint in $(BLUEPRINTS); do \
	  $(MAKE) --no-print-directory balance BLUEPRINT=$$blueprint OUT="$(CURDIR)/docs/balance/$$blueprint.md" > /dev/null || exit 1; \
	  echo "wrote docs/balance/$$blueprint.md"; \
	done

# Every synthesised sound and tune as a file, to listen to or to start a
# replacement from. Any project has the same ones, so the catalog serves.
LISTEN_OUT ?= $(CURDIR)/listen
listen:
	@$(MAKE) --no-print-directory import PROJECT=catalog > /dev/null
	@mkdir -p .cache
	@"$(GODOT)" --headless --path catalog -s res://addons/feel/write_audio.gd \
	  -- --out="$(if $(OUT),$(OUT),$(LISTEN_OUT))" > .cache/listen.log 2>&1; \
	status=$$?; grep -E "^(wrote|ERROR|SCRIPT ERROR)" .cache/listen.log; \
	[ $$status -ne 0 ] || echo "in $(if $(OUT),$(OUT),$(LISTEN_OUT))"; exit $$status

# find -P does not follow the addon links, so each script is visited once.
lint:
	@find -P $(GDSCRIPT_DIRS) -name '*.gd' -type f -print0 | xargs -0 gdformat --check
	@find -P $(GDSCRIPT_DIRS) -name '*.gd' -type f -print0 | xargs -0 gdlint

format:
	@find -P $(GDSCRIPT_DIRS) -name '*.gd' -type f -print0 | xargs -0 gdformat

run: engine-check check
	@"$(GODOT)" --path $(PROJECT)

cli/node_modules: cli/package.json
	@cd cli && pnpm install --frozen-lockfile
	@touch cli/node_modules

cli-check: cli/node_modules
	@cd cli && pnpm run --silent check

cli-test: cli-check
	@cd cli && pnpm run --silent test
	@bin/blueprints check

acceptance: engine-check
	@WITH="$(WITH)" WITH_BUNDLE="$(WITH_BUNDLE)" sh infra/testing/generated_copy_acceptance.sh $(BLUEPRINT)

backend-toolchain-check:
	@command -v "$(CARGO)" >/dev/null 2>&1 || { echo "Rust backend checks require Cargo. Install Rust with rustfmt and Clippy, or set CARGO=/path/to/cargo."; exit 1; }

backend-run: backend-toolchain-check
	@$(CARGO) run --locked --manifest-path $(BACKEND_MANIFEST)

backend-test: backend-toolchain-check
	@$(CARGO) fmt --manifest-path $(BACKEND_MANIFEST) --all --check
	@$(CARGO) clippy --locked --manifest-path $(BACKEND_MANIFEST) --workspace --all-targets -- -D warnings
	@$(CARGO) test --locked --manifest-path $(BACKEND_MANIFEST) --workspace

ci: check lint cli-test backend-test
	@for project in $(PROJECTS); do \
	  echo "== test $$project"; \
	  $(MAKE) --no-print-directory test PROJECT=$$project > .cache/ci-test.log 2>&1 || { cat .cache/ci-test.log; exit 1; }; \
	  tail -1 .cache/ci-test.log; \
	done
	@for blueprint in $(BLUEPRINTS); do \
	  $(MAKE) --no-print-directory balance BLUEPRINT=$$blueprint RUNS=2 > .cache/ci-balance.log 2>&1 || { cat .cache/ci-balance.log; exit 1; }; \
	  echo "balance ok: $$blueprint"; \
	done
	@for blueprint in $(BLUEPRINTS); do \
	  $(MAKE) --no-print-directory acceptance BLUEPRINT=$$blueprint || exit 1; \
	done
	@$(MAKE) --no-print-directory acceptance BLUEPRINT=$(OPTION_BLUEPRINT) WITH=$(OPTIONS) WITH_BUNDLE=1 || exit 1

# For a person holding a phone: see docs/PHONE_PASS.md. The phone is always
# named; nothing here chooses a device.
phone: engine-check
	@sh infra/testing/phone_install.sh "$(SERIAL)" $(GAMES)

phone-remove:
	@sh infra/testing/phone_install.sh --remove "$(SERIAL)" $(GAMES)

# The models are made by a script, so the script is their source. Rebuild
# after changing one, then run `make import` for that project.
models:
	@for set in placement-builder crisis-map board-heroes aquarium dungeon-run; do \
	  echo "== $$set"; \
	  "$(BLENDER)" --background --factory-startup \
	    --python assets/source/$$set/build_models.py -- \
	    "$(CURDIR)/blueprints/$$set/art/models" 2>&1 | grep -E "^built|Error|Traceback"; \
	done
