class_name PushHud
extends CanvasLayer
## The on-screen parts for a wide screen: the level and the moves at the
## top left, Undo, Start again and Levels at the bottom left, and four
## arrows at the bottom right for a player who would sooner press than
## swipe. Between levels a sheet lists them all, and another says how a
## level went. It shows what it is given and reports presses through
## signals; it holds no game state.

signal step_pressed(direction: Vector2i)
signal undo_pressed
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
const _ARROW := 84

var _root: MarginContainer
var _name: Label
var _moves: Label
var _par: Label
var _undo: Button
var _arrows: Dictionary = {}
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
	_build_arrows(bottom)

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


## Shows the board as it is now.
func show_state(board: PushBoard) -> void:
	_name.text = tr("%d  ·  %s") % [board.level_index + 1, tr(board.level["name"])]
	_moves.text = tr("Moves: %d") % board.moves
	_par.text = tr("Three stars: %d") % int(board.level["par"])
	_undo.disabled = not board.can_undo()


## Opens the list of levels.
func open_levels(levels: Array, progress: LevelProgress) -> void:
	_end.close()
	var was_open := _levels.is_open()
	_levels.open(levels, progress)
	if not was_open:
		sheet_shown.emit(true)


## Says how a level went, with the stars it won.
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


func undo_button() -> Button:
	return _undo


## The button for the level at this place, for a test to look at, or null.
func level_button(index: int) -> Button:
	return _levels.button(index)


## The arrow button that steps this way, for a test to press, or null.
func arrow_button(direction: Vector2i) -> Button:
	return _arrows.get(direction)


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where the arrows are, for a tip about moving to point at.
func arrows_spot() -> Variant:
	return UiParts.centre_of(_arrows[Vector2i.UP])


## Where Undo is, for a tip to point at.
func undo_spot() -> Variant:
	return UiParts.centre_of(_undo)


## Where the count of moves is, for a tip to point at.
func moves_spot() -> Variant:
	return UiParts.centre_of(_moves)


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
	_moves = UiParts.small_label()
	_moves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_moves)
	_par = UiParts.small_label()
	_par.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_par)


func _build_actions(parent: Control) -> void:
	var actions := HBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_END
	actions.add_theme_constant_override("separation", 12)
	parent.add_child(actions)
	_undo = UiTheme.button("Undo", 120)
	_undo.pressed.connect(undo_pressed.emit)
	actions.add_child(_undo)
	var again := UiTheme.button("Start again", 180)
	again.pressed.connect(again_pressed.emit)
	actions.add_child(again)
	var levels := UiTheme.button("Levels", 140)
	levels.pressed.connect(levels_pressed.emit)
	actions.add_child(levels)


## Four arrows in a cross: up over left, down and right.
func _build_arrows(parent: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_SHRINK_END
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	var cells: Array = [null, Vector2i.UP, null, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT]
	for cell: Variant in cells:
		if cell == null:
			var empty := Control.new()
			empty.custom_minimum_size = Vector2(_ARROW, _ARROW)
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(empty)
			continue
		var direction: Vector2i = cell
		var button := UiTheme.button("", _ARROW)
		button.custom_minimum_size = Vector2(_ARROW, _ARROW)
		button.pressed.connect(step_pressed.emit.bind(direction))
		var arrow := UiArrow.create(34.0)
		# An arrow's 0 is to the right and 90 is up; a board's up is -y.
		arrow.degrees = rad_to_deg(atan2(-float(direction.y), float(direction.x)))
		arrow.set_anchors_preset(Control.PRESET_CENTER)
		arrow.position -= arrow.custom_minimum_size / 2.0
		button.add_child(arrow)
		grid.add_child(button)
		_arrows[direction] = button
