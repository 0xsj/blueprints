extends TestCase

const DIRECTORY := "user://_test_saves"
const SLOT := &"run"


func _store(version: int = 1) -> SaveStore:
	_clear()
	return SaveStore.new(version, DIRECTORY)


func _clear() -> void:
	var directory := DirAccess.open(DIRECTORY)
	if directory == null:
		return
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(DIRECTORY)


func _write_raw(file_name: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file := FileAccess.open(DIRECTORY.path_join(file_name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _exists(file_name: String) -> bool:
	return FileAccess.file_exists(DIRECTORY.path_join(file_name))


func test_round_trip() -> void:
	var store := _store()
	var data := {"score": 12, "name": "Island", "cells": [1, 2, 3], "nested": {"ok": true}}
	check(store.write(SLOT, data).is_ok(), "write succeeds")
	check(store.has(SLOT), "slot exists")
	var loaded := store.read(SLOT)
	check(loaded.is_ok(), "read succeeds")
	var value: Dictionary = loaded.value()
	check_eq(value["saved_version"], 1)
	check_eq(value["from_backup"], false)
	check_eq(value["data"]["name"], "Island")
	check_eq(value["data"]["nested"], {"ok": true})
	# JSON has one number type, so whole numbers come back as floats.
	check_eq(value["data"]["score"], 12.0)
	check_eq(value["data"]["cells"], [1.0, 2.0, 3.0])
	_clear()


func test_missing_slot() -> void:
	var store := _store()
	check(not store.has(SLOT), "nothing saved yet")
	check_eq(store.read(SLOT).code(), &"save_missing")
	_clear()


func test_slot_names_are_admitted() -> void:
	var store := _store()
	for bad: StringName in [&"", &"../escape", &"Run", &"a b", &"a.b", &"a/b"]:
		check_eq(store.write(bad, {}).code(), &"invalid_slot", "write '%s'" % bad)
		check_eq(store.read(bad).code(), &"invalid_slot", "read '%s'" % bad)
		check_eq(store.erase(bad).code(), &"invalid_slot", "erase '%s'" % bad)
		check(not store.has(bad), "has '%s'" % bad)
	check_eq(store.write(StringName("a".repeat(33)), {}).code(), &"invalid_slot")
	check(store.write(&"slot_2-b", {}).is_ok(), "letters, digits, hyphen and underscore")
	_clear()


func test_second_write_keeps_a_backup() -> void:
	var store := _store()
	store.write(SLOT, {"turn": 1})
	check(not _exists("run.bak.json"), "no backup after the first write")
	store.write(SLOT, {"turn": 2})
	check(_exists("run.bak.json"), "backup after the second write")
	check(not _exists("run.tmp"), "no temporary file is left")
	check_eq(store.read(SLOT).value()["data"]["turn"], 2.0)
	_clear()


func test_unreadable_save_falls_back_to_backup() -> void:
	var store := _store()
	store.write(SLOT, {"turn": 1})
	store.write(SLOT, {"turn": 2})
	_write_raw("run.json", "{ this is not json")
	var loaded := store.read(SLOT)
	check(loaded.is_ok(), "backup is used")
	check_eq(loaded.value()["from_backup"], true)
	check_eq(loaded.value()["data"]["turn"], 1.0)
	_clear()


func test_unreadable_save_without_backup_fails() -> void:
	var store := _store()
	for text: String in [
		"",
		"not json",
		"[1, 2]",
		'{"format": "other", "version": 1, "data": {}}',
		'{"format": "blueprints-save", "version": 1.5, "data": {}}',
		'{"format": "blueprints-save", "version": 0, "data": {}}',
		'{"format": "blueprints-save", "version": 1, "data": []}',
		'{"format": "blueprints-save", "data": {}}',
	]:
		_write_raw("run.json", text)
		check_eq(store.read(SLOT).code(), &"save_unreadable", text)
	check(store.has(SLOT), "an unreadable save still counts as present")
	_clear()


func test_writing_over_an_unreadable_save_sets_it_aside() -> void:
	var store := _store()
	_write_raw("run.json", "damaged")
	check(store.write(SLOT, {"turn": 5}).is_ok(), "write succeeds")
	check(_exists("run.corrupt.json"), "the damaged file is kept")
	check(not _exists("run.bak.json"), "a damaged file never becomes the backup")
	check_eq(store.read(SLOT).value()["data"]["turn"], 5.0)
	_clear()


func test_newer_saves_are_refused_and_kept() -> void:
	var newer := _store(3)
	newer.write(SLOT, {"feature": "future"})
	var older := SaveStore.new(2, DIRECTORY)
	var loaded := older.read(SLOT)
	check_eq(loaded.code(), &"save_newer")
	check_eq(loaded.details(), {"version": 3})
	older.write(SLOT, {"turn": 1})
	var kept := SaveStore.new(3, DIRECTORY)
	_write_raw("run.json", "damaged")
	check_eq(
		kept.read(SLOT).value()["data"]["feature"], "future", "the newer save became the backup"
	)
	_clear()


func test_a_newer_save_is_not_replaced_by_an_older_backup() -> void:
	var store := _store(1)
	store.write(SLOT, {"turn": 1})
	store.write(SLOT, {"turn": 2})
	_write_raw("run.json", '{"format": "blueprints-save", "version": 9, "data": {}}')
	check_eq(store.read(SLOT).code(), &"save_newer")
	_clear()


func test_migrations_run_in_order() -> void:
	var first := _store(1)
	first.write(SLOT, {"points": 4})
	var store := SaveStore.new(3, DIRECTORY)
	store.add_migration(
		1,
		func(data: Dictionary) -> Dictionary:
			data["score"] = data["points"]
			data.erase("points")
			return data
	)
	store.add_migration(
		2,
		func(data: Dictionary) -> Dictionary:
			data["score"] = data["score"] * 10
			return data
	)
	var loaded := store.read(SLOT)
	check(loaded.is_ok(), "migrated")
	check_eq(loaded.value()["saved_version"], 1)
	check_eq(loaded.value()["data"], {"score": 40.0})
	# Reading migrates in memory only; the file changes on the next write.
	check_eq(SaveStore.new(1, DIRECTORY).read(SLOT).value()["data"], {"points": 4.0})
	_clear()


func test_missing_or_failing_migration() -> void:
	var first := _store(1)
	first.write(SLOT, {"points": 4})
	var gap := SaveStore.new(3, DIRECTORY)
	gap.add_migration(2, func(data: Dictionary) -> Dictionary: return data)
	check_eq(gap.read(SLOT).code(), &"migration_missing")
	check_eq(gap.read(SLOT).details(), {"version": 1})
	var broken := SaveStore.new(2, DIRECTORY)
	broken.add_migration(1, func(_data: Dictionary) -> Variant: return null)
	check_eq(broken.read(SLOT).code(), &"migration_failed")
	_clear()


func test_erase_removes_save_and_backup() -> void:
	var store := _store()
	store.write(SLOT, {"turn": 1})
	store.write(SLOT, {"turn": 2})
	check(store.erase(SLOT).is_ok(), "erase succeeds")
	check(not store.has(SLOT), "nothing is left")
	check(store.erase(SLOT).is_ok(), "erasing an empty slot is not an error")
	_clear()


func test_slots_are_independent() -> void:
	var store := _store()
	store.write(&"one", {"value": 1})
	store.write(&"two", {"value": 2})
	store.erase(&"one")
	check_eq(store.read(&"one").code(), &"save_missing")
	check_eq(store.read(&"two").value()["data"]["value"], 2.0)
	_clear()


func test_oversized_saves_are_refused() -> void:
	var store := _store()
	store.write(SLOT, {"turn": 1})
	var outcome := store.write(SLOT, {"blob": "x".repeat(SaveStore.MAX_BYTES)})
	check_eq(outcome.code(), &"save_too_large")
	check_eq(store.read(SLOT).value()["data"]["turn"], 1.0, "the earlier save is untouched")
	_clear()
