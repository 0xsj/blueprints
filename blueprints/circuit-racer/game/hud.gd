class_name RaceHud
extends CanvasLayer
## The on-screen parts for a wide screen: the track, the lap, the place
## and the time at the top left; the countdown large in the middle; and an
## arrow low at each side, where a thumb is held to steer. Between races a
## sheet lists the tracks, and another says how a race went. It shows what
## it is given and reports presses through signals; it holds no game state.

signal level_pressed(index: int)
signal next_pressed
signal again_pressed
signal levels_pressed
signal pause_pressed
## A sheet opened or closed. While one is open it covers the corner where
## the pause button is, and the list of tracks has one of its own.
signal sheet_shown(open: bool)

const _MARGIN := 20
const _SIDE_WIDTH := 330
const _HINT := 96

var _root: MarginContainer
var _name: Label
var _lap: Label
var _place: Label
var _time: Label
var _count: Label
var _hints: Dictionary = {}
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
	_count = UiParts.outlined_label(120)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_count)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	_hints[-1] = _add_hint(bottom, 180.0)
	var between := Control.new()
	between.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	between.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(between)
	_hints[1] = _add_hint(bottom, 0.0)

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


## Shows the race as it is now. [param steering] is which way the player
## is steering, -1, 0 or 1, and lights the arrow on that side.
func show_state(run: RaceRun, steering: int = 0) -> void:
	var car := run.player()
	_name.text = tr("%d  ·  %s") % [run.track_index + 1, tr(run.track["name"])]
	_lap.text = tr("Lap %d of %d") % [run.lap_of(car), run.laps()]
	_place.text = tr("Place %d of %d") % [run.place_of(car), run.cars.size()]
	_time.text = clock_text(run.seconds())
	var left := run.countdown_left()
	if left > 0.0:
		_count.text = str(ceili(left))
	elif run.seconds() < 1.0 and not run.is_over:
		_count.text = tr("Go!")
	else:
		_count.text = ""
	for side: int in _hints:
		(_hints[side] as Control).modulate.a = 0.95 if side == steering else 0.45


## Seconds written as minutes, seconds and tenths, such as 1:05.3.
static func clock_text(seconds: float) -> String:
	var tenths := maxi(int(floor(seconds * 10.0 + 0.0001)), 0)
	return "%d:%02d.%d" % [tenths / 600, (tenths / 10) % 60, tenths % 10]


## Opens the list of tracks.
func open_levels(tracks: Array, progress: LevelProgress) -> void:
	_end.close()
	var was_open := _levels.is_open()
	_levels.open(tracks, progress)
	if not was_open:
		sheet_shown.emit(true)


## Says how a race went, with the stars it won, none for one not placed.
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


func level_button(index: int) -> Button:
	return _levels.button(index)


## What the large words in the middle say now, for a test to read.
func count_text() -> String:
	return _count.text


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where the arrow on a side is, -1 for the left and 1 for the right, for
## a tip to point at.
func hint_spot(side: int) -> Variant:
	return UiParts.centre_of(_hints[side])


func _add_hint(parent: Control, degrees: float) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(_HINT, _HINT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate.a = 0.45
	parent.add_child(panel)
	var arrow := UiArrow.create(44.0)
	arrow.degrees = degrees
	arrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(arrow)
	return panel


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_name = Label.new()
	box.add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_lap = UiParts.small_label()
	row.add_child(_lap)
	_place = UiParts.small_label()
	_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_place)
	_time = UiParts.small_label()
	box.add_child(_time)
