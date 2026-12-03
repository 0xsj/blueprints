import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  chmodSync,
  existsSync,
  lstatSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, relative, resolve, sep } from "node:path";

import { SourceError, UsageError } from "./errors.ts";
import {
  PLACEHOLDER_TEAM,
  checkAppId,
  checkDisplayName,
  checkProjectName,
  checkTeamId,
  defaultAppId,
  displayNameFrom,
} from "./names.ts";
import {
  type ProjectEntry,
  type Registry,
  addonClosure,
  blueprints,
  contractPath,
  loadRegistry,
} from "./registry.ts";
import {
  GITIGNORE,
  type TemplateValues,
  agents,
  makefile,
  readme,
  releasing,
  translating,
} from "./templates.ts";

export const PROVENANCE_FILE = "blueprints.json";

/** Names never copied from the source, wherever they appear. */
const SKIPPED_NAMES = new Set([".godot", ".cache", ".DS_Store", "__pycache__", "node_modules"]);
/** Source files replaced by generated ones. */
/** A blueprint has two Android presets: one makes APKs, one the app bundle. */
const ANDROID_PRESETS = 2;
const REPLACED_AT_ROOT = new Set(["README.md"]);
const LFS_POINTER = "version https://git-lfs.github.com/spec/";
const ROOT_FILES = [".godot-version", ".gitattributes", "gdlintrc"];
const SMOKE_SCRIPTS = ["ios_simulator_smoke.sh", "android_emulator_smoke.sh"].map((file) =>
  join("infra", "testing", file),
);

export interface InitOptions {
  /** Absolute path of the blueprints repository to copy from. */
  source: string;
  /** Project and directory name. */
  name: string;
  blueprint: string;
  /** Existing directory the project directory is created in. */
  output: string;
  appId?: string | undefined;
  displayName?: string | undefined;
  iosTeam?: string | undefined;
  /** Optional modules to include; each must be one the blueprint offers. */
  with?: string[] | undefined;
  generatorVersion: string;
  /** Clock for the provenance record; injected so tests can fix it. */
  now?: (() => Date) | undefined;
}

export interface InitResult {
  destination: string;
  displayName: string;
  appId: string;
  iosTeam: string;
  addons: string[];
  /** The optional modules that were asked for, sorted. */
  options: string[];
  fileCount: number;
}

/**
 * Creates an independent project from a registered blueprint. Nothing is
 * written unless every input is valid and the registry has no problems. A
 * destination this call created is removed again if copying fails.
 */
export function initProject(options: InitOptions): InitResult {
  const name = checkProjectName(options.name);
  const appId = checkAppId(options.appId ?? defaultAppId(name));
  const displayName = checkDisplayName(options.displayName ?? displayNameFrom(name));
  const iosTeam = checkTeamId(options.iosTeam);

  const { registry, problems } = loadRegistry(options.source);
  if (problems.length > 0) {
    throw new SourceError(
      `The source repository has ${problems.length} registry problem(s); run 'check'.\n` +
        problems.map((problem) => `  ${problem}`).join("\n"),
    );
  }
  const blueprint = blueprints(registry).find((entry) => entry.id === options.blueprint);
  if (blueprint === undefined) {
    const known = blueprints(registry)
      .map((entry) => entry.id)
      .join(", ");
    throw new UsageError(`There is no blueprint '${options.blueprint}'. Available: ${known}.`);
  }

  const output = resolve(options.output);
  if (!existsSync(output) || !statSync(output).isDirectory()) {
    throw new UsageError(`The output directory ${output} does not exist.`);
  }
  const destination = join(output, name);
  if (existsSync(destination)) {
    throw new UsageError(`${destination} already exists. Choose another name or output directory.`);
  }
  if (isInside(destination, registry.root)) {
    throw new UsageError(
      "The output directory is inside the blueprints repository. Generate somewhere else.",
    );
  }

  const wanted = [...new Set(options.with ?? [])].sort();
  for (const option of wanted) {
    if (!blueprint.options.includes(option)) {
      const offered =
        blueprint.options.length > 0
          ? `It offers: ${[...blueprint.options].sort().join(", ")}.`
          : "It offers none.";
      throw new UsageError(`Blueprint '${blueprint.id}' has no option '${option}'. ${offered}`);
    }
  }

  const addons = addonClosure(registry, [...blueprint.addons, ...wanted]);
  mkdirSync(destination);
  try {
    const written = new Written(destination);
    copyBlueprint(registry, blueprint, written);
    for (const id of addons) {
      const addon = registry.addons.get(id);
      if (addon === undefined) throw new SourceError(`Addon '${id}' is not registered.`);
      copyTree(join(registry.root, addon.path), join("addons", id), written, new Set());
      written.text(
        join("contracts", "behavior", `${id}.md`),
        portableContract(readFileSync(contractPath(registry.root, id), "utf8")),
      );
    }
    written.text(
      join("contracts", "behavior", `${blueprint.id}.md`),
      portableContract(readFileSync(contractPath(registry.root, blueprint.id), "utf8")),
    );
    for (const file of ROOT_FILES) {
      written.copy(join(registry.root, file), file);
    }
    for (const script of SMOKE_SCRIPTS) {
      written.copy(join(registry.root, script), script);
      chmodSync(join(destination, script), 0o755);
    }

    written.rewrite("project.godot", [[/^config\/name=".*"$/m, `config/name="${displayName}"`]]);
    written.rewrite("export_presets.cfg", [
      [/^package\/unique_name=".*"$/m, `package/unique_name="${appId}"`, ANDROID_PRESETS],
      [/^package\/name=".*"$/m, `package/name="${displayName}"`, ANDROID_PRESETS],
      [/^application\/bundle_identifier=".*"$/m, `application/bundle_identifier="${appId}"`],
      [/^application\/app_store_team_id=".*"$/m, `application/app_store_team_id="${iosTeam}"`],
    ]);

    const source = sourceState(registry.root);
    const values: TemplateValues = {
      name,
      displayName,
      appId,
      teamIsPlaceholder: iosTeam === PLACEHOLDER_TEAM,
      blueprintId: blueprint.id,
      blueprintName: blueprint.name,
      blueprintSummary: blueprint.summary,
      addons,
      options: wanted,
      godot: registry.engine.godot,
      generatorVersion: options.generatorVersion,
      sourceRevision: source.revision,
    };
    written.text("README.md", readme(values));
    written.text("AGENTS.md", agents(values));
    written.text("RELEASING.md", releasing(values));
    written.text("TRANSLATING.md", translating(values));
    written.text("Makefile", makefile(values));
    written.text(".gitignore", GITIGNORE);

    const provenance = {
      schemaVersion: 1,
      generatorVersion: options.generatorVersion,
      name,
      displayName,
      appId,
      iosTeam: iosTeam === PLACEHOLDER_TEAM ? "" : iosTeam,
      blueprint: blueprint.id,
      addons,
      options: wanted,
      engine: registry.engine,
      createdAt: (options.now ?? (() => new Date()))().toISOString(),
      source: {
        revision: source.revision,
        dirty: source.dirty,
        fileCount: written.count,
        contentSha256: written.digest(),
      },
    };
    writeFileSync(
      join(destination, PROVENANCE_FILE),
      `${JSON.stringify(provenance, null, 2)}\n`,
    );
    return {
      destination,
      displayName,
      appId,
      iosTeam,
      addons,
      options: wanted,
      fileCount: written.count,
    };
  } catch (error) {
    rmSync(destination, { recursive: true, force: true });
    throw error;
  }
}

/** Tracks every file written so the result can be counted and hashed. */
class Written {
  readonly #root: string;
  readonly #hashes = new Map<string, string>();

  constructor(root: string) {
    this.#root = root;
  }

  get count(): number {
    return this.#hashes.size;
  }

  copy(from: string, to: string): void {
    if (!existsSync(from)) throw new SourceError(`Expected source file is missing: ${from}`);
    const content = readFileSync(from);
    if (content.subarray(0, LFS_POINTER.length).toString("utf8") === LFS_POINTER) {
      throw new SourceError(
        `${from} is a Git LFS pointer, not the real file. Run 'git lfs pull' in the source repository.`,
      );
    }
    this.#write(to, content);
  }

  text(to: string, content: string): void {
    this.#write(to, Buffer.from(content, "utf8"));
  }

  /**
   * Applies replacements to a written file. Each pattern must match once,
   * or as many times as its third entry says: every match is replaced.
   */
  rewrite(to: string, replacements: Array<[RegExp, string] | [RegExp, string, number]>): void {
    const path = join(this.#root, to);
    if (!existsSync(path)) throw new SourceError(`The blueprint has no ${to} to set identity in.`);
    let content = readFileSync(path, "utf8");
    for (const [pattern, replacement, expected = 1] of replacements) {
      const global = new RegExp(pattern.source, `${pattern.flags.replace("g", "")}g`);
      const matches = content.match(global)?.length ?? 0;
      if (matches !== expected) {
        throw new SourceError(
          `${to}: expected ${expected} line(s) matching ${pattern.source}, found ${matches}.`,
        );
      }
      content = content.replace(global, () => replacement);
    }
    this.#write(to, Buffer.from(content, "utf8"));
  }

  /** A digest of every written path and its content, in path order. */
  digest(): string {
    const hash = createHash("sha256");
    for (const path of [...this.#hashes.keys()].sort()) {
      hash.update(`${path}\0${this.#hashes.get(path) as string}\n`);
    }
    return hash.digest("hex");
  }

  #write(to: string, content: Buffer): void {
    const path = join(this.#root, to);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
    this.#hashes.set(to.split(sep).join("/"), createHash("sha256").update(content).digest("hex"));
  }
}

function copyBlueprint(registry: Registry, blueprint: ProjectEntry, written: Written): void {
  const root = join(registry.root, blueprint.path);
  // The blueprint's addons directory holds only links into the source
  // repository; real copies are written separately.
  const addonsDirectory = join(root, "addons");
  if (existsSync(addonsDirectory)) {
    for (const entry of readdirSync(addonsDirectory)) {
      if (SKIPPED_NAMES.has(entry)) continue;
      if (!lstatSync(join(addonsDirectory, entry)).isSymbolicLink()) {
        throw new SourceError(
          `${blueprint.path}/addons/${entry} is not a link to a registered addon.`,
        );
      }
    }
  }
  copyTree(root, "", written, new Set(["addons", ...REPLACED_AT_ROOT]));
}

/** Copies a directory. `skipAtTop` names are left out at the first level only. */
function copyTree(from: string, to: string, written: Written, skipAtTop: Set<string>): void {
  for (const entry of readdirSync(from).sort()) {
    if (SKIPPED_NAMES.has(entry) || skipAtTop.has(entry)) continue;
    const source = join(from, entry);
    const stats = lstatSync(source);
    if (stats.isSymbolicLink()) {
      throw new SourceError(`${source} is a symbolic link; generated projects contain none.`);
    }
    if (stats.isDirectory()) {
      copyTree(source, join(to, entry), written, new Set());
    } else if (stats.isFile()) {
      written.copy(source, join(to, entry));
    }
  }
}

/**
 * Contracts open with a status paragraph about the source repository: where
 * the code lives there and what was observed there. That paragraph is left
 * out of a generated project, where neither is true.
 */
export function portableContract(markdown: string): string {
  const paragraphs = markdown.split(/\n{2,}/);
  return `${paragraphs.filter((paragraph) => !paragraph.startsWith("Status:")).join("\n\n").trimEnd()}\n`;
}

function sourceState(root: string): { revision: string; dirty: boolean } {
  try {
    const run = (args: string[]): string =>
      execFileSync("git", ["-C", root, ...args], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    return { revision: run(["rev-parse", "HEAD"]), dirty: run(["status", "--porcelain"]) !== "" };
  } catch {
    return { revision: "", dirty: false };
  }
}

function isInside(path: string, parent: string): boolean {
  const offset = relative(resolve(parent), resolve(path));
  return offset === "" || (!offset.startsWith("..") && !offset.startsWith(sep));
}
