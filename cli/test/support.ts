import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

export const REPOSITORY = join(import.meta.dirname, "..", "..");

const created: string[] = [];
process.on("exit", () => {
  for (const directory of created) rmSync(directory, { recursive: true, force: true });
});

/** A fresh directory outside the repository, removed when the tests exit. */
export function temporaryDirectory(): string {
  const directory = mkdtempSync(join(tmpdir(), "blueprints-cli-"));
  created.push(directory);
  return directory;
}

export function write(root: string, path: string, content: string): void {
  const file = join(root, path);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, content);
}

export interface FixtureOptions {
  registry?: unknown;
  /** Extra files, path to content, written after the defaults. */
  files?: Record<string, string>;
}

/**
 * A minimal source repository: one addon that requires another, and one
 * blueprint that links the first.
 */
export function fixtureRepository(options: FixtureOptions = {}): string {
  const root = temporaryDirectory();
  const registry = options.registry ?? {
    schemaVersion: 1,
    engine: { godot: "4.7.2", renderer: "mobile" },
    addons: [
      { id: "kernel", layer: "foundation", path: "foundation/addons/kernel", requires: [] },
      { id: "camera", layer: "foundation", path: "foundation/addons/camera", requires: ["kernel"] },
      { id: "unused", layer: "foundation", path: "foundation/addons/unused", requires: [] },
    ],
    projects: [
      { id: "catalog", kind: "catalog", path: "catalog", addons: ["kernel"] },
      {
        id: "tiny",
        kind: "blueprint",
        path: "blueprints/tiny",
        addons: ["camera"],
        name: "Tiny",
        summary: "A tiny game.",
      },
    ],
  };
  write(root, "blueprints.starters.json", JSON.stringify(registry, null, 2));
  write(root, ".godot-version", "4.7.2\n");
  write(root, "gdlintrc", "max-returns: 10\n");
  write(root, ".gitattributes", "*.png filter=lfs diff=lfs merge=lfs -text\n");
  write(root, "infra/testing/ios_simulator_smoke.sh", "#!/bin/sh\necho smoke\n");
  write(root, "infra/testing/android_emulator_smoke.sh", "#!/bin/sh\necho smoke\n");
  for (const id of ["kernel", "camera", "unused"]) {
    write(root, `foundation/addons/${id}/${id}.gd`, `# ${id}\n`);
    write(root, `foundation/addons/${id}/tests/test_${id}.gd`, "extends TestCase\n");
    write(
      root,
      `contracts/behavior/${id}.md`,
      `# ${id}\n\nStatus: implemented in \`foundation/addons/${id}\`.\nChecked there.\n\nIt promises things.\n`,
    );
  }
  write(root, "contracts/behavior/tiny.md", "# Tiny\n\nStatus: built.\n\nThe rules.\n");
  write(root, "catalog/project.godot", 'config/name="Catalog"\n');
  write(root, "blueprints/tiny/project.godot", '[application]\n\nconfig/name="Tiny"\n');
  write(
    root,
    "blueprints/tiny/export_presets.cfg",
    [
      'package/unique_name="com.example.tiny"',
      'package/name="Tiny"',
      'application/bundle_identifier="com.example.tiny"',
      'application/app_store_team_id="REPLACE_TEAM_ID"',
      // The second Android preset, which makes the app bundle.
      'package/unique_name="com.example.tiny"',
      'package/name="Tiny"',
      "",
    ].join("\n"),
  );
  write(root, "blueprints/tiny/README.md", "# Tiny blueprint\n\n[contract](../../contracts/behavior/tiny.md)\n");
  write(root, "blueprints/tiny/rules/game.gd", "# rules\n");
  write(root, "blueprints/tiny/.godot/cache.bin", "cache");
  write(root, "blueprints/tiny/.DS_Store", "junk");
  mkdirSync(join(root, "blueprints/tiny/addons"), { recursive: true });
  symlinkSync("../../../foundation/addons/camera", join(root, "blueprints/tiny/addons/camera"));
  symlinkSync("../../../foundation/addons/kernel", join(root, "blueprints/tiny/addons/kernel"));
  for (const [path, content] of Object.entries(options.files ?? {})) {
    write(root, path, content);
  }
  return root;
}
