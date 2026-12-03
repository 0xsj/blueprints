extends Control
## Catalog entry screen.
##
## Shows the kernel addon running and links to a screen for each addon that
## has something to look at. Each new foundation addon and kit adds one.

const SEED := 2026

var _clock := SimClock.new()
var _tick_label: Label


func _ready() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	add_child(column)

	_add_line(column, "Blueprints catalog")
	_add_line(column, "Seed %d rolls: %s" % [SEED, ", ".join(_sample_rolls())])
	_tick_label = _add_line(column, "")
	_show_tick()

	var screens: Array[Array] = [
		["Camera", "camera_demo"],
		["Save", "save_demo"],
		["Parts", "ui_demo"],
		["Shell", "shell_demo"],
		["Feel", "feel_demo"],
		["Look", "look_demo"],
		["Data", "data_demo"],
		["Modifiers", "modifiers_demo"],
		["Analytics", "analytics_demo"],
		["Store", "store_demo"],
	]
	for screen in screens:
		var button := Button.new()
		button.text = screen[0]
		button.custom_minimum_size = Vector2(240, 72)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(
			get_tree().change_scene_to_file.bind("res://screens/%s.tscn" % screen[1])
		)
		column.add_child(button)


func _process(delta: float) -> void:
	if _clock.advance(delta) > 0:
		_show_tick()


func _sample_rolls() -> PackedStringArray:
	var rng := SeededRng.new(SEED)
	var rolls := PackedStringArray()
	for index in 6:
		rolls.append(str(rng.range_int(1, 6)))
	return rolls


func _show_tick() -> void:
	_tick_label.text = "Simulation tick %d at %d Hz" % [_clock.tick, _clock.tick_rate]


func _add_line(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label
