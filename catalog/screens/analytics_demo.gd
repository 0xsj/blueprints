extends Control
## Catalog screen for the analytics module: nothing is noted until consent is
## given, notes wait to be sent together, and withdrawing consent forgets
## them. Here the sink is this screen, so nothing is written anywhere.

var _log := AnalyticsLog.new()
var _seconds := 0.0
var _status: Label
var _sent: Label
var _count := 0


func _ready() -> void:
	theme = UiTheme.build(20)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 8)
	add_child(column)

	var consent := CheckButton.new()
	consent.text = "Share play data"
	consent.custom_minimum_size.y = 52
	consent.toggled.connect(_on_consent)
	column.add_child(consent)
	var row := HBoxContainer.new()
	column.add_child(row)
	_button(row, "Something happens", _note)
	_button(row, "Send what is waiting", _send)
	_button(row, "Back", get_tree().change_scene_to_file.bind("res://main.tscn"))
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color.WHITE)
	column.add_child(_status)
	_sent = Label.new()
	_sent.add_theme_color_override("font_color", Color.WHITE)
	_sent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_sent)
	_show()


func _process(delta: float) -> void:
	_seconds += delta


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(220, 56)
	button.pressed.connect(action)
	parent.add_child(button)


func _on_consent(agreed: bool) -> void:
	_log.consent = agreed
	_show()


func _note() -> void:
	_count += 1
	_log.record(&"something_happened", {"count": _count, "list": [1, 2]}, _seconds)
	_show()


func _send() -> void:
	var lines := PackedStringArray()
	for record in _log.take():
		lines.append(JSON.stringify(record))
	_sent.text = "Sent:\n%s" % ("\n".join(lines) if not lines.is_empty() else "nothing")
	_show()


func _show() -> void:
	_status.text = (
		"Consent %s. %d waiting, %d dropped."
		% ["given" if _log.consent else "not given", _log.pending(), _log.dropped()]
	)
