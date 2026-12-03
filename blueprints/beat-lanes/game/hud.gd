class_name RhythmHud
extends CanvasLayer
## The on-screen parts for a wide screen: the song, the score and the run
## of notes at the top left, how the last note went large in the middle,
## and a bar along the top for how far through the song it is. The whole
## screen is the instrument, which the scene reads; there are no buttons
## over the lanes. Between songs a sheet lists them, and another says how one went.
## It shows what it is given and reports presses through signals; it
## holds no game state.

signal level_pressed(index: int)
signal next_pressed
signal again_pressed
signal levels_pressed
signal pause_pressed
## A sheet opened or closed. While one is open it covers the corner where
## the pause button is, and the list of songs has one of its own.
signal sheet_shown(open: bool)

const _MARGIN := 20
const _SIDE_WIDTH := 330
## Seconds the word for how a note went stays up.
const _WORD_SECONDS := 0.5

var _root: MarginContainer
var _name: Label
var _score: Label
var _combo: Label
var _progress: ProgressBar
var _word: Label
var _word_left := 0.0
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
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_name = Label.new()
	box.add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_score = UiParts.small_label()
	_score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_score)
	_combo = UiParts.small_label()
	row.add_child(_combo)
	_progress = UiParts.meter(10)
	_progress.max_value = 1.0
	box.add_child(_progress)
	_word = UiParts.outlined_label(64)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_word.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_word)

	_levels = LevelSheet.new(theme, "Songs")
	add_child(_levels.sheet)
	_levels.level_pressed.connect(level_pressed.emit)
	_levels.pause_pressed.connect(pause_pressed.emit)
	_end = LevelEndSheet.new(theme, "Next song", "Songs")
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


## Shows the go at the song as it is now.
func show_state(run: RhythmRun) -> void:
	_name.text = tr("%d  ·  %s") % [run.song_index + 1, tr(run.song["name"])]
	_score.text = tr("Score: %d") % run.score
	_combo.text = tr("Run: %d  ·  x%d") % [run.combo, run.multiplier()]
	_progress.value = run.progress()


## Says how a note went, large, for a moment: one of the English words
## Perfect, Good, Missed, Held, Let go or Ready, which is translated as it is shown.
func say(word: String) -> void:
	_word.text = word
	_word_left = _WORD_SECONDS


## The word on show now, for a test to read; empty once it has gone.
func word() -> String:
	return _word.text


## Opens the list of songs.
func open_levels(songs: Array, progress: LevelProgress) -> void:
	_end.close()
	var was_open := _levels.is_open()
	_levels.open(songs, progress)
	if not was_open:
		sheet_shown.emit(true)


## Says how a song went, with the stars it won.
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


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


func _process(delta: float) -> void:
	if _word_left > 0.0:
		_word_left -= delta
		if _word_left <= 0.0:
			_word.text = ""
