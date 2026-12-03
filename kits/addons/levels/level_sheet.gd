class_name LevelSheet
extends RefCounted
## The list a game with levels is played from: a sheet with the stars won
## so far and a button for every level, showing its number and its stars,
## or Locked while it cannot be played. Add [member sheet] to the HUD and
## keep this object. It shows what it is given and reports presses; it
## holds no progress of its own. The contract is
## contracts/behavior/levels.md.

## The player pressed a level that is open.
signal level_pressed(index: int)
## The player pressed the pause button in the sheet's corner, which stands
## in for the shell's, since the sheet covers that.
signal pause_pressed

const WIDTH := 960
const _HEIGHT := 430
const _COLUMNS := 4
const _BUTTON := Vector2(214, 124)

var sheet: UiSheet

var _total: Label
var _grid: GridContainer
var _buttons: Array[Button] = []


## [param title] heads the list, in English: a game whose levels are
## tracks or songs says so here and has the word in its own translations.
func _init(theme: Theme, title: String = "Levels") -> void:
	sheet = UiSheet.create(theme, WIDTH, title)
	sheet.add_corner_button("II", "Pause").pressed.connect(pause_pressed.emit)
	_total = Label.new()
	_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.content.add_child(_total)
	var list := sheet.add_snug_list(_HEIGHT)
	_grid = GridContainer.new()
	_grid.columns = _COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	list.add_child(_grid)


## Fills the list and opens the sheet. [param levels] has a dictionary for
## each level, in order, with its id (StringName) and its name (String).
func open(levels: Array, progress: LevelProgress) -> void:
	_total.text = sheet.tr("Stars: %d of %d") % [progress.total_stars(), progress.most_stars()]
	UiParts.clear(_grid)
	_buttons.clear()
	for index in levels.size():
		_add(levels[index], index, progress)
	sheet.open()


func close() -> void:
	sheet.visible = false


func is_open() -> bool:
	return sheet.visible


## The button for the level at this place, for a test to look at, or null.
func button(index: int) -> Button:
	return _buttons[index] if index >= 0 and index < _buttons.size() else null


func _add(level: Dictionary, index: int, progress: LevelProgress) -> void:
	var made := UiTheme.button("", int(_BUTTON.x))
	made.custom_minimum_size = _BUTTON
	made.disabled = not progress.is_open(index)
	made.tooltip_text = sheet.tr(level["name"])
	made.pressed.connect(level_pressed.emit.bind(index))
	var inside := VBoxContainer.new()
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 6)
	made.add_child(inside)
	var number := Label.new()
	number.text = str(index + 1)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.make_title(number, 34)
	inside.add_child(number)
	if made.disabled:
		number.modulate.a = 0.4
		var locked := UiParts.small_label("Locked")
		locked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		locked.modulate.a = 0.6
		inside.add_child(locked)
	else:
		inside.add_child(StarRow.create(progress.stars(level["id"]), 26.0))
	_grid.add_child(made)
	_buttons.append(made)
