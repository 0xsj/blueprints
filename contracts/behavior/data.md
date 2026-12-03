# Data

Status: implemented in `foundation/addons/data`. Checked by headless tests
under Godot 4.7.2 on 2026-11-24, and by the placement builder, whose content
file is read through it.

`DefinitionReader` reads game content that has already been parsed from JSON,
checks every value, and collects every problem it finds. It depends on the
kernel for `Outcome`.

## Loading

`load_json(path)` returns the file's top-level object.

- A file that does not exist fails with `definitions_missing`.
- Text that is not valid JSON fails with `definitions_invalid` and a message
  naming the line. Nothing is written to the engine's error log.
- A top level that is not an object fails with `definitions_invalid`.

## Reading values

Every read takes the object to read from, a key, and a description of where
that object sits, such as `buildings[2]`.

| Read | Accepts |
| --- | --- |
| `text` | A non-empty string |
| `whole` | A whole number inside a given range; 3.0 counts, 3.5 does not |
| `number` | A finite number inside a given range |
| `flag` | True or false |
| `color` | A hex colour string |
| `choice` | One of a given list of strings |
| `list` | A list, non-empty unless empty is allowed |
| `object` | An object |
| `entry` | A list item that must itself be an object |

- A value that is present but unusable adds one problem and the read returns
  its fallback, so reading continues and later problems are found too.
- A missing key adds a problem only when the read is required. `flag` and
  `color` are optional unless stated; the others are required unless stated.
- Text that looks like a number is not a number, and true is not 1.
- Nothing is repaired: an out-of-range value is a problem, never clamped.
- `problem(where, message)` records a problem from the caller's own checks,
  such as a reference to something that does not exist.

## Result

`outcome(value)` returns the value when there are no problems. Otherwise it
fails with `definitions_invalid`, a message giving the number of problems, and
every problem in the details, each prefixed with where it was found.

## Not provided

- Schemas written as data, and generated documentation for content files.
- Formats other than JSON, and Godot resource files.
- Reloading content while the game runs.
- Cross-file references and localisation of content text.
