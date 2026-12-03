import assert from "node:assert/strict";
import { existsSync, lstatSync, readFileSync, readdirSync, symlinkSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { test } from "node:test";

import { main } from "../src/cli.ts";
import { SourceError, UsageError } from "../src/errors.ts";
import { type InitOptions, initProject, portableContract } from "../src/generate.ts";
import { REPOSITORY, fixtureRepository, temporaryDirectory, write } from "./support.ts";

function options(source: string, overrides: Partial<InitOptions> = {}): InitOptions {
  return {
    source,
    name: "island-town",
    blueprint: "tiny",
    output: temporaryDirectory(),
    generatorVersion: "9.9.9",
    now: () => new Date("2026-11-24T12:00:00Z"),
    ...overrides,
  };
}

function filesUnder(root: string, prefix = ""): string[] {
  const found: string[] = [];
  for (const entry of readdirSync(join(root, prefix)).sort()) {
    const path = prefix ? `${prefix}/${entry}` : entry;
    const stats = lstatSync(join(root, path));
    assert.ok(!stats.isSymbolicLink(), `${path} is a symbolic link`);
    if (stats.isDirectory()) found.push(...filesUnder(root, path));
    else found.push(path);
  }
  return found;
}

/** Fails when a relative Markdown link in the tree points at nothing. */
function assertLinksResolve(root: string): void {
  for (const file of filesUnder(root).filter((path) => path.endsWith(".md"))) {
    const text = readFileSync(join(root, file), "utf8");
    for (const match of text.matchAll(/\]\(([^)#]+)(#[^)]*)?\)/g)) {
      const target = match[1] as string;
      if (/^[a-z]+:/.test(target)) continue;
      assert.ok(
        existsSync(resolve(root, dirname(file), target)),
        `${file} links to missing ${target}`,
      );
    }
  }
}

test("init writes an independent project", () => {
  const source = fixtureRepository();
  const result = initProject(options(source));
  const files = filesUnder(result.destination);
  assert.deepEqual(files, [
    ".gitattributes",
    ".gitignore",
    ".godot-version",
    "AGENTS.md",
    "Makefile",
    "README.md",
    "RELEASING.md",
    "TRANSLATING.md",
    "addons/camera/camera.gd",
    "addons/camera/tests/test_camera.gd",
    "addons/kernel/kernel.gd",
    "addons/kernel/tests/test_kernel.gd",
    "blueprints.json",
    "contracts/behavior/camera.md",
    "contracts/behavior/kernel.md",
    "contracts/behavior/tiny.md",
    "export_presets.cfg",
    "gdlintrc",
    "infra/testing/android_emulator_smoke.sh",
    "infra/testing/ios_simulator_smoke.sh",
    "project.godot",
    "rules/game.gd",
  ]);
  assert.equal(result.fileCount, files.length - 1, "every file but the provenance record is counted");
  assert.deepEqual(result.addons, ["camera", "kernel"]);
  assert.ok(lstatSync(join(result.destination, "infra/testing/ios_simulator_smoke.sh")).mode & 0o100);
});

test("init sets the project's identity", () => {
  const result = initProject(
    options(fixtureRepository(), {
      appId: "dev.studio.islandtown",
      displayName: "Island Town!",
      iosTeam: "AB12CD34EF",
    }),
  );
  const read = (path: string): string => readFileSync(join(result.destination, path), "utf8");
  assert.ok(read("project.godot").includes('config/name="Island Town!"'));
  const presets = read("export_presets.cfg");
  assert.ok(presets.includes('package/unique_name="dev.studio.islandtown"'));
  assert.ok(presets.includes('package/name="Island Town!"'));
  assert.ok(presets.includes('application/bundle_identifier="dev.studio.islandtown"'));
  assert.ok(presets.includes('application/app_store_team_id="AB12CD34EF"'));
  assert.ok(!presets.includes("com.example.tiny"));
  assert.ok(read("README.md").startsWith("# Island Town!\n"));
  assert.ok(!read("README.md").includes("REPLACE_TEAM_ID"));
  // How to replace the placeholder audio is said where a new owner will look.
  assert.ok(read("README.md").includes("## Sounds and music"));
  assert.ok(read("README.md").includes("audio/music.ogg"));
  assert.ok(read("README.md").includes("make listen"));
  assert.ok(read("Makefile").includes("res://addons/feel/write_audio.gd"));
  // And how to see more of the game on a device than its menu.
  assert.ok(read("README.md").includes("SMOKE_SHOTS"));
});

test("defaults derive from the name and keep the team placeholder", () => {
  const result = initProject(options(fixtureRepository()));
  assert.equal(result.displayName, "Island Town");
  assert.equal(result.appId, "com.example.islandtown");
  const read = (path: string): string => readFileSync(join(result.destination, path), "utf8");
  assert.ok(read("export_presets.cfg").includes('application/app_store_team_id="REPLACE_TEAM_ID"'));
  assert.ok(read("README.md").includes("REPLACE_TEAM_ID"));
});

test("the provenance record describes the generation", () => {
  const source = fixtureRepository();
  const first = initProject(options(source));
  const record = JSON.parse(readFileSync(join(first.destination, "blueprints.json"), "utf8"));
  assert.equal(record.generatorVersion, "9.9.9");
  assert.equal(record.blueprint, "tiny");
  assert.deepEqual(record.addons, ["camera", "kernel"]);
  assert.equal(record.appId, "com.example.islandtown");
  assert.equal(record.iosTeam, "");
  assert.equal(record.createdAt, "2026-11-24T12:00:00.000Z");
  assert.deepEqual(record.engine, { godot: "4.7.2", renderer: "mobile" });
  assert.equal(record.source.fileCount, first.fileCount);
  assert.match(record.source.contentSha256, /^[0-9a-f]{64}$/);

  const second = initProject(options(source));
  const again = JSON.parse(readFileSync(join(second.destination, "blueprints.json"), "utf8"));
  assert.equal(again.source.contentSha256, record.source.contentSha256, "same input, same content");
  const renamed = initProject(options(source, { name: "other" }));
  const other = JSON.parse(readFileSync(join(renamed.destination, "blueprints.json"), "utf8"));
  assert.notEqual(other.source.contentSha256, record.source.contentSha256);
});

test("the result has no dangling links and no trace of the source", () => {
  const source = fixtureRepository();
  const result = initProject(options(source));
  assertLinksResolve(result.destination);
  for (const file of filesUnder(result.destination)) {
    const text = readFileSync(join(result.destination, file), "utf8");
    assert.ok(!text.includes(source), `${file} mentions the source path`);
    assert.ok(!text.includes("foundation/addons"), `${file} mentions a source-only path`);
  }
});

test("contracts lose their source status paragraph", () => {
  assert.equal(
    portableContract("# Kernel\n\nStatus: implemented in `x`.\nChecked there.\n\nIt promises.\n"),
    "# Kernel\n\nIt promises.\n",
  );
  assert.equal(portableContract("# A\n\nBody.\n"), "# A\n\nBody.\n");
});

test("bad input is refused before anything is written", () => {
  const source = fixtureRepository();
  const output = temporaryDirectory();
  const attempt = (overrides: Partial<InitOptions>): (() => void) => () =>
    void initProject(options(source, { output, ...overrides }));
  assert.throws(attempt({ name: "Bad Name" }), UsageError);
  assert.throws(attempt({ appId: "nodots" }), UsageError);
  assert.throws(attempt({ displayName: 'a"b' }), UsageError);
  assert.throws(attempt({ iosTeam: "short" }), UsageError);
  assert.throws(attempt({ blueprint: "catalog" }), UsageError);
  assert.throws(attempt({ blueprint: "nope" }), UsageError);
  assert.throws(attempt({ output: join(output, "missing") }), UsageError);
  assert.deepEqual(readdirSync(output), []);
});

test("an existing destination is refused and left alone", () => {
  const source = fixtureRepository();
  const output = temporaryDirectory();
  write(output, "island-town/keep.txt", "mine");
  assert.throws(() => initProject(options(source, { output })), UsageError);
  assert.equal(readFileSync(join(output, "island-town/keep.txt"), "utf8"), "mine");
});

test("generating inside the source repository is refused", () => {
  const source = fixtureRepository();
  assert.throws(() => initProject(options(source, { output: join(source, "blueprints") })), UsageError);
});

test("a source with registry problems is refused", () => {
  const source = fixtureRepository({
    registry: { engine: { godot: "4.7.2", renderer: "mobile" }, addons: [], projects: [
      { id: "tiny", kind: "blueprint", path: "blueprints/tiny", addons: ["camera"], name: "Tiny", summary: "s" },
    ] },
  });
  const output = temporaryDirectory();
  assert.throws(() => initProject(options(source, { output })), SourceError);
  assert.deepEqual(readdirSync(output), []);
});

test("a failure part-way removes the new directory", () => {
  const cases: Array<[string, (source: string) => void]> = [
    ["an unexpected symbolic link", (source) => symlinkSync("/etc/hosts", join(source, "blueprints/tiny/rules/link"))],
    ["a real directory among the addon links", (source) => write(source, "blueprints/tiny/addons/local/x.gd", "")],
    ["a Git LFS pointer", (source) => write(source, "blueprints/tiny/icon.png", "version https://git-lfs.github.com/spec/v1\noid sha256:0\n")],
    ["a missing identity line", (source) => write(source, "blueprints/tiny/export_presets.cfg", 'package/name="Tiny"\n')],
    ["a duplicated identity line", (source) => write(source, "blueprints/tiny/project.godot", 'config/name="A"\nconfig/name="B"\n')],
  ];
  for (const [label, damage] of cases) {
    const source = fixtureRepository();
    damage(source);
    const output = temporaryDirectory();
    assert.throws(() => initProject(options(source, { output })), SourceError, label);
    assert.deepEqual(readdirSync(output), [], `${label}: nothing is left behind`);
  }
});

test("init works on this repository's placement builder", () => {
  const result = initProject(options(REPOSITORY, { blueprint: "placement-builder" }));
  const files = filesUnder(result.destination);
  for (const expected of [
    "project.godot",
    "main.tscn",
    "data/placement.json",
    "rules/placement_game.gd",
    "addons/kernel/seeded_rng.gd",
    "addons/camera/orbit_camera_rig.gd",
    "addons/testing/run_tests.gd",
    "contracts/behavior/placement-builder.md",
  ]) {
    assert.ok(files.includes(expected), `missing ${expected}`);
  }
  assert.ok(!files.some((file) => file.startsWith(".godot/")), "no engine cache is copied");
  assertLinksResolve(result.destination);
  const presets = readFileSync(join(result.destination, "export_presets.cfg"), "utf8");
  assert.ok(!presets.includes("placementbuilder"));
});

test("the command line lists, checks and generates", () => {
  const source = fixtureRepository();
  const output = temporaryDirectory();
  const lines: string[] = [];
  const print = (line: string): void => void lines.push(line);

  assert.equal(main(["list", "--source", source], print), 0);
  assert.ok(lines.join("\n").includes("tiny  A tiny game."));
  assert.ok(lines.join("\n").includes("addons: camera, kernel"));

  lines.length = 0;
  assert.equal(main(["check", "--source", source], print), 0);
  assert.ok(lines[0]?.startsWith("ok: 1 blueprint(s), 3 addon(s)"));

  lines.length = 0;
  assert.equal(main(["init", "my-game", "--source", source, "--output", output], print), 0);
  assert.ok(existsSync(join(output, "my-game/project.godot")), "the only blueprint is chosen");

  assert.throws(() => main(["init", "--source", source], print), UsageError);
  assert.throws(() => main(["frobnicate", "--source", source], print), UsageError);
  assert.equal(main([], print), 2);
});

test("check reports problems with a failing status", () => {
  const source = fixtureRepository();
  write(source, "blueprints.starters.json", JSON.stringify({ engine: {}, addons: [], projects: [] }));
  const lines: string[] = [];
  assert.equal(main(["check", "--source", source], (line) => void lines.push(line)), 1);
  assert.ok(lines.some((line) => line.startsWith("problem  engine.godot")));
});

/** The fixture with an optional module that the blueprint offers. */
function fixtureWithModule(): string {
  return fixtureRepository({
    registry: {
      schemaVersion: 1,
      engine: { godot: "4.7.2", renderer: "mobile" },
      addons: [
        { id: "kernel", layer: "foundation", path: "foundation/addons/kernel", requires: [] },
        { id: "camera", layer: "foundation", path: "foundation/addons/camera", requires: ["kernel"] },
        { id: "unused", layer: "foundation", path: "foundation/addons/unused", requires: [] },
        { id: "extras", layer: "module", path: "modules/addons/extras", requires: ["unused"] },
      ],
      projects: [
        { id: "catalog", kind: "catalog", path: "catalog", addons: ["kernel"] },
        {
          id: "tiny",
          kind: "blueprint",
          path: "blueprints/tiny",
          addons: ["camera"],
          options: ["extras"],
          name: "Tiny",
          summary: "A tiny game.",
        },
      ],
    },
    files: {
      "modules/addons/extras/app_plugin.gd": "# extras\n",
      "contracts/behavior/extras.md": "# extras\n\nStatus: built.\n\nIt adds things.\n",
    },
  });
}

test("an option is left out unless asked for", () => {
  const result = initProject(options(fixtureWithModule()));
  assert.deepEqual(result.options, []);
  assert.deepEqual(result.addons, ["camera", "kernel"]);
  assert.ok(!filesUnder(result.destination).some((file) => file.startsWith("addons/extras/")));
  const record = JSON.parse(readFileSync(join(result.destination, "blueprints.json"), "utf8"));
  assert.deepEqual(record.options, []);
});

test("--with brings in a module and what it requires", () => {
  const result = initProject(options(fixtureWithModule(), { with: ["extras", "extras"] }));
  assert.deepEqual(result.options, ["extras"], "asking twice is asking once");
  assert.deepEqual(result.addons, ["camera", "extras", "kernel", "unused"]);
  const files = filesUnder(result.destination);
  assert.ok(files.includes("addons/extras/app_plugin.gd"));
  assert.ok(files.includes("addons/unused/unused.gd"), "what the module requires comes too");
  assert.ok(files.includes("contracts/behavior/extras.md"));
  const record = JSON.parse(readFileSync(join(result.destination, "blueprints.json"), "utf8"));
  assert.deepEqual(record.options, ["extras"]);
  assert.ok(readFileSync(join(result.destination, "README.md"), "utf8").includes("extras"));
  assertLinksResolve(result.destination);
});

test("an option the blueprint does not offer is refused before anything is written", () => {
  const source = fixtureWithModule();
  for (const unknown of ["nothing", "camera", "unused"]) {
    const output = temporaryDirectory();
    assert.throws(
      () => initProject(options(source, { output, with: [unknown] })),
      (error: unknown) => error instanceof UsageError && error.message.includes("extras"),
      `${unknown} is refused, and the refusal says what is offered`,
    );
    assert.deepEqual(readdirSync(output), []);
  }
  assert.throws(
    () => initProject(options(fixtureRepository(), { with: ["extras"] })),
    (error: unknown) => error instanceof UsageError && error.message.includes("offers none"),
  );
});

test("the command line takes options together or one at a time", () => {
  const source = fixtureWithModule();
  const lines: string[] = [];
  const print = (line: string): void => void lines.push(line);
  assert.equal(main(["list", "--source", source], print), 0);
  assert.ok(lines.join("\n").includes("options: extras"));

  for (const flags of [["--with", "extras"], ["--with", " extras ,"], ["--with", "extras", "--with", "extras"]]) {
    const output = temporaryDirectory();
    lines.length = 0;
    assert.equal(main(["init", "my-game", "--source", source, "--output", output, ...flags], print), 0);
    assert.ok(existsSync(join(output, "my-game/addons/extras/app_plugin.gd")), flags.join(" "));
    assert.ok(lines.some((line) => line.includes("options") && line.includes("extras")));
  }
});

test("this repository's blueprints can be generated with analytics", () => {
  const result = initProject(options(REPOSITORY, { blueprint: "dungeon-run", with: ["analytics"] }));
  const files = filesUnder(result.destination);
  assert.ok(files.includes("addons/analytics/app_plugin.gd"));
  assert.ok(files.includes("contracts/behavior/analytics.md"));
  const plain = initProject(options(REPOSITORY, { blueprint: "dungeon-run" }));
  assert.ok(!filesUnder(plain.destination).some((file) => file.startsWith("addons/analytics/")));
});

test("the releasing guide is written for the project it is in", () => {
  const plain = initProject(options(fixtureWithModule(), { appId: "dev.studio.tinygame" }));
  const guide = readFileSync(join(plain.destination, "RELEASING.md"), "utf8");
  assert.ok(guide.includes("dev.studio.tinygame"));
  assert.ok(guide.includes("make set-version"));
  assert.ok(!guide.includes("analytics"), "a module that is not there is not mentioned");
  assert.ok(!guide.includes("StoreBackend"));
  const makefile = readFileSync(join(plain.destination, "Makefile"), "utf8");
  for (const target of ["set-version:", "export-android-release:", "export-ios-release:", "balance:"]) {
    assert.ok(makefile.includes(target), `the Makefile has ${target}`);
  }
  assert.ok(
    makefile.includes('"$$ANDROID_KEY_PASSWORD"'),
    "the key's password is taken from the environment, never written down",
  );
});

test("the translating guide and its command come with the project", () => {
  const plain = initProject(options(fixtureWithModule(), { displayName: "Tiny Game" }));
  const guide = readFileSync(join(plain.destination, "TRANSLATING.md"), "utf8");
  assert.ok(guide.startsWith("# Translating Tiny Game"));
  assert.ok(guide.includes("make language CODE=fr"));
  assert.ok(guide.includes("SMOKE_LOCALE=fr-FR"));
  const makefile = readFileSync(join(plain.destination, "Makefile"), "utf8");
  assert.ok(makefile.includes("language: import"));
  assert.ok(makefile.includes("res://addons/testing/new_language.gd"));
  assert.ok(makefile.includes("status=$$?;"), "a dollar for the shell is doubled once");
  const readme = readFileSync(join(plain.destination, "README.md"), "utf8");
  assert.ok(readme.includes("[TRANSLATING.md](TRANSLATING.md)"));
});

test("the copy can make an app bundle that is the same game as its APK", () => {
  const result = initProject(
    options(REPOSITORY, { blueprint: "aquarium", appId: "com.studio.reef", displayName: "Reef Days" }),
  );
  const presets = readFileSync(join(result.destination, "export_presets.cfg"), "utf8");
  assert.ok(presets.includes('name="Android Bundle"'));
  assert.ok(presets.includes("gradle_build/export_format=1"));
  assert.equal(presets.match(/^package\/unique_name="com\.studio\.reef"$/gm)?.length, 2, "both presets take the identifier");
  assert.equal(presets.match(/^package\/name="Reef Days"$/gm)?.length, 2, "both presets take the name");
  assert.ok(!presets.includes("com.example.aquarium"), "nothing of the blueprint's identity is left");
  const makefile = readFileSync(join(result.destination, "Makefile"), "utf8");
  assert.ok(makefile.includes("export-android-bundle: import"));
  assert.ok(makefile.includes("--install-android-build-template"));
  const releasing = readFileSync(join(result.destination, "RELEASING.md"), "utf8");
  assert.ok(releasing.includes("make export-android-bundle"));
  const ignored = readFileSync(join(result.destination, ".gitignore"), "utf8");
  assert.ok(ignored.includes("android/build/"));
});

test("the icon and the command that draws it come with the project", () => {
  const result = initProject(options(REPOSITORY, { blueprint: "aquarium" }));
  for (const file of ["icon.png", "icon_foreground.png", "icon_background.png", "icon_monochrome.png", "tools/icon.gd", "tests/test_icon.gd"]) {
    assert.ok(existsSync(join(result.destination, file)), `the copy has ${file}`);
  }
  const makefile = readFileSync(join(result.destination, "Makefile"), "utf8");
  assert.ok(makefile.includes("icon: import"));
  assert.ok(makefile.includes("res://addons/testing/make_icon.gd"));
  const presets = readFileSync(join(result.destination, "export_presets.cfg"), "utf8");
  assert.ok(presets.includes('launcher_icons/adaptive_foreground_432x432="res://icon_foreground.png"'));
  const releasing = readFileSync(join(result.destination, "RELEASING.md"), "utf8");
  assert.ok(releasing.includes("make icon"));
  assert.ok(!releasing.includes("placeholder. Replace"), "the icon is no longer called a placeholder");
});

test("the releasing guide says what an included module collects", () => {
  const result = initProject(
    options(REPOSITORY, { blueprint: "aquarium", with: ["analytics", "store"] }),
  );
  const guide = readFileSync(join(result.destination, "RELEASING.md"), "utf8");
  assert.ok(guide.includes("store module"));
  assert.ok(guide.includes("StoreBackend"), "what to replace before selling anything");
  assert.ok(guide.includes("analytics module"));
  assert.ok(guide.includes("Share play data"));
});
