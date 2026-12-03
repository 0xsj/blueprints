extends Control
## Catalog screen for the save addon: a counter you can save, load, erase and
## deliberately damage, with the outcome of each action shown.

const SLOT := &"catalog_demo"
const DIRECTORY := "user://saves"

var _store := SaveStore.new(2)
var _count := 0
var _count_label: Label
var _status_label: Label


func _ready() -> void:
	# Saves written at version 1 kept the number under "value".
	_store.add_migration(
		1,
		func(data: Dictionary) -> Dictionary:
			data["count"] = data.get("value", 0)
			data.erase("value")
			return data
	)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	_count_label = Label.new()
	column.add_child(_count_label)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)

	_add_button(column, "Add one", _on_add)
	_add_button(column, "Save", _on_save)
	_add_button(column, "Load", _on_load)
	_add_button(column, "Erase", _on_erase)
	_add_button(column, "Damage the save file", _on_damage)
	_add_button(column, "Write a version 1 save", _on_write_old)
	_add_button(column, "Back", get_tree().change_scene_to_file.bind("res://main.tscn"))
	_show("Nothing loaded yet.")


func _on_add() -> void:
	_count += 1
	_show("Changed, not saved.")


func _on_save() -> void:
	_report("Save", _store.write(SLOT, {"count": _count}))


func _on_load() -> void:
	var loaded := _store.read(SLOT)
	if loaded.is_ok():
		var value: Dictionary = loaded.value()
		_count = int(value["data"].get("count", 0))
		_show(
			(
				"Loaded a version %d save%s."
				% [value["saved_version"], " from the backup" if value["from_backup"] else ""]
			)
		)
	else:
		_report("Load", loaded)


func _on_erase() -> void:
	_report("Erase", _store.erase(SLOT))


func _on_damage() -> void:
	var file := FileAccess.open(DIRECTORY.path_join("%s.json" % SLOT), FileAccess.WRITE)
	if file == null:
		_show("Save first; there is no file to damage.")
		return
	file.store_string("damaged")
	file.close()
	_show("The save file now holds garbage. Load falls back to the backup if there is one.")


func _on_write_old() -> void:
	_report("Version 1 save", SaveStore.new(1).write(SLOT, {"value": _count}))


func _report(action: String, outcome: Outcome) -> void:
	if outcome.is_ok():
		_show("%s succeeded." % action)
	else:
		_show("%s failed: %s (%s)" % [action, outcome.message(), outcome.code()])


func _show(status: String) -> void:
	_count_label.text = "Count: %d" % _count
	_status_label.text = status


func _add_button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(action)
	parent.add_child(button)
