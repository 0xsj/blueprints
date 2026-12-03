# Save

Status: implemented in `foundation/addons/save`. Checked by headless tests
under Godot 4.7.2 on macOS on 2026-11-24, and by a catalog screen driven with
synthesised touches.

`SaveStore` keeps versioned save data in named slots as JSON files, by default
under `user://saves`. It depends on the kernel for `Outcome`. It is the one
place game data touches files; rules hand it plain dictionaries.

## Slots

A slot name is 1 to 32 lowercase letters, digits, hyphens and underscores.
Any other name is refused with `invalid_slot` by every operation, so a name
can never point outside the save directory. Slots are independent.

## Writing

`write(slot, data)` stores the data with the store's current version.

- The new file is written beside the save, read back and checked, and only
  then moved into place. A failed write leaves the previous save untouched.
- When a readable save is replaced, it first becomes the backup. A save from a
  newer version of the game is kept as the backup in the same way.
- When the file being replaced cannot be read, it is renamed to
  `<slot>.corrupt.json` and kept. It never becomes the backup.
- Data larger than 4 MiB is refused with `save_too_large`.
- File-system failures are reported as `save_failed`.

The data must consist of JSON values. Other values are converted to text by
the engine without an error, so the caller is responsible for this.

## Reading

`read(slot)` returns `{"data", "saved_version", "from_backup"}`.

| Code | When |
| --- | --- |
| `save_missing` | The slot has neither a save nor a backup |
| `save_unreadable` | The save is not valid, and neither is the backup |
| `save_newer` | The save was written by a later version than this store's |
| `migration_missing` | No step is registered for a version on the way up |
| `migration_failed` | A step returned something other than a dictionary |

- When the save cannot be read but the backup can, the backup is returned and
  `from_backup` is true.
- A newer save is refused even when an older backup exists: it is a valid
  save, and loading the backup would silently discard it.
- A save is valid when it is a JSON object with this store's format marker, a
  whole version of at least 1, and an object of data.
- Reading never changes a file. Migrated data reaches disk on the next write.
- JSON has one number type: every number comes back as a float, and whole
  numbers beyond 2^53 lose precision. Store such values as text.

## Migration

`add_migration(from_version, step)` registers the step from one version to the
next. On read, steps run in order from the saved version to the current one,
each receiving a copy of the data and returning the new data.

## Erasing

`erase(slot)` removes the save and its backup. Erasing an empty slot succeeds.
A file set aside as unreadable is left in place.

## Not provided

- Listing slots, save metadata such as time played, and thumbnails.
- Encryption, tamper detection and compression.
- Cloud sync.
- Protection against two stores writing the same slot at once.
- Writing off the main thread.
