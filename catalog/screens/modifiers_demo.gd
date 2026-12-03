extends Control
## Catalog screen for the modifiers addon: one number, a few sources to switch
## on and off, a timed effect, and the breakdown of how the total is reached.

const STAT := &"crew_power"
const BASE := 10.0
const SOURCES := {
	&"better_tools": {"label": "Better tools (+3)", "op": "add", "value": 3.0},
	&"training": {"label": "Training (+50%)", "op": "scale", "value": 0.5},
	&"veterans": {"label": "Veterans (+25%)", "op": "scale", "value": 0.25},
	&"night_shift": {"label": "Night shift (×0.5)", "op": "multiply", "value": 0.5},
}

var _modifiers := ModifierSet.new()
var _output: Label


func _ready() -> void:
	theme = UiTheme.build(20)
	_modifiers.set_limit(STAT, 0.0, 40.0)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var row := HFlowContainer.new()
	column.add_child(row)
	for source: StringName in SOURCES:
		var toggle := CheckButton.new()
		toggle.text = SOURCES[source]["label"]
		toggle.custom_minimum_size.y = 52
		toggle.toggled.connect(func(on: bool) -> void: _switch(source, on))
		row.add_child(toggle)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	_button(actions, "Adrenaline (×2 for 3 ticks)", _boost)
	_button(actions, "Advance one tick", _advance)
	_button(actions, "Back", get_tree().change_scene_to_file.bind("res://main.tscn"))
	_output = Label.new()
	_output.add_theme_color_override("font_color", Color.WHITE)
	column.add_child(_output)
	_show("")


func _switch(source: StringName, on: bool) -> void:
	if on:
		var entry: Dictionary = SOURCES[source]
		_modifiers.add_all(source, [{"stat": STAT, "op": entry["op"], "value": entry["value"]}])
	else:
		_modifiers.remove_source(source)
	_show("")


func _boost() -> void:
	_modifiers.remove_source(&"adrenaline")
	_modifiers.add(&"adrenaline", STAT, ModifierSet.Op.MULTIPLY, 2.0, 3)
	_show("Adrenaline started.")


func _advance() -> void:
	var ended := _modifiers.advance(1)
	_show("" if ended.is_empty() else "Ended: %s" % ", ".join(ended))


func _show(note: String) -> void:
	var result := _modifiers.breakdown(STAT, BASE)
	var lines := PackedStringArray(
		[
			"Crew power, limited to 0…40",
			(
				"(%.1f base + %.1f added) × %.2f scale × %.2f multiplier = %.2f"
				% [
					result["base"],
					result["added"],
					1.0 + result["scale"],
					result["multiplier"],
					result["total"]
				]
			),
			"",
		]
	)
	for part: Dictionary in result["parts"]:
		var timed := "" if part["ticks"] == 0 else "  (%d ticks left)" % part["ticks"]
		lines.append(
			(
				"%s: %s %.2f%s"
				% [part["source"], ModifierSet.OP_NAMES[part["op"]], part["value"], timed]
			)
		)
	if not note.is_empty():
		lines.append("")
		lines.append(note)
	_output.text = "\n".join(lines)


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := UiTheme.button(text, 200)
	button.custom_minimum_size.y = 52
	button.pressed.connect(action)
	parent.add_child(button)
