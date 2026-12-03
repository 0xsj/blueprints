class_name LevelEndSheet
extends RefCounted
## The sheet that says how a level went: a heading, the stars won, a line
## or two about it, and Next level, Try again and Levels. Add
## [member sheet] to the HUD and keep this object. The contract is
## contracts/behavior/levels.md.

signal next_pressed
signal again_pressed
signal levels_pressed

const WIDTH := 600

var sheet: UiSheet

var _stars: StarRow
var _body: Label
var _next: Button


## [param next] and [param list] are what the buttons for the next level
## and the list say, in English: a game whose levels are tracks or songs
## says so here and has the words in its own translations.
func _init(theme: Theme, next: String = "Next level", list: String = "Levels") -> void:
	sheet = UiSheet.create(theme, WIDTH, "Level cleared")
	_stars = StarRow.create(0, 56.0)
	sheet.content.add_child(_stars)
	_body = Label.new()
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet.content.add_child(_body)
	_next = UiTheme.button(next)
	_next.pressed.connect(next_pressed.emit)
	sheet.content.add_child(_next)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	sheet.content.add_child(row)
	var again := UiTheme.button("Try again")
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(again_pressed.emit)
	row.add_child(again)
	var levels := UiTheme.button(list)
	levels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	levels.pressed.connect(levels_pressed.emit)
	row.add_child(levels)


## Opens the sheet. [param title] is its heading, in English, to be
## translated as it is shown; [param body] is shown as given. [param won]
## stars are shown, or no row of them for a level lost; [param can_go_on]
## offers the next level.
func open(title: String, body: String, won: int, can_go_on: bool) -> void:
	sheet.set_title(title)
	_body.text = body
	_stars.won = won
	_stars.visible = won > 0
	_next.visible = can_go_on
	sheet.open()


func close() -> void:
	sheet.visible = false


func is_open() -> bool:
	return sheet.visible


func title() -> String:
	return sheet.title()


func text() -> String:
	return _body.text


## How many stars are showing, 0 when the row is hidden.
func stars_shown() -> int:
	return _stars.won if _stars.visible else 0


func next_button() -> Button:
	return _next
