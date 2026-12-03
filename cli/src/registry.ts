import { existsSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";

import { SourceError } from "./errors.ts";

export const REGISTRY_FILE = "blueprints.starters.json";

export interface AddonEntry {
  id: string;
  layer: string;
  path: string;
  requires: string[];
}

export interface ProjectEntry {
  id: string;
  kind: string;
  path: string;
  addons: string[];
  /** Optional modules a generated copy may ask for with --with. */
  options: string[];
  name: string;
  summary: string;
}

export interface Registry {
  /** Absolute path of the source repository. */
  root: string;
  engine: { godot: string; renderer: string };
  addons: Map<string, AddonEntry>;
  projects: ProjectEntry[];
}

export interface LoadedRegistry {
  registry: Registry;
  /** Everything wrong with the registry and the files it points at. */
  problems: string[];
}

const ID_PATTERN = /^[a-z][a-z0-9-]*$/;
/** The layer of an addon that a game takes only when asked to. */
export const MODULE_LAYER = "module";

/**
 * Reads the registry and checks it against the files on disk. Problems are
 * collected, not thrown, so `check` can report all of them at once. Throws
 * only when there is no readable registry to describe.
 */
export function loadRegistry(root: string): LoadedRegistry {
  const file = join(root, REGISTRY_FILE);
  if (!existsSync(file)) {
    throw new SourceError(`${root} is not a blueprints repository: no ${REGISTRY_FILE}.`);
  }
  let data: unknown;
  try {
    data = JSON.parse(readFileSync(file, "utf8"));
  } catch (error) {
    throw new SourceError(`${REGISTRY_FILE} is not valid JSON: ${(error as Error).message}`);
  }
  if (!isRecord(data)) {
    throw new SourceError(`${REGISTRY_FILE} must contain an object.`);
  }

  const problems: string[] = [];
  const engine = isRecord(data["engine"]) ? data["engine"] : {};
  const registry: Registry = {
    root,
    engine: {
      godot: text(engine["godot"], "engine.godot", problems),
      renderer: text(engine["renderer"], "engine.renderer", problems),
    },
    addons: new Map(),
    projects: [],
  };

  for (const [index, entry] of list(data["addons"], "addons", problems).entries()) {
    const where = `addons[${index}]`;
    if (!isRecord(entry)) {
      problems.push(`${where} must be an object`);
      continue;
    }
    const addon: AddonEntry = {
      id: identifier(entry["id"], `${where}.id`, problems),
      layer: text(entry["layer"], `${where}.layer`, problems),
      path: text(entry["path"], `${where}.path`, problems),
      requires: strings(entry["requires"], `${where}.requires`, problems),
    };
    if (registry.addons.has(addon.id)) {
      problems.push(`addon '${addon.id}' is registered twice`);
      continue;
    }
    registry.addons.set(addon.id, addon);
    if (addon.path && !isDirectory(join(root, addon.path))) {
      problems.push(`addon '${addon.id}': ${addon.path} is not a directory`);
    }
    if (addon.id && !existsSync(contractPath(root, addon.id))) {
      problems.push(`addon '${addon.id}' has no contract at contracts/behavior/${addon.id}.md`);
    }
  }
  for (const addon of registry.addons.values()) {
    for (const needed of addon.requires) {
      if (!registry.addons.has(needed)) {
        problems.push(`addon '${addon.id}' requires unregistered addon '${needed}'`);
      }
    }
  }

  const seen = new Set<string>();
  for (const [index, entry] of list(data["projects"], "projects", problems).entries()) {
    const where = `projects[${index}]`;
    if (!isRecord(entry)) {
      problems.push(`${where} must be an object`);
      continue;
    }
    const project: ProjectEntry = {
      id: identifier(entry["id"], `${where}.id`, problems),
      kind: text(entry["kind"], `${where}.kind`, problems),
      path: text(entry["path"], `${where}.path`, problems),
      addons: strings(entry["addons"], `${where}.addons`, problems),
      options:
        entry["options"] === undefined
          ? []
          : strings(entry["options"], `${where}.options`, problems),
      name: typeof entry["name"] === "string" ? entry["name"] : "",
      summary: typeof entry["summary"] === "string" ? entry["summary"] : "",
    };
    if (seen.has(project.id)) {
      problems.push(`project '${project.id}' is registered twice`);
      continue;
    }
    seen.add(project.id);
    registry.projects.push(project);
    if (project.path && !existsSync(join(root, project.path, "project.godot"))) {
      problems.push(`project '${project.id}': no project.godot in ${project.path}`);
    }
    for (const addon of project.addons) {
      if (!registry.addons.has(addon)) {
        problems.push(`project '${project.id}' uses unregistered addon '${addon}'`);
      }
    }
    for (const option of project.options) {
      const addon = registry.addons.get(option);
      if (addon === undefined) {
        problems.push(`project '${project.id}' offers unregistered option '${option}'`);
      } else if (addon.layer !== MODULE_LAYER) {
        problems.push(
          `project '${project.id}' offers '${option}' as an option, but it is not a module`,
        );
      }
    }
    if (project.kind === "blueprint") {
      if (!project.name) problems.push(`blueprint '${project.id}' needs a name`);
      if (!project.summary) problems.push(`blueprint '${project.id}' needs a summary`);
      if (project.id && !existsSync(contractPath(root, project.id))) {
        problems.push(
          `blueprint '${project.id}' has no contract at contracts/behavior/${project.id}.md`,
        );
      }
    }
  }
  return { registry, problems };
}

export function blueprints(registry: Registry): ProjectEntry[] {
  return registry.projects.filter((project) => project.kind === "blueprint");
}

/** The given addons plus everything they require, sorted by id. */
export function addonClosure(registry: Registry, ids: readonly string[]): string[] {
  const found = new Set<string>();
  const pending = [...ids];
  while (pending.length > 0) {
    const id = pending.pop() as string;
    const addon = registry.addons.get(id);
    if (found.has(id) || addon === undefined) continue;
    found.add(id);
    pending.push(...addon.requires);
  }
  return [...found].sort();
}

export function contractPath(root: string, id: string): string {
  return join(root, "contracts", "behavior", `${id}.md`);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isDirectory(path: string): boolean {
  return existsSync(path) && statSync(path).isDirectory();
}

function text(value: unknown, where: string, problems: string[]): string {
  if (typeof value === "string" && value.length > 0) return value;
  problems.push(`${where} must be a non-empty string`);
  return "";
}

function identifier(value: unknown, where: string, problems: string[]): string {
  const id = text(value, where, problems);
  if (id && !ID_PATTERN.test(id)) {
    problems.push(`${where} '${id}' must be lowercase letters, digits and hyphens`);
  }
  return id;
}

function list(value: unknown, where: string, problems: string[]): unknown[] {
  if (Array.isArray(value)) return value;
  problems.push(`${where} must be a list`);
  return [];
}

function strings(value: unknown, where: string, problems: string[]): string[] {
  const items = list(value, where, problems);
  if (items.every((item) => typeof item === "string")) return items as string[];
  problems.push(`${where} must contain only strings`);
  return [];
}
