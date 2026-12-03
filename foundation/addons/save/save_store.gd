class_name SaveStore
extends RefCounted
## Versioned save files in named slots, as JSON under user://.
##
## A write never leaves a half-written file in place, the previous good save
## is kept as a backup, and a save that cannot be read is set aside, never
## deleted. Older saves are brought up to date by migration steps the game
## registers. The contract is contracts/behavior/save.md.

const FORMAT := "blueprints-save"
const DEFAULT_DIRECTORY := "user://saves"
const MAX_BYTES := 4 * 1024 * 1024
const MAX_SLOT_LENGTH := 32

var _version: int
var _directory: String
var _migrations: Dictionary = {}


## [param current_version] is the version this build writes, at least 1.
func _init(current_version: int = 1, directory: String = DEFAULT_DIRECTORY) -> void:
	_version = maxi(current_version, 1)
	_directory = directory.trim_suffix("/")


## Registers the step that turns data saved at [param from_version] into the
## next version. [param step] takes a Dictionary and returns a Dictionary.
func add_migration(from_version: int, step: Callable) -> void:
	_migrations[from_version] = step


## True when the slot has a save or a backup, readable or not.
func has(slot: StringName) -> bool:
	if not _is_slot(slot):
		return false
	return FileAccess.file_exists(_path(slot)) or FileAccess.file_exists(_backup_path(slot))


## Saves [param data] at the current version. The data must be made of JSON
## values: dictionaries with string keys, arrays, strings, numbers, booleans
## and null. On failure the previous save is left as it was.
func write(slot: StringName, data: Dictionary) -> Outcome:
	if not _is_slot(slot):
		return _invalid_slot(slot)
	var text := JSON.stringify({"format": FORMAT, "version": _version, "data": data})
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return Outcome.failure(&"save_too_large", "The save is larger than %d bytes." % MAX_BYTES)
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return Outcome.failure(&"save_failed", "Could not create %s." % _directory)

	var temporary := _directory.path_join("%s.tmp" % slot)
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return Outcome.failure(&"save_failed", "Could not open %s for writing." % temporary)
	file.store_string(text)
	var write_error := file.get_error()
	file.close()
	# Read the new file back before it replaces anything.
	if write_error != OK or _load(temporary).is_failure():
		DirAccess.remove_absolute(temporary)
		return Outcome.failure(&"save_failed", "The new save could not be written completely.")

	var primary := _path(slot)
	if FileAccess.file_exists(primary):
		var previous := _load(primary)
		if previous.is_ok() or previous.code() == &"save_newer":
			DirAccess.copy_absolute(primary, _backup_path(slot))
		else:
			DirAccess.rename_absolute(primary, _corrupt_path(slot))
	if DirAccess.rename_absolute(temporary, primary) != OK:
		DirAccess.remove_absolute(temporary)
		return Outcome.failure(&"save_failed", "Could not move the new save into place.")
	return Outcome.success()


## Loads a slot and migrates it to the current version. The value is
## {"data": Dictionary, "saved_version": int, "from_backup": bool}. When the
## save is unreadable and its backup is not, the backup is returned.
func read(slot: StringName) -> Outcome:
	if not _is_slot(slot):
		return _invalid_slot(slot)
	var primary := _path(slot)
	var backup := _backup_path(slot)
	if not (FileAccess.file_exists(primary) or FileAccess.file_exists(backup)):
		return Outcome.failure(&"save_missing", "There is no save in slot '%s'." % slot)

	var from_backup := false
	var loaded := _load(primary)
	if loaded.is_failure() and loaded.code() != &"save_newer":
		var recovered := _load(backup)
		if recovered.is_ok():
			loaded = recovered
			from_backup = true
	if loaded.is_failure():
		return loaded

	var saved_version: int = loaded.value()["version"]
	var data: Dictionary = loaded.value()["data"]
	var version := saved_version
	while version < _version:
		if not _migrations.has(version):
			return Outcome.failure(
				&"migration_missing",
				"No migration from save version %d." % version,
				{"version": version}
			)
		var migrated: Variant = (_migrations[version] as Callable).call(data.duplicate(true))
		if not (migrated is Dictionary):
			return Outcome.failure(
				&"migration_failed",
				"The migration from save version %d did not produce a save." % version,
				{"version": version}
			)
		data = migrated
		version += 1
	return Outcome.success(
		{"data": data, "saved_version": saved_version, "from_backup": from_backup}
	)


## Removes a slot's save and backup. A file set aside as unreadable is kept.
func erase(slot: StringName) -> Outcome:
	if not _is_slot(slot):
		return _invalid_slot(slot)
	for path: String in [_path(slot), _backup_path(slot)]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			return Outcome.failure(&"save_failed", "Could not remove %s." % path)
	return Outcome.success()


## Reads and checks one file. The value is {"version": int, "data": Dictionary}.
func _load(path: String) -> Outcome:
	if not FileAccess.file_exists(path):
		return Outcome.failure(&"save_unreadable", "%s does not exist." % path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return Outcome.failure(&"save_unreadable", "%s cannot be opened or is too large." % path)
	var text := file.get_as_text()
	file.close()
	# JSON.parse_string reports bad input to the engine log; an instance does not.
	var parser := JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return Outcome.failure(&"save_unreadable", "%s is not a save file." % path)
	var envelope: Dictionary = parser.data
	var version: Variant = envelope.get("version")
	var data: Variant = envelope.get("data")
	var version_is_whole: bool = (
		version is float and is_finite(version) and version == floorf(version) and version >= 1.0
	)
	if envelope.get("format") != FORMAT or not version_is_whole or not (data is Dictionary):
		return Outcome.failure(&"save_unreadable", "%s is not a save file." % path)
	if int(version) > _version:
		return Outcome.failure(
			&"save_newer",
			"The save was made by a newer version of the game.",
			{"version": int(version)}
		)
	return Outcome.success({"version": int(version), "data": data})


## Slot names are 1 to 32 lowercase letters, digits, hyphens and underscores,
## so a name can never leave the save directory.
func _is_slot(slot: StringName) -> bool:
	var text := String(slot)
	if text.is_empty() or text.length() > MAX_SLOT_LENGTH:
		return false
	for index in text.length():
		var character := text.unicode_at(index)
		var is_lower := character >= 97 and character <= 122
		var is_digit := character >= 48 and character <= 57
		if not (is_lower or is_digit or character == 45 or character == 95):
			return false
	return true


func _invalid_slot(slot: StringName) -> Outcome:
	return Outcome.failure(&"invalid_slot", "'%s' is not a usable save slot name." % slot)


func _path(slot: StringName) -> String:
	return _directory.path_join("%s.json" % slot)


func _backup_path(slot: StringName) -> String:
	return _directory.path_join("%s.bak.json" % slot)


func _corrupt_path(slot: StringName) -> String:
	return _directory.path_join("%s.corrupt.json" % slot)
