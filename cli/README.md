# Blueprints CLI

Creates an independent game project from a registered blueprint. The promised
behavior is in [the generator contract](../contracts/behavior/generator.md).

## Requirements

Node 24 or newer. It runs the TypeScript sources directly, so there is no
build step. With nvm, `nvm use` in this directory selects the right version.

## Use

Run it through the wrapper at the repository root:

```sh
bin/blueprints list
bin/blueprints check
bin/blueprints init island-town --output ~/games
bin/blueprints init island-town --blueprint placement-builder \
  --app-id dev.studio.islandtown --display-name "Island Town" \
  --ios-team AB12CD34EF --output ~/games
```

`init` writes `<output>/<name>/`. The output directory must exist, the project
directory must not, and neither may be inside this repository.

| Option | Default |
| --- | --- |
| `--blueprint` | The only blueprint, when there is exactly one |
| `--app-id` | `com.example.<name without hyphens>` |
| `--with` | No optional modules. Give one the blueprint offers, such as `analytics`; repeat it or separate several with commas. `list` shows what each blueprint offers |
| `--display-name` | The name in title case |
| `--ios-team` | The placeholder `REPLACE_TEAM_ID` |
| `--output` | The current directory |
| `--source` | This checkout |

## Develop

```sh
pnpm install
pnpm run check   # typecheck
pnpm run test    # unit tests, including a generation from this repository
```

From the repository root, `make cli-test` runs both, and `make acceptance`
generates a project outside the checkout and runs its tests, lint and Android
export.

## Layout

```text
src/cli.ts        argument parsing and the three commands
src/registry.ts   reading and checking blueprints.starters.json
src/names.ts      rules for names, app IDs and team IDs
src/generate.ts   copying, identity and the provenance record
src/templates.ts  the README, Makefile and other files written into a project
test/             unit tests and a fixture repository
```
