class_name ToppleHud
extends CanvasLayer
## The on-screen parts for a wide screen: the level, the balls and the gold
## left at the top left, and two small buttons at the bottom left. A throw
## is aimed by dragging anywhere else. Between levels a sheet lists them
## all, and another says how a level went. It shows what it is given and
## reports presses through signals; it holds no game state.

signal level_pressed(index: int)
signal next_pressed
signal again_pressed
signal levels_pressed
signal pause_pressed
## A sheet opened or closed. While one is open it covers the corner where
## the pause button is, and the list of levels has one of its own.
signal sheet_shown(open: bool)

const _MARGIN := 20
const _SIDE_WIDTH := 330

var _root: MarginContainer
var _name: Label
var _balls: Label
var _gold: Label
var _actions: HBoxContainer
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
	_actions = HBoxContainer.new()
	_actions.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_actions.add_theme_constant_override("separation", 12)
	column.add_child(_actions)
	var again := UiTheme.button("Start again", 180)
	again.pressed.connect(again_pressed.emit)
	_actions.add_child(again)
	var levels := UiTheme.button("Levels", 140)
	levels.pressed.connect(levels_pressed.emit)
	_actions.add_child(levels)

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


## Shows the round as it is now.
func show_state(round_now: ToppleRound) -> void:
	_name.text = (tr("%d  ·  %s") % [round_now.level_index + 1, tr(round_now.level["name"])])
	_balls.text = tr("Balls: %d") % round_now.balls_left
	_gold.text = tr("Gold left: %d") % round_now.gold_left


## Opens the list of levels: each with its number and the stars won on it,
## and those not yet open greyed out.
func open_levels(levels: Array, progress: LevelProgress) -> void:
	_close_end()
	var was_open := _levels.is_open()
	_levels.open(levels, progress)
	if not was_open:
		sheet_shown.emit(true)


## Says how a level went. [param won] stars, none for a level lost;
## [param can_go_on] offers the next level.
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


## The button for the level at this place, for a test to look at, or null.
func level_button(index: int) -> Button:
	return _levels.button(index)


func next_button() -> Button:
	return _end.next_button()


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where on the screen a tip about throwing points: low in the middle,
## where a thumb would pull back from.
func drag_spot() -> Vector2:
	var size := _root.get_viewport_rect().size
	return Vector2(size.x * 0.5, size.y * 0.88)


## Where the count of gold left is, for a tip to point at.
func gold_spot() -> Variant:
	return UiParts.centre_of(_gold)


func _close_end() -> void:
	_end.close()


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
	_balls = UiParts.small_label()
	_balls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_balls)
	_gold = UiParts.small_label()
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_gold)
