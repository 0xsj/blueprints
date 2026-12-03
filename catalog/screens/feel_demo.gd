extends Control
## Catalog screen for the feel addon: every sound, every vibration and each
## motion effect on a button, with the settings that govern them.

var _feel: Feel
var _status: Label
var _box: ColorRect
var _stage: Control


func _ready() -> void:
	theme = UiTheme.build(22)
	_feel = Feel.new()
	add_child(_feel)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	_status = Label.new()
	_status.add_theme_color_override("font_color", Color.WHITE)
	column.add_child(_status)

	var sounds := _row(column, "Sounds")
	for sound_name in SoundKit.NAMES:
		_button(sounds, String(sound_name), _feel.cue.bind(sound_name))

	var pulses := _row(column, "Vibration")
	for kind_name: String in Haptics.Kind.keys():
		_button(pulses, kind_name.capitalize(), _pulse.bind(Haptics.Kind[kind_name]))

	var motion := _row(column, "Motion")
	_button(motion, "Pop", _pop)
	_button(motion, "Rise and fade", _float_text)

	var switches := _row(column, "Settings")
	_toggle(switches, "Vibration", true, Feel.HAPTICS)
	_toggle(switches, "Reduce motion", false, Feel.REDUCED_MOTION)
	_button(switches, "Sound off", _feel.apply_setting.bind(Feel.SFX_VOLUME, 0.0))
	_button(switches, "Sound half", _feel.apply_setting.bind(Feel.SFX_VOLUME, 0.5))
	_button(switches, "Sound full", _feel.apply_setting.bind(Feel.SFX_VOLUME, 1.0))
	_button(switches, "Back", get_tree().change_scene_to_file.bind("res://main.tscn"))

	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(0, 150)
	column.add_child(_stage)
	_box = ColorRect.new()
	_box.color = UiTheme.ACCENT
	_box.size = Vector2(90, 90)
	_box.position = Vector2(20, 40)
	_stage.add_child(_box)


func _process(_delta: float) -> void:
	_status.text = (
		"Voices sounding: %d    Sound volume: %d%%"
		% [_feel.sounds.active_voices(), roundi(_feel.sounds.volume(SoundPlayer.SFX_BUS) * 100.0)]
	)


func _pulse(kind: Haptics.Kind) -> void:
	_feel.haptics.pulse(kind)


func _pop() -> void:
	_feel.pop(_box)


func _float_text() -> void:
	var label := Label.new()
	label.text = "+5"
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_font_size_override("font_size", 40)
	label.position = Vector2(150, 70)
	_stage.add_child(label)
	_feel.rise_and_fade(label)


func _row(parent: Control, title: String) -> HFlowContainer:
	var heading := Label.new()
	heading.text = title
	heading.add_theme_color_override("font_color", Color.WHITE)
	parent.add_child(heading)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	parent.add_child(row)
	return row


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := UiTheme.button(text, 130)
	button.custom_minimum_size.y = 56
	button.pressed.connect(action)
	parent.add_child(button)


func _toggle(parent: Control, text: String, on: bool, key: StringName) -> void:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = on
	toggle.custom_minimum_size.y = 56
	# The signal passes the new state first, so the key cannot simply be bound.
	toggle.toggled.connect(func(pressed: bool) -> void: _feel.apply_setting(key, pressed))
	parent.add_child(toggle)
