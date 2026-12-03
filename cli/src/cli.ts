#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { SourceError, UsageError } from "./errors.ts";
import { initProject } from "./generate.ts";
import { addonClosure, blueprints, loadRegistry } from "./registry.ts";

const HERE = dirname(fileURLToPath(import.meta.url));
const DEFAULT_SOURCE = resolve(HERE, "..", "..");

const HELP = `Usage: blueprints <command> [options]

Commands:
  list                      show the blueprints and addons that can be generated
  check                     report problems in the registry and the files it names
  init <name>               create an independent game project from a blueprint

Options for init:
  --blueprint <id>          which blueprint to start from (required unless only one exists)
  --app-id <id>             iOS bundle ID and Android package (default com.example.<name>)
  --display-name <text>     name shown to players (default: the name in title case)
  --ios-team <id>           Apple team ID; a placeholder is written when omitted
  --with <module>           include an optional module the blueprint offers; repeat it,
                            or separate several with commas
  --output <dir>            existing directory to create the project in (default: here)

Options for every command:
  --source <dir>            blueprints repository to read (default: this checkout)
  --help                    show this text
  --version                 show the generator version
`;

function version(): string {
  const manifest: unknown = JSON.parse(readFileSync(join(HERE, "..", "package.json"), "utf8"));
  return (manifest as { version: string }).version;
}

export function main(argv: string[], print: (line: string) => void = console.log): number {
  const { values, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    options: {
      source: { type: "string" },
      blueprint: { type: "string" },
      "app-id": { type: "string" },
      "display-name": { type: "string" },
      "ios-team": { type: "string" },
      with: { type: "string", multiple: true },
      output: { type: "string" },
      help: { type: "boolean" },
      version: { type: "boolean" },
    },
  });
  if (values.version) {
    print(version());
    return 0;
  }
  const [command, ...rest] = positionals;
  if (values.help || command === undefined) {
    print(HELP);
    return command === undefined && !values.help ? 2 : 0;
  }
  const source = resolve(values.source ?? DEFAULT_SOURCE);

  switch (command) {
    case "list": {
      const { registry } = loadRegistry(source);
      print(`Godot ${registry.engine.godot}, ${registry.engine.renderer} renderer`);
      print("");
      print("Blueprints:");
      const available = blueprints(registry);
      if (available.length === 0) print("  (none)");
      for (const blueprint of available) {
        print(`  ${blueprint.id}  ${blueprint.summary}`);
        print(`    addons: ${addonClosure(registry, blueprint.addons).join(", ")}`);
        if (blueprint.options.length > 0) {
          print(`    options: ${[...blueprint.options].sort().join(", ")}`);
        }
      }
      print("");
      print("Addons:");
      for (const addon of [...registry.addons.values()].sort((a, b) => a.id.localeCompare(b.id))) {
        print(`  ${addon.id}  (${addon.layer})`);
      }
      return 0;
    }
    case "check": {
      const { registry, problems } = loadRegistry(source);
      for (const problem of problems) print(`problem  ${problem}`);
      if (problems.length > 0) return 1;
      print(
        `ok: ${blueprints(registry).length} blueprint(s), ${registry.addons.size} addon(s), ` +
          `${registry.projects.length} project(s)`,
      );
      return 0;
    }
    case "init": {
      const [name, ...extra] = rest;
      if (name === undefined || extra.length > 0) {
        throw new UsageError("init takes exactly one project name.");
      }
      let blueprint = values.blueprint;
      if (blueprint === undefined) {
        const available = blueprints(loadRegistry(source).registry);
        if (available.length !== 1 || available[0] === undefined) {
          throw new UsageError(
            `Choose one with --blueprint: ${available.map((entry) => entry.id).join(", ")}.`,
          );
        }
        blueprint = available[0].id;
      }
      const result = initProject({
        source,
        name,
        blueprint,
        output: values.output ?? process.cwd(),
        appId: values["app-id"],
        displayName: values["display-name"],
        iosTeam: values["ios-team"],
        with: (values.with ?? [])
          .flatMap((given) => given.split(","))
          .map((given) => given.trim())
          .filter((given) => given.length > 0),
        generatorVersion: version(),
      });
      print(`Created ${result.destination}`);
      print(`  blueprint     ${blueprint}`);
      print(`  display name  ${result.displayName}`);
      print(`  app ID        ${result.appId}`);
      print(`  addons        ${result.addons.join(", ")}`);
      if (result.options.length > 0) print(`  options       ${result.options.join(", ")}`);
      print(`  files         ${result.fileCount}`);
      print("");
      print(`Next: cd ${result.destination} && make test && make run`);
      return 0;
    }
    default:
      throw new UsageError(`Unknown command '${command}'. Run with --help.`);
  }
}

if (process.argv[1] !== undefined && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    if (error instanceof UsageError) {
      console.error(error.message);
      process.exitCode = 2;
    } else if (error instanceof SourceError) {
      console.error(error.message);
      process.exitCode = 1;
    } else if (error instanceof TypeError && "code" in error) {
      // parseArgs reports unknown or malformed options this way.
      console.error(error.message);
      process.exitCode = 2;
    } else {
      throw error;
    }
  }
}
