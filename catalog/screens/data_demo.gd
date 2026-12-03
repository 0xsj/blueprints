extends Control
## Catalog screen for the data addon: one sample of content that reads
## cleanly and one with several mistakes, showing what each produces.

const GOOD := {
	"id": "cottage",
	"name": "Cottage",
	"base": 2,
	"radius": 2,
	"color": "#c8553d",
	"kind": "house",
	"terrains": ["grass", "sand"],
}
const BAD := {
	"id": "",
	"base": 2.5,
	"radius": 40,
	"color": "reddish",
	"kind": "castle",
	"terrains": [],
}

var _output: Label


func _ready() -> void:
	theme = UiTheme.build(20)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	_button(row, "Read good sample", _read.bind(GOOD))
	_button(row, "Read bad sample", _read.bind(BAD))
	_button(row, "Back", get_tree().change_scene_to_file.bind("res://main.tscn"))
	_output = Label.new()
	_output.add_theme_color_override("font_color", Color.WHITE)
	_output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_output)
	_read(GOOD)


func _read(source: Dictionary) -> void:
	var reader := DefinitionReader.new()
	var where := "buildings[0]"
	var building := {
		"id": reader.text(source, "id", where),
		"name": reader.text(source, "name", where),
		"base": reader.whole(source, "base", where, -100, 100, 0),
		"radius": reader.whole(source, "radius", where, 1, 6, 1),
		"color": reader.color(source, "color", where, Color.WHITE).to_html(false),
		"kind": reader.choice(source, "kind", where, ["house", "field", "tower"], "house"),
		"terrains": reader.list(source, "terrains", where),
	}
	var result := reader.outcome(building)
	if result.is_ok():
		_output.text = "Read without problems:\n%s" % JSON.stringify(result.value(), "  ")
	else:
		var problems: Array = result.details()["problems"]
		_output.text = "%s (%s)\n- %s" % [result.message(), result.code(), "\n- ".join(problems)]


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := UiTheme.button(text, 220)
	button.custom_minimum_size.y = 56
	button.pressed.connect(action)
	parent.add_child(button)
