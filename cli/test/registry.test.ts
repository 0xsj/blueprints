import assert from "node:assert/strict";
import { rmSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { SourceError } from "../src/errors.ts";
import { addonClosure, blueprints, loadRegistry } from "../src/registry.ts";
import { REPOSITORY, fixtureRepository, temporaryDirectory, write } from "./support.ts";

test("this repository's registry has no problems", () => {
  const { registry, problems } = loadRegistry(REPOSITORY);
  assert.deepEqual(problems, []);
  assert.ok(blueprints(registry).some((entry) => entry.id === "placement-builder"));
});

test("a valid fixture loads", () => {
  const { registry, problems } = loadRegistry(fixtureRepository());
  assert.deepEqual(problems, []);
  assert.deepEqual(
    blueprints(registry).map((entry) => entry.id),
    ["tiny"],
  );
  assert.equal(registry.engine.godot, "4.7.2");
});

test("closure follows requires and is sorted", () => {
  const { registry } = loadRegistry(fixtureRepository());
  assert.deepEqual(addonClosure(registry, ["camera"]), ["camera", "kernel"]);
  assert.deepEqual(addonClosure(registry, ["kernel"]), ["kernel"]);
  assert.deepEqual(addonClosure(registry, []), []);
});

test("a directory without a registry is refused", () => {
  assert.throws(() => loadRegistry(temporaryDirectory()), SourceError);
});

test("unreadable registries are refused", () => {
  const root = temporaryDirectory();
  write(root, "blueprints.starters.json", "{ not json");
  assert.throws(() => loadRegistry(root), SourceError);
  write(root, "blueprints.starters.json", "[]");
  assert.throws(() => loadRegistry(root), SourceError);
});

test("every problem is reported together", () => {
  const root = fixtureRepository({
    registry: {
      engine: { godot: "4.7.2" },
      addons: [
        { id: "kernel", layer: "foundation", path: "foundation/addons/kernel", requires: ["ghost"] },
        { id: "kernel", layer: "foundation", path: "foundation/addons/kernel", requires: [] },
        { id: "Bad_Id", layer: "foundation", path: "foundation/addons/nowhere", requires: [] },
      ],
      projects: [
        { id: "tiny", kind: "blueprint", path: "blueprints/tiny", addons: ["missing"] },
        { id: "lost", kind: "catalog", path: "nowhere", addons: [] },
      ],
    },
  });
  const text = loadRegistry(root).problems.join("\n");
  for (const expected of [
    "engine.renderer must be a non-empty string",
    "addon 'kernel' requires unregistered addon 'ghost'",
    "addon 'kernel' is registered twice",
    "'Bad_Id' must be lowercase",
    "foundation/addons/nowhere is not a directory",
    "project 'tiny' uses unregistered addon 'missing'",
    "blueprint 'tiny' needs a name",
    "blueprint 'tiny' needs a summary",
    "project 'lost': no project.godot in nowhere",
  ]) {
    assert.ok(text.includes(expected), `missing: ${expected}\n${text}`);
  }
});

test("a missing contract is a problem", () => {
  const root = fixtureRepository();
  rmSync(join(root, "contracts/behavior/camera.md"));
  rmSync(join(root, "contracts/behavior/tiny.md"));
  const text = loadRegistry(root).problems.join("\n");
  assert.ok(text.includes("addon 'camera' has no contract"), text);
  assert.ok(text.includes("blueprint 'tiny' has no contract"), text);
});

test("an option must be a registered module", () => {
  const registry = {
    engine: { godot: "4.7.2", renderer: "mobile" },
    addons: [
      { id: "kernel", layer: "foundation", path: "foundation/addons/kernel", requires: [] },
      { id: "camera", layer: "foundation", path: "foundation/addons/camera", requires: ["kernel"] },
    ],
    projects: [
      {
        id: "tiny",
        kind: "blueprint",
        path: "blueprints/tiny",
        addons: ["camera"],
        options: ["ghost", "kernel"],
        name: "Tiny",
        summary: "A tiny game.",
      },
    ],
  };
  const text = loadRegistry(fixtureRepository({ registry })).problems.join("\n");
  assert.ok(text.includes("offers unregistered option 'ghost'"));
  assert.ok(text.includes("offers 'kernel' as an option, but it is not a module"));
});

test("a project without options offers none", () => {
  const { registry, problems } = loadRegistry(fixtureRepository());
  assert.deepEqual(problems, []);
  assert.deepEqual(blueprints(registry)[0]?.options, []);
});
