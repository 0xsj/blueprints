extends Control
## Catalog screen for the shell addon: a counter that runs only while the
## shell says the game is in play, with every shell screen reachable.

const TARGET := 150

var _shell: AppShell
var _settings := SettingsStore.new()
var _clock := SimClock.new(30)
var _label: Label
var _count := 0
var _languages: Array[String] = []


func _ready() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	add_child(column)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 40)
	column.add_child(_label)
	var finish := UiTheme.button("Finish now", 260)
	finish.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	finish.pressed.connect(_finish)
	column.add_child(finish)
	var back := UiTheme.button("Back to catalog", 260)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_leave)
	column.add_child(back)

	_settings.define_toggle(AppShell.REDUCED_MOTION, "Reduce motion", false)
	_settings.define_slider(&"speed", "Counter speed", 1.0, 0.5, 4.0)
	# The catalog has a Spanish file in res://locale, so a language can be
	# chosen. A game that uses GameApp gets this without asking.
	_languages = Languages.find()
	if not _languages.is_empty():
		Languages.load_all(_languages)
		_settings.define(Languages.setting(_languages))
	_settings.changed.connect(_on_setting_changed)
	_shell = AppShell.new()
	add_child(_shell)
	# No save store is given, so these settings last only while the screen is open.
	_shell.setup("Shell demo", _settings)
	_shell.new_game_requested.connect(_restart)
	_shell.play_again_requested.connect(_restart)
	_shell.menu_entered.connect(_on_menu_entered)
	_show()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this runs only while playing.
	var steps := _clock.advance(delta)
	if steps == 0:
		return
	_count += steps
	_show()
	if _count >= TARGET:
		_finish()


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == &"speed":
		_clock.speed = value
	if key == Languages.SETTING:
		Languages.apply(value, _languages)


func _on_menu_entered() -> void:
	_shell.set_continue_available(_count > 0 and _count < TARGET, "Restart the counter?")


func _restart() -> void:
	_count = 0
	_clock.reset_baseline()
	_show()


func _finish() -> void:
	_shell.show_results("Counter finished", "It reached %d of %d." % [_count, TARGET])


func _leave() -> void:
	get_tree().paused = false
	# The rest of the catalog is in English only.
	TranslationServer.set_locale(Languages.SOURCE)
	get_tree().change_scene_to_file("res://main.tscn")


func _show() -> void:
	_label.text = "Count: %d of %d" % [_count, TARGET]
