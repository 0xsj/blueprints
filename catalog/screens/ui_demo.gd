extends Control
## Catalog screen for the ui addon's parts: text that reads over a game,
## small print, a meter, words that float up, and a sheet with a list.

var _sheet: UiSheet
var _meter: ProgressBar
var _taps := 0


func _ready() -> void:
	theme = UiTheme.build()
	var backdrop := ColorRect.new()
	backdrop.color = Color("#2f6f8f")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	SafeArea.follow(margin, 24)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var feed := UiParts.outlined_label()
	feed.text = "Outlined text reads over the game itself.\nIt takes no touches."
	column.add_child(feed)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 420
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var heading := Label.new()
	heading.text = "A panel"
	UiTheme.make_title(heading, 36)
	box.add_child(heading)
	box.add_child(UiParts.small_label("Small print for its second line"))
	_meter = UiParts.meter()
	_meter.max_value = 5
	box.add_child(_meter)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	_button(row, "Gain", _float.bind(true))
	_button(row, "Loss", _float.bind(false))
	_button(row, "Open a sheet", _open_sheet)
	_button(row, "Back", get_tree().change_scene_to_file.bind("res://main.tscn"))

	_sheet = UiSheet.create(theme, 640, "A sheet")
	add_child(_sheet)
	var list := _sheet.add_list(300)
	for index in 8:
		var entry := UiTheme.button("Row %d  ·  rows scroll when there are many" % (index + 1))
		entry.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		list.add_child(entry)
	_sheet.add_close_button()


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := UiTheme.button(text, 200)
	button.pressed.connect(action)
	parent.add_child(button)


## Floats a word up from the middle of the screen and moves the meter.
func _float(good: bool) -> void:
	_taps += 1 if good else -1
	_meter.value = posmod(_taps, 6)
	var label := UiParts.floating_label("+1" if good else "-1", good)
	add_child(label)
	UiParts.centre_on(label, size * 0.5)
	Motion.rise_and_fade(label, false)


func _open_sheet() -> void:
	_sheet.open()
