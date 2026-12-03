class_name AppShell
extends CanvasLayer
## The screens around a game: main menu, pause, settings and results.
##
## Add it to the game's scene, call [method setup], then react to its signals.
## It decides nothing about the game itself: it shows screens, pauses the
## tree, and reports what the player asked for. The contract is
## contracts/behavior/shell.md.

## The player asked for a new game from the menu. When a saved game exists
## they have already confirmed losing it.
signal new_game_requested
## The player chose to continue the existing game from the menu.
signal continue_requested
## The player asked to play again from the results screen.
signal play_again_requested
## Play stopped: the player paused, or the app lost focus.
signal paused
## Play continues after a pause.
signal resumed
## The menu is showing again after a game.
signal menu_entered
## A button the game added to the settings was pressed.
signal settings_action_pressed(id: StringName)
## A button of the shell's was pressed, a switch thrown or a slider let go:
## the moment for a click, which the shell does not make itself.
signal control_used

const _PANEL_WIDTH := 560
const _SETTING_WIDTH := 400
## The height the settings panel needs besides its rows: heading, Done
## button, padding and the margin kept clear round the panel.
const _SETTINGS_SURROUND := 330
## What the settings' heading takes of that, given back when it is hidden.
const _SETTINGS_HEADING := 84
const _SHORT_SCREEN := 60.0
## How wide the menu's buttons are on a wide screen, where they sit beside
## the game instead of below it.
const _MENU_WIDTH := 380
const _FADE_SECONDS := 0.18
const _MENU_TITLE_FONT_SIZE := 64
const _BACK_REPEAT_MSEC := 300
## The setting, if the game defines it, that turns transitions off.
const REDUCED_MOTION := &"reduced_motion"

## Stop the scene tree while paused, on the menu and on the results screen.
@export var pause_tree: bool = true

## Whether the pause button shows during play. A game turns it off while a
## screen of its own covers that corner and offers its own way to pause().
var pause_button_shown := true:
	set(value):
		pause_button_shown = value
		if _pause_button != null:
			_pause_button.visible = value and flow.screen == ShellFlow.Screen.PLAYING

var flow := ShellFlow.new()
var settings: SettingsStore

var _title := ""
var _saves: SaveStore
var _can_continue := false
var _confirm_new_game := ""
var _root: MarginContainer
var _scrim: ColorRect
var _pause_button: Button
var _menu: Control
var _title_label: Label
var _continue_button: Button
var _pause_panel: Control
var _settings_panel: Control
var _settings_heading: Label
var _settings_rows: GridContainer
var _settings_scroll: ScrollContainer
var _settings_actions: BoxContainer
var _settings_footer: BoxContainer
## The buttons a game has added below the settings, by id, in the order they
## were first added: each a label and whether it can be pressed.
var _actions := {}
var _choice_buttons := {}
## The label over each slider, which says its value.
var _slider_captions := {}
var _title_margin: MarginContainer
var _menu_column: Control
var _results: Control
var _results_title: Label
var _results_body: Label
var _dialog: Control
var _dialog_label: Label
var _fade: Tween
var _last_back_msec := -1000


func _init() -> void:
	# The shell must keep working while it has the tree paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10


func _ready() -> void:
	get_tree().quit_on_go_back = false
	get_tree().node_added.connect(_on_node_added)
	_build()
	_fit_screen()
	get_viewport().size_changed.connect(_fit_screen)
	_show_current()


## Gives the shell its title and settings. [param saves], when given, is where
## settings are loaded from now and saved after each change.
func setup(title: String, game_settings: SettingsStore, saves: SaveStore = null) -> void:
	_title = title
	if _title_label != null:
		_title_label.text = title
	settings = game_settings
	_saves = saves
	if _saves != null:
		var loaded := settings.load_from(_saves)
		if loaded.is_failure():
			push_warning("Settings not loaded (%s): %s" % [loaded.code(), loaded.message()])
	if is_node_ready():
		_rebuild_settings_rows()
		_show_current()


## Puts a button below the settings, for something that is done rather than
## chosen: restoring purchases, opening a privacy page. Calling it again with
## the same id changes what the button says or whether it can be pressed; an
## empty label takes it away. Pressing it emits
## [signal settings_action_pressed].
func set_settings_action(id: StringName, label: String, enabled: bool = true) -> void:
	if id == &"":
		return
	if label.is_empty():
		_actions.erase(id)
	else:
		_actions[id] = {"label": label, "enabled": enabled}
	_rebuild_settings_actions()


## What a settings button says, or nothing when there is none with that id.
func settings_action(id: StringName) -> String:
	return _actions[id]["label"] if _actions.has(id) else ""


## Says whether the menu offers Continue. With a saved game, starting a new
## one first asks [param confirm_new_game]; leave it empty to never ask.
func set_continue_available(available: bool, confirm_new_game: String = "") -> void:
	_can_continue = available
	_confirm_new_game = confirm_new_game
	if is_node_ready():
		_show_current()


## Goes straight into play from the menu or results without a request signal,
## for smoke runs and captures.
func start_playing() -> void:
	if flow.play():
		_show_current()


## Pauses play, as the pause button does. Nothing happens outside play.
func pause() -> void:
	_on_pause_pressed()


## Ends play and shows the results screen with this title and text.
func show_results(title: String, body: String) -> void:
	if not flow.finish():
		return
	_results_title.text = title
	_results_body.text = body
	_show_current()


## Every word on a control is translated by the control itself; what the
## choice buttons say is put together here, so it is put together again in a
## new language. The buttons stay where they are, so the panel does not jump
## under a finger.
func _on_language_changed() -> void:
	for key: StringName in _choice_buttons:
		if is_instance_valid(_choice_buttons[key]):
			_show_choice(key, _choice_buttons[key])
	for key: StringName in _slider_captions:
		_show_slider(key)


## What the results screen says under its title.
func results_text() -> String:
	return _results_body.text if _results_body != null else ""


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			if flow.background():
				_show_current(false)
				paused.emit()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()
		NOTIFICATION_TRANSLATION_CHANGED:
			if is_node_ready():
				_on_language_changed()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


func _go_back() -> void:
	# Android reports one press of the back button twice: as a window request
	# and as a cancel key. Acting on both would pause and resume at once.
	var now := Time.get_ticks_msec()
	if now - _last_back_msec < _BACK_REPEAT_MSEC:
		return
	_last_back_msec = now
	match flow.back_action():
		ShellFlow.Back.CLOSE_DIALOG:
			_on_dialog_answer(false)
		ShellFlow.Back.CLOSE_SETTINGS:
			_on_settings_done()
		ShellFlow.Back.PAUSE:
			_on_pause_pressed()
		ShellFlow.Back.RESUME:
			_on_resume_pressed()
		ShellFlow.Back.TO_MENU:
			_on_menu_pressed()
		ShellFlow.Back.QUIT:
			get_tree().quit()


func _on_new_game_pressed() -> void:
	if _can_continue and not _confirm_new_game.is_empty():
		if flow.open_dialog():
			_dialog_label.text = _confirm_new_game
			_show_current()
		return
	_start_new_game()


func _on_dialog_answer(confirmed: bool) -> void:
	if not flow.close_dialog():
		return
	if confirmed:
		_start_new_game()
	else:
		_show_current()


func _start_new_game() -> void:
	if flow.play():
		_show_current()
		new_game_requested.emit()


func _on_continue_pressed() -> void:
	if flow.play():
		_show_current()
		continue_requested.emit()


func _on_play_again_pressed() -> void:
	if flow.play():
		_show_current()
		play_again_requested.emit()


func _on_pause_pressed() -> void:
	if flow.pause():
		_show_current()
		paused.emit()


func _on_resume_pressed() -> void:
	if flow.resume():
		_show_current()
		resumed.emit()


func _on_menu_pressed() -> void:
	if flow.to_menu():
		_show_current()
		menu_entered.emit()


func _on_settings_pressed() -> void:
	if flow.open_settings():
		_show_current()


func _on_settings_done() -> void:
	if flow.close_settings():
		_show_current()


func _on_choice_pressed(key: StringName, button: Button) -> void:
	var options: Array = settings.definition(key)["options"]
	var next: String = options[(options.find(settings.value(key)) + 1) % options.size()]
	_on_setting_edited(next, key)
	_show_choice(key, button)
	_keep_in_view(button)


## A setting can change the room the list has, as the text size does. The
## button just pressed is brought back into view once the list has been
## laid out again, so it can be pressed again.
func _keep_in_view(control: Control) -> void:
	if not is_inside_tree():
		return
	for frame in 2:
		await get_tree().process_frame
	if is_instance_valid(control) and _settings_scroll.is_ancestor_of(control):
		_settings_scroll.ensure_control_visible(control)


func _show_choice(key: StringName, button: Button) -> void:
	var shown := settings.option_label(key, settings.value(key))
	button.text = "%s: %s" % [tr(settings.definition(key)["label"]), tr(shown)]


## Writes a slider's name and its value over it.
func _show_slider(key: StringName) -> void:
	var caption: Label = _slider_captions.get(key)
	if is_instance_valid(caption):
		caption.text = "%s: %s" % [tr(settings.definition(key)["label"]), settings.shown_value(key)]


## The words over a slider, for a test to read; empty when there is none.
func slider_caption(key: StringName) -> String:
	var caption: Label = _slider_captions.get(key)
	return caption.text if is_instance_valid(caption) else ""


func _on_setting_edited(new_value: Variant, key: StringName) -> void:
	if settings.set_value(key, new_value) and _saves != null:
		var saved := settings.save_to(_saves)
		if saved.is_failure():
			push_warning("Settings not saved (%s): %s" % [saved.code(), saved.message()])


## Makes the visible screen match the flow.
func _show_current(animate: bool = true) -> void:
	var playing := flow.screen == ShellFlow.Screen.PLAYING
	var overlay := flow.settings_open or flow.dialog_open
	_menu.visible = flow.screen == ShellFlow.Screen.MENU and not overlay
	_pause_panel.visible = flow.screen == ShellFlow.Screen.PAUSED and not overlay
	_results.visible = flow.screen == ShellFlow.Screen.RESULTS
	_settings_panel.visible = flow.settings_open
	_dialog.visible = flow.dialog_open
	_pause_button.visible = playing and pause_button_shown
	_continue_button.visible = _can_continue
	if pause_tree:
		get_tree().paused = not playing
	_fade_scrim(not playing, animate)


func _fade_scrim(shown: bool, animate: bool) -> void:
	if _fade != null:
		_fade.kill()
	var target := 1.0 if shown else 0.0
	# Stop taking touches as soon as play starts, not when the fade ends.
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP if shown else Control.MOUSE_FILTER_IGNORE
	var instant: bool = not animate or (settings != null and settings.value(REDUCED_MOTION) == true)
	if shown:
		_scrim.visible = true
	if instant:
		_scrim.modulate.a = target
		_scrim.visible = shown
		return
	_fade = create_tween()
	_fade.tween_property(_scrim, "modulate:a", target, _FADE_SECONDS)
	if not shown:
		_fade.tween_callback(_scrim.hide)


func _build() -> void:
	var theme := UiTheme.build()

	# Dims the game and swallows touches whenever a screen is up.
	_scrim = ColorRect.new()
	_scrim.color = Color(0.07, 0.12, 0.17, 0.38)
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scrim)

	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	SafeArea.follow(_root, 20)

	_pause_button = UiTheme.button("II", UiTheme.TOUCH_HEIGHT)
	_pause_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pause_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_pause_button.tooltip_text = "Pause"
	_pause_button.pressed.connect(_on_pause_pressed)
	_root.add_child(_pause_button)

	# The menu keeps part of the screen clear so the game shows through; see
	# _fit_screen for where it sits.
	_menu = VBoxContainer.new()
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_menu)
	_title_label = _text(_title)
	UiTheme.make_title(_title_label, _MENU_TITLE_FONT_SIZE)
	_title_label.add_theme_color_override("font_color", Color.WHITE)
	_title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	_title_label.add_theme_constant_override("outline_size", 12)
	_title_margin = MarginContainer.new()
	_title_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_margin.add_child(_title_label)
	_menu.add_child(_title_margin)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(gap)
	_continue_button = _action("Continue", _on_continue_pressed)
	var buttons := _panel(
		[
			_continue_button,
			_action("New game", _on_new_game_pressed),
			_action("Settings", _on_settings_pressed),
		]
	)
	_menu.add_child(buttons)
	_menu_column = _continue_button.get_parent()

	_pause_panel = _screen_panel(
		[
			_heading("Paused"),
			_action("Resume", _on_resume_pressed),
			_action("Settings", _on_settings_pressed),
			_action("Main menu", _on_menu_pressed),
		]
	)

	_settings_rows = GridContainer.new()
	_settings_rows.add_theme_constant_override("h_separation", 16)
	_settings_rows.add_theme_constant_override("v_separation", 14)
	_settings_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The settings scroll when there are more than the screen is tall.
	_settings_scroll = ScrollContainer.new()
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_scroll.add_child(_settings_rows)
	# The game's own buttons and Done share the foot of the panel: side by
	# side on a wide screen, where height is short, and stacked on a tall one.
	_settings_actions = BoxContainer.new()
	_settings_actions.add_theme_constant_override("separation", 10)
	_settings_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var done := _action("Done", _on_settings_done)
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_footer = BoxContainer.new()
	_settings_footer.add_theme_constant_override("separation", 10)
	_settings_footer.add_child(_settings_actions)
	_settings_footer.add_child(done)
	_settings_heading = _heading("Settings")
	_settings_panel = _screen_panel([_settings_heading, _settings_scroll, _settings_footer])
	_rebuild_settings_rows()
	_rebuild_settings_actions()

	_results_title = _heading("")
	_results_body = _text("")
	_results = _screen_panel(
		[
			_results_title,
			_results_body,
			_action("Play again", _on_play_again_pressed),
			_action("Main menu", _on_menu_pressed),
		]
	)

	_dialog_label = _text("")
	_dialog = _screen_panel(
		[
			_dialog_label,
			_action("Start new game", _on_dialog_answer.bind(true)),
			_action("Cancel", _on_dialog_answer.bind(false)),
		]
	)


## Arranges the screens for the shape of the window. On a tall screen the
## menu's title sits at the top and its buttons at the bottom; on a wide one
## both sit in a column on the left, and settings take two columns so they
## fit the height. Either way the game shows through beside them.
func _fit_screen() -> void:
	if _menu == null:
		return
	var size := get_viewport().get_visible_rect().size
	var wide := size.x > size.y
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if wide else Control.SIZE_FILL
	_title_margin.add_theme_constant_override("margin_top", 30 if wide else 110)
	_menu_column.custom_minimum_size.x = _MENU_WIDTH if wide else _PANEL_WIDTH
	_settings_rows.columns = 2 if wide else 1
	_settings_footer.vertical = not wide
	_settings_actions.vertical = not wide
	# Once the rows have been laid out in their new columns.
	_fit_settings.call_deferred()


## Gives the settings the room they need, up to what the screen has left
## beside the heading and the Done button. After rows change it is called
## once they have been laid out.
func _fit_settings() -> void:
	if not is_inside_tree():
		return
	var needed := _settings_rows.get_combined_minimum_size()
	var room := get_viewport().get_visible_rect().size.y - _SETTINGS_SURROUND
	# A short screen, as larger text makes it, goes without the heading:
	# the settings themselves need the room more.
	var short := TextSize.lost(self).y > _SHORT_SCREEN
	_settings_heading.visible = not short
	if short:
		room += _SETTINGS_HEADING
	if _settings_actions != null and _settings_actions.visible and _settings_actions.vertical:
		room -= _settings_actions.get_combined_minimum_size().y + 12.0
	_settings_scroll.custom_minimum_size = Vector2(needed.x, minf(needed.y, maxf(room, 200.0)))


func _rebuild_settings_actions() -> void:
	if _settings_actions == null:
		return
	for child in _settings_actions.get_children():
		_settings_actions.remove_child(child)
		child.queue_free()
	for id: StringName in _actions:
		var button := _action(_actions[id]["label"], settings_action_pressed.emit.bind(id))
		button.disabled = not _actions[id]["enabled"]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_settings_actions.add_child(button)
	_settings_actions.visible = not _actions.is_empty()
	_fit_settings.call_deferred()


func _rebuild_settings_rows() -> void:
	if _settings_rows == null:
		return
	_choice_buttons.clear()
	_slider_captions.clear()
	for child in _settings_rows.get_children():
		_settings_rows.remove_child(child)
		child.queue_free()
	if settings == null or settings.keys().is_empty():
		_settings_rows.add_child(_text("This game has no settings yet."))
		_fit_settings.call_deferred()
		return
	for key in settings.keys():
		var entry := settings.definition(key)
		# One cell for each setting, so a label stays with its slider.
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(_SETTING_WIDTH, 0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_END
		_settings_rows.add_child(cell)
		if entry["kind"] == SettingsStore.TOGGLE:
			var toggle := CheckButton.new()
			toggle.text = entry["label"]
			toggle.custom_minimum_size = Vector2(0, UiTheme.TOUCH_HEIGHT)
			toggle.button_pressed = settings.value(key)
			toggle.toggled.connect(_on_setting_edited.bind(key))
			cell.add_child(toggle)
		elif entry["kind"] == SettingsStore.CHOICE:
			# One button that steps through the options suits a thumb better
			# than a drop-down list.
			var choice := UiTheme.button("")
			choice.pressed.connect(_on_choice_pressed.bind(key, choice))
			cell.add_child(choice)
			_choice_buttons[key] = choice
			_show_choice(key, choice)
		else:
			# One line: a label that wraps asks for a great height before it
			# has been given a width, and the list would be sized for that.
			var caption := Label.new()
			caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.clip_text = true
			cell.add_child(caption)
			var slider := HSlider.new()
			slider.min_value = entry["min"]
			slider.max_value = entry["max"]
			slider.step = (slider.max_value - slider.min_value) / 20.0
			slider.value = settings.value(key)
			slider.custom_minimum_size = Vector2(0, 56)
			slider.value_changed.connect(_on_setting_edited.bind(key))
			slider.value_changed.connect(func(_value: float) -> void: _show_slider(key))
			cell.add_child(slider)
			_slider_captions[key] = caption
			_show_slider(key)
	_fit_settings.call_deferred()


## A centred panel holding these controls in a column, added to the layout.
func _screen_panel(controls: Array) -> Control:
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	centre.add_child(_panel(controls))
	return centre


## A panel holding these controls in a column.
func _panel(controls: Array) -> PanelContainer:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for side in SafeArea.SIDES:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(_PANEL_WIDTH, 0)
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	for control: Control in controls:
		column.add_child(control)
	return panel


func _heading(text: String) -> Label:
	var label := _text(text)
	UiTheme.make_title(label)
	return label


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _action(text: String, pressed: Callable) -> Button:
	var button := UiTheme.button(text)
	button.pressed.connect(pressed)
	return button


## Every control the shell makes, now or later, reports its use.
func _on_node_added(node: Node) -> void:
	if not is_ancestor_of(node):
		return
	if node is BaseButton:
		(node as BaseButton).pressed.connect(control_used.emit)
	elif node is Slider:
		(node as Slider).drag_ended.connect(func(_changed: bool) -> void: control_used.emit())
