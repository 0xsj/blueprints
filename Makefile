# Blueprints repository commands. Run from the repository root.

GODOT ?= $(shell command -v godot 2>/dev/null || echo /Applications/Godot.app/Contents/MacOS/Godot)
ENGINE_VERSION := $(shell cat .godot-version)
PROJECT ?= catalog
LOG := .cache/test-$(PROJECT).log

.PHONY: help engine-check link check import test run

help:
	@echo "make link          create or repair addon links in registered projects"
	@echo "make check         check the registry, addon links and local tools"
	@echo "make import        build Godot's script and asset cache for PROJECT"
	@echo "make test          run headless tests for PROJECT (default: catalog)"
	@echo "make run           open PROJECT in a window"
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

import: engine-check check
	@"$(GODOT)" --headless --path $(PROJECT) --import

test: import
	@mkdir -p .cache
	@"$(GODOT)" --headless --path $(PROJECT) -s res://addons/testing/run_tests.gd > $(LOG) 2>&1; \
	status=$$?; cat $(LOG); \
	if grep -qE "^(SCRIPT )?ERROR:" $(LOG); then echo "The engine reported an error; treating the run as failed."; status=1; fi; \
	exit $$status

run: engine-check check
	@"$(GODOT)" --path $(PROJECT)
