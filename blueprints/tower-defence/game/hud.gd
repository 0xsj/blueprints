class_name DefenceHud
extends CanvasLayer
## The on-screen parts for a wide screen: the level, the gold, the lives
## and the wave at the top left; Start wave and Fast at the bottom left;
## and at the bottom right whatever goes with the square chosen on the
## map, a column of the towers that can be built there or the tower that
## stands there.
## Between levels a sheet lists them all, and another says how a level
## went. It shows what it is given and reports presses through signals;
## it holds no game state.

signal start_pressed
signal fast_pressed
signal build_pressed(kind: StringName)
signal upgrade_pressed
signal sell_pressed
signal level_pressed(index: int)
signal next_pressed
signal again_pressed
signal levels_pressed
signal pause_pressed
## A sheet opened or closed. While one is open it covers the corner where
## the pause button is, and the list of levels has one of its own.
signal sheet_shown(open: bool)

const _MARGIN := 20
const _SIDE_WIDTH := 400
const _TOWER_BUTTON := Vector2(250, 68)

var _root: MarginContainer
var _name: Label
var _gold: Label
var _lives: Label
var _wave: Label
var _start: Button
var _fast: Button
var _build_bar: VBoxContainer
var _build_buttons: Dictionary = {}
var _tower_panel: PanelContainer
var _tower_name: Label
var _tower_about: Label
var _upgrade: Button
var _sell: Button
var _levels: LevelSheet
var _end: LevelEndSheet
var _overlay: UiSheet
var _overlay_body: Label


func _ready() -> void:
	var theme := UiTheme.build()
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(column)
	_build_status(column)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	_build_actions(bottom)
	var between := Control.new()
	between.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	between.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(between)
	_build_bar = VBoxContainer.new()
	_build_bar.size_flags_vertical = Control.SIZE_SHRINK_END
	_build_bar.add_theme_constant_override("separation", 8)
	_build_bar.visible = false
	bottom.add_child(_build_bar)
	_build_tower_panel(bottom)

	_levels = LevelSheet.new(theme)
	add_child(_levels.sheet)
	_levels.level_pressed.connect(level_pressed.emit)
	_levels.pause_pressed.connect(pause_pressed.emit)
	_end = LevelEndSheet.new(theme)
	add_child(_end.sheet)
	_end.next_pressed.connect(next_pressed.emit)
	_end.again_pressed.connect(again_pressed.emit)
	_end.levels_pressed.connect(levels_pressed.emit)
	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)

	SafeArea.follow(_root, _MARGIN)


## Makes a button for each tower the game has, once its content is read.
func show_towers(content: DefenceDefinitions) -> void:
	UiParts.clear(_build_bar)
	_build_buttons.clear()
	for id in content.tower_ids:
		var described := content.tower(id)
		var button := UiTheme.button("", int(_TOWER_BUTTON.x))
		button.custom_minimum_size = _TOWER_BUTTON
		button.tooltip_text = tr(described["description"])
		button.pressed.connect(build_pressed.emit.bind(id))
		button.set_meta(&"name", described["name"])
		button.set_meta(&"cost", int(described["levels"][0]["cost"]))
		_build_bar.add_child(button)
		_build_buttons[id] = button


## Shows the game as it is now. [param fast] is whether it is being
## played at double speed.
func show_state(game: DefenceGame, fast: bool) -> void:
	_name.text = tr("%d  ·  %s") % [game.level_index + 1, tr(game.level["name"])]
	_gold.text = tr("Gold: %d") % game.gold
	_lives.text = tr("Lives: %d") % game.lives
	_wave.text = tr("Wave %d of %d") % [game.waves_sent, game.wave_count()]
	_start.disabled = game.wave_running() or game.waves_sent >= game.wave_count()
	_fast.text = tr("Fast: on") if fast else tr("Fast: off")
	for id: StringName in _build_buttons:
		var button: Button = _build_buttons[id]
		var cost: int = button.get_meta(&"cost")
		button.text = tr("%s  ·  %d") % [tr(button.get_meta(&"name")), cost]
		button.disabled = game.gold < cost


## Offers the towers, for a square with nothing on it.
func show_build() -> void:
	_tower_panel.visible = false
	_build_bar.visible = true


## Shows the tower on a square, with what raising it costs and what
## selling it gives back.
func show_tower(game: DefenceGame, at: Vector2i) -> void:
	var held := game.tower_at(at)
	if held.is_empty():
		hide_choice()
		return
	_build_bar.visible = false
	_tower_panel.visible = true
	var described := game.content.tower(held["kind"])
	var most: int = (described["levels"] as Array).size()
	_tower_name.text = (
		tr("%s  ·  level %d of %d") % [tr(described["name"]), int(held["level"]) + 1, most]
	)
	_tower_about.text = described["description"]
	var cost := game.upgrade_cost(at)
	_upgrade.text = tr("Full") if cost < 0 else tr("Upgrade  ·  %d") % cost
	_upgrade.disabled = cost < 0 or cost > game.gold
	_sell.text = tr("Sell  ·  %d") % game.sell_value(at)


## Takes away whatever went with the square chosen.
func hide_choice() -> void:
	_build_bar.visible = false
	_tower_panel.visible = false


func build_shown() -> bool:
	return _build_bar.visible


func tower_shown() -> bool:
	return _tower_panel.visible


## What the panel for the chosen tower is headed, for a test to read.
func tower_title() -> String:
	return _tower_name.text


func build_button(kind: StringName) -> Button:
	return _build_buttons.get(kind)


func start_button() -> Button:
	return _start


func upgrade_button() -> Button:
	return _upgrade


func sell_button() -> Button:
	return _sell


## Opens the list of levels.
func open_levels(levels: Array, progress: LevelProgress) -> void:
	_end.close()
	var was_open := _levels.is_open()
	_levels.open(levels, progress)
	if not was_open:
		sheet_shown.emit(true)


## Says how a level went, with the stars it won, none for one lost.
func open_end(title: String, body: String, won: int, can_go_on: bool) -> void:
	var was_open := sheet_open()
	_end.open(title, body, won, can_go_on)
	if not was_open:
		sheet_shown.emit(true)


## Closes whichever sheet is open.
func close_sheets() -> void:
	var was_open := sheet_open()
	_levels.close()
	_end.close()
	if was_open:
		sheet_shown.emit(false)


## True while the list of levels or the end of a level is up.
func sheet_open() -> bool:
	return _levels.is_open() or _end.is_open()


func levels_open() -> bool:
	return _levels.is_open()


func end_open() -> bool:
	return _end.is_open()


func end_title() -> String:
	return _end.title()


func end_text() -> String:
	return _end.text()


func end_stars() -> int:
	return _end.stars_shown()


func next_button() -> Button:
	return _end.next_button()


## The button for the level at this place, for a test to look at, or null.
func level_button(index: int) -> Button:
	return _levels.button(index)


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where the towers on offer are, for a tip to point at, or null while
## they are not offered.
func build_spot() -> Variant:
	return UiParts.centre_of(_build_bar) if _build_bar.visible else null


func start_spot() -> Variant:
	return UiParts.centre_of(_start)


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_name = Label.new()
	box.add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	_gold = UiParts.small_label()
	row.add_child(_gold)
	_lives = UiParts.small_label()
	row.add_child(_lives)
	_wave = UiParts.small_label()
	_wave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_wave)


func _build_actions(parent: Control) -> void:
	var actions := HBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_END
	actions.add_theme_constant_override("separation", 12)
	parent.add_child(actions)
	_start = UiTheme.button("Start wave", 190)
	_start.pressed.connect(start_pressed.emit)
	actions.add_child(_start)
	_fast = UiTheme.button("Fast: off", 150)
	_fast.pressed.connect(fast_pressed.emit)
	actions.add_child(_fast)


func _build_tower_panel(parent: Control) -> void:
	_tower_panel = PanelContainer.new()
	_tower_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	_tower_panel.custom_minimum_size.x = 430
	_tower_panel.visible = false
	parent.add_child(_tower_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_tower_panel.add_child(box)
	_tower_name = Label.new()
	box.add_child(_tower_name)
	_tower_about = UiParts.small_label()
	_tower_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tower_about)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_upgrade = UiTheme.button("Upgrade", 200)
	_upgrade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade.pressed.connect(upgrade_pressed.emit)
	row.add_child(_upgrade)
	_sell = UiTheme.button("Sell", 160)
	_sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell.pressed.connect(sell_pressed.emit)
	row.add_child(_sell)
