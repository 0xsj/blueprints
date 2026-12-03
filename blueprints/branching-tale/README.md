# Branching tale

A blueprint for narrative choice games: a story told in passages, each
with a few choices, where what was done earlier opens and shuts what can
be done later, and there are several endings to find. The story here is a
short one, Signal fire, in twenty passages with six endings. The promised
behavior is in [the contract](../../contracts/behavior/branching-tale.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/branching-tale
make test PROJECT=blueprints/branching-tale
```

## Layout

```text
rules/     the game, with no nodes: definitions, a reading, the explorer, progress
game/      the scene: the sets and the people in them, the panel of words
data/      story.json, the whole story
tests/     headless tests for the rules and the scene
tools/     the automatic reader for `make balance`, and the icon
addons/    links to the foundation addons the game uses
```

## Making it your own

- **The story:** all of it is `data/story.json`. A passage has an `id`,
  its `text`, a `scene` and a `mood` to set it in, the `cast` standing
  there, and `choices`. A choice has its `text`, the passage it leads
  `to`, and optionally `if`, conditions that must hold for it to be
  offered, and `do`, what taking it changes. A passage with an `ending`,
  which is the ending's title, has no choices.
- **Conditions and effects:** flags and numbers. `{"flag": "x"}` and
  `{"without": "x"}` ask about a flag; `{"stat": "fuel", "at_least": 2}`
  and `at_most` about a number. `{"set_flag": "x"}`, `{"clear_flag": "x"}`
  and `{"stat": "fuel", "add": 1}` change them. Numbers are declared
  under `stats`, with bounds, and `"shown": false` for one the reader is
  not to see.
- **Checking a story:** the tests read the story every way it can be
  read. They fail if a passage cannot be reached, an ending cannot be
  found, or some reading arrives where every choice is shut, and they
  say which. Run them after every change to the story; a branching story
  is easy to break without noticing.
- **Quotation marks:** write speech with single quotes. A double quote
  has to be escaped in JSON, and the check that a translation only
  translates what the game says then cannot find the text.
- **Scenes and people:** a `scene` is one of the sets built from plain
  shapes in `game/story_view.gd`; add yours to `_build` and to `SCENES`.
  The `cast` are from `PEOPLE` there. A `mood` picks the lighting, from
  `_MOODS` at the top of `game/main.gd`.
- **Translating:** every passage and choice is a line in `locale/es.po`.
  A story is the hardest thing here to translate well.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/branching-tale`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the fourteenth passage in the story's list, come to the
shortest way:

```sh
godot --path blueprints/branching-tale -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_passage --arg=13
```

`debug_fresh` shows the first passage with its tip. On a device, a debug
build opens the same way with `--show=debug_passage:13`.
