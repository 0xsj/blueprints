class_name StoryHud
extends CanvasLayer
## The on-screen parts for a wide screen: a panel down the right with the
## passage's words, which scroll when there are many, and under them a
## button for each choice open; and at the top left what the reader is
## carrying and how many endings they have found, which is a button that
## lists them. At an ending the panel names it and offers the story
## again. It shows what it is given and reports presses through signals;
## it holds no game state.

## The reader pressed a choice: its place among the passage's choices.
signal choice_pressed(index: int)
signal again_pressed
## The list of endings opened or closed. While it is open it covers the
## story, and the shell's pause button is put away.
signal sheet_shown(open: bool)

const _MARGIN := 20
## The share of the screen's width the panel takes, and the least and
## most it is across.
const _PANEL_SHARE := 0.46
const _PANEL_LEAST := 420.0
const _PANEL_MOST := 620.0

var _root: MarginContainer
var _facts: VBoxContainer
var _stats: Label
var _found: Button
var _endings: UiSheet
var _ending_list: VBoxContainer
var _ending_rows: Array[Label] = []
var _shown_story: StoryDefinitions
var _shown_progress: StoryProgress
var _panel: PanelContainer
var _heading: Label
var _scroll: ScrollContainer
var _words: Label
var _choices: VBoxContainer
var _choice_buttons: Array[Button] = []
var _again: Button
var _overlay: UiSheet
var _overlay_body: Label


func _ready() -> void:
	var theme := UiTheme.build()
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var across := HBoxContainer.new()
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(across)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(left)
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(chip)
	_facts = VBoxContainer.new()
	_facts.add_theme_constant_override("separation", 2)
	chip.add_child(_facts)
	_stats = UiParts.small_label()
	_facts.add_child(_stats)
	_found = UiTheme.button("")
	_found.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_found.pressed.connect(open_endings)
	_facts.add_child(_found)

	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(right)
	# Room for the shell's pause button in the corner.
	var corner := Control.new()
	corner.custom_minimum_size.y = 100
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(corner)
	_panel = PanelContainer.new()
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)
	_heading = Label.new()
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.make_title(_heading, 30)
	column.add_child(_heading)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_words = UiParts.small_label()
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_words)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	column.add_child(_choices)
	_again = UiTheme.button("Read it again")
	_again.custom_minimum_size.y = 60
	_again.pressed.connect(again_pressed.emit)
	column.add_child(_again)

	_endings = UiSheet.create(theme, 640, "Endings")
	add_child(_endings)
	_ending_list = _endings.add_snug_list(380)
	_endings.add_close_button("Close")
	_endings.closed.connect(sheet_shown.emit.bind(false))
	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)
	SafeArea.follow(_root, _MARGIN)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Shows the reading as it is now: the passage, the choices open, and what
## the reader has to show for it so far.
func show_state(run: StoryRun, progress: StoryProgress) -> void:
	_fit()
	_shown_story = run.content
	_shown_progress = progress
	var passage := run.passage()
	var ending: String = passage["ending"]
	_heading.text = ending
	_heading.visible = not ending.is_empty()
	_words.text = passage["text"]
	_scroll.scroll_vertical = 0
	UiParts.clear(_choices)
	_choice_buttons.clear()
	for choice in run.choices():
		var button := UiTheme.button(choice["text"])
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.y = 60
		button.add_theme_font_size_override("font_size", 22)
		button.pressed.connect(choice_pressed.emit.bind(int(choice["index"])))
		_choices.add_child(button)
		_choice_buttons.append(button)
	_again.visible = run.is_over()
	var shown := PackedStringArray()
	for id in run.content.stat_ids:
		var described := run.content.stat(id)
		if described["shown"]:
			shown.append("%s: %d" % [tr(described["name"]), run.stat(id)])
	_stats.text = "  ·  ".join(shown)
	_stats.visible = not shown.is_empty()
	_found.text = tr("Endings found: %d of %d") % [progress.found_count(), progress.ending_count()]


## Opens the list of the story's endings: the title of each one found,
## in the story's order, and a line that says so for each one not.
func open_endings() -> void:
	if _shown_story == null or _endings.is_open():
		return
	UiParts.clear(_ending_list)
	_ending_rows.clear()
	for id in _shown_story.ending_ids:
		var found := _shown_progress.has_found(id)
		var row := Label.new()
		row.text = _shown_story.passage(id)["ending"] if found else "Not found yet"
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.modulate.a = 1.0 if found else 0.55
		_ending_list.add_child(row)
		_ending_rows.append(row)
	_endings.open()
	sheet_shown.emit(true)


func close_endings() -> void:
	_endings.close()


func endings_open() -> bool:
	return _endings.is_open()


## What the list of endings says, a line to an ending, for a test to read.
func ending_lines() -> Array[String]:
	var lines: Array[String] = []
	for row in _ending_rows:
		lines.append(row.text)
	return lines


func found_button() -> Button:
	return _found


## The words of the passage on show, for a test to read.
func words() -> String:
	return _words.text


## The ending named, or nothing while the story goes on.
func heading() -> String:
	return _heading.text if _heading.visible else ""


func choice_count() -> int:
	return _choice_buttons.size()


## The button for the choice at this place among those open, or null.
func choice_button(place: int) -> Button:
	return _choice_buttons[place] if place >= 0 and place < _choice_buttons.size() else null


func again_button() -> Button:
	return _again


func stats_text() -> String:
	return _stats.text if _stats.visible else ""


func found_text() -> String:
	return _found.text


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where the first choice is, for a tip to point at, or null.
func choice_spot() -> Variant:
	return UiParts.centre_of(_choice_buttons[0]) if not _choice_buttons.is_empty() else null


## Keeps the panel a share of the screen's width.
func _fit() -> void:
	if _panel == null or not is_inside_tree():
		return
	var width := get_viewport().get_visible_rect().size.x
	_panel.custom_minimum_size.x = clampf(width * _PANEL_SHARE, _PANEL_LEAST, _PANEL_MOST)
