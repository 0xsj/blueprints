class_name UiSheet
extends ColorRect
## A panel in the middle of the screen over a dimmed game: for a choice that
## must be made, a list to buy from, a message. Whatever is behind it cannot
## be touched while it is open. Make one with [method create], add controls
## to [member content], and show it with [method open]. The contract is
## contracts/behavior/ui.md.

signal closed

const _DIM := Color(0, 0, 0, 0.55)
const _CORNER := 22
const _PADDING := 18
## What a sheet leaves of the screen's width on its two sides together, and
## the least height a list is squeezed to.
const _SURROUND := 72
const _LEAST_LIST := 120
## A button in a sheet's heading is smaller than one in the open, to cost
## the sheet little height; still no smaller than a thumb.
const _CORNER_BUTTON := Vector2(84, 72)

## The column the sheet's controls go in, under its title.
var content: VBoxContainer

var _title: Label
var _width := 0
## The height each list was asked for, by its scrolling window.
var _lists := {}
var _snug: Array[SnugList] = []


## A closed sheet [param width] units wide. With a [param title] it has a
## heading; set an empty one and the heading is hidden.
static func create(theme: Theme, width: int, title: String = "") -> UiSheet:
	var sheet := UiSheet.new()
	sheet.theme = theme
	sheet.color = _DIM
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.add_child(centre)
	var panel := PanelContainer.new()
	# Solid, so the controls underneath do not show through.
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SOLID, _CORNER, _PADDING))
	centre.add_child(panel)
	sheet.content = VBoxContainer.new()
	sheet._width = width
	sheet.content.custom_minimum_size = Vector2(width, 0)
	sheet.content.add_theme_constant_override("separation", 12)
	panel.add_child(sheet.content)
	sheet._title = Label.new()
	sheet._title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.make_title(sheet._title, 36)
	sheet.content.add_child(sheet._title)
	sheet.set_title(title)
	return sheet


## A small button for the corner of a sheet, for a game that lays out its
## own heading row. [param tip] says what it does.
static func corner_button(text: String, tip: String = "") -> Button:
	var button := UiTheme.button(text, int(_CORNER_BUTTON.x))
	button.custom_minimum_size = _CORNER_BUTTON
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.tooltip_text = tip
	return button


## Puts a small button at the right of the heading, which stays centred.
## The row is there even when the title is empty.
func add_corner_button(text: String, tip: String = "") -> Button:
	var row := HBoxContainer.new()
	content.add_child(row)
	content.move_child(row, _title.get_index())
	content.remove_child(_title)
	var balance := Control.new()
	balance.custom_minimum_size.x = _CORNER_BUTTON.x
	row.add_child(balance)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title)
	var button := corner_button(text, tip)
	row.add_child(button)
	return button


func set_title(text: String) -> void:
	_title.text = text
	# In a row with a corner button it keeps its place even when empty.
	_title.visible = not text.is_empty() or _title.get_parent() != content


func title() -> String:
	return _title.text


func open() -> void:
	fit()
	visible = true


## Keeps the sheet on the screen it is on: no wider than it, and with lists
## shorter by as much as the screen is shorter than the game was designed
## for, as it is when the player has asked for larger text. Done when the
## sheet is opened and whenever the screen changes.
func fit() -> void:
	if not is_inside_tree():
		return
	var room := get_viewport().get_visible_rect().size
	content.custom_minimum_size.x = minf(_width, maxf(room.x - _SURROUND, 0.0))
	var lost := TextSize.lost(self).y
	for scroll: ScrollContainer in _lists:
		scroll.custom_minimum_size.y = maxf(_lists[scroll] - lost, _LEAST_LIST)
	for snug in _snug:
		snug.lost = lost
		snug.update_minimum_size()


## Hides the sheet and says so, unless it was already closed.
func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


## Adds a column that scrolls up and down inside a window [param height]
## units tall, for a list that may be longer than the screen, and returns
## the column to put the rows in.
func add_list(height: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, height)
	_lists[scroll] = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	return list


## Adds a column that is as tall as what is in it, up to [param most]
## units, and scrolls beyond that; on a shorter screen it gives up what the
## screen has lost. For rows that are usually all on show but may not be in
## a longer language or at a larger text. It goes in [param parent], or in
## [member content] without one. Returns the column to put the rows in.
func add_snug_list(most: int, parent: Control = null) -> VBoxContainer:
	var snug := SnugList.new()
	snug.most = most
	(parent if parent != null else content).add_child(snug)
	_snug.append(snug)
	fit()
	return snug.list


## Adds a button that closes the sheet, and returns it.
func add_close_button(text: String = "Close") -> Button:
	var button := UiTheme.button(text)
	button.pressed.connect(close)
	content.add_child(button)
	return button


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		get_viewport().size_changed.connect(fit)
		fit()
	elif what == NOTIFICATION_EXIT_TREE:
		if get_viewport().size_changed.is_connected(fit):
			get_viewport().size_changed.disconnect(fit)


## A scrolling window that hugs what is in it until it would be too tall.
class SnugList:
	extends Container
	var most := 0.0
	var lost := 0.0
	var list := VBoxContainer.new()
	var _scroll := ScrollContainer.new()

	func _init() -> void:
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(_scroll)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 10)
		_scroll.add_child(list)
		list.minimum_size_changed.connect(update_minimum_size)

	func _get_minimum_size() -> Vector2:
		var room := maxf(most - lost, _LEAST_LIST)
		return Vector2(0.0, minf(list.get_combined_minimum_size().y, room))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			fit_child_in_rect(_scroll, Rect2(Vector2.ZERO, size))
