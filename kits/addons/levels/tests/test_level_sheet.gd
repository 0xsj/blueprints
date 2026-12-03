extends TestCase

const LEVELS := [
	{"id": &"one", "name": "One"},
	{"id": &"two", "name": "Two"},
	{"id": &"three", "name": "Three"},
]


func _ids() -> Array[StringName]:
	return [&"one", &"two", &"three"]


func _open(progress: LevelProgress) -> LevelSheet:
	var list := LevelSheet.new(UiTheme.build())
	SceneHarness.add(list.sheet)
	list.open(LEVELS, progress)
	return list


func _labels(control: Control) -> Array:
	return control.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)


func test_the_list_has_a_button_for_every_level() -> void:
	var progress := LevelProgress.create(_ids())
	progress.record(&"one", 2)
	var list := _open(progress)
	check(list.is_open())
	check_eq(list.sheet.title(), "Levels")
	check(_labels(list.sheet).has("Stars: 2 of 9"), str(_labels(list.sheet)))
	check(not list.button(0).disabled and not list.button(1).disabled)
	check(list.button(2).disabled, "the one after a level not cleared is locked")
	check(list.button(3) == null and list.button(-1) == null)
	check_eq(_labels(list.button(0)), ["1"])
	check_eq(_labels(list.button(2)), ["3", "Locked"])
	var stars := list.button(0).find_children("*", "StarRow", true, false)
	check_eq(stars.size(), 1)
	check_eq((stars[0] as StarRow).won, 2)
	check(list.button(2).find_children("*", "StarRow", true, false).is_empty())
	check_eq(list.button(1).tooltip_text, "Two")
	SceneHarness.close(list.sheet)


func test_presses_are_reported_by_place() -> void:
	var list := _open(LevelProgress.create(_ids()))
	var pressed: Array = []
	list.level_pressed.connect(func(index: int) -> void: pressed.append(index))
	list.button(0).pressed.emit()
	check_eq(pressed, [0])
	var paused := [0]
	list.pause_pressed.connect(func() -> void: paused[0] += 1)
	for node in list.sheet.find_children("*", "Button", true, false):
		if (node as Button).text == "II":
			(node as Button).pressed.emit()
	check_eq(paused[0], 1, "the corner button asks for a pause")
	SceneHarness.close(list.sheet)


func test_opening_again_shows_new_progress() -> void:
	var progress := LevelProgress.create(_ids())
	var list := _open(progress)
	check(list.button(1).disabled)
	progress.record(&"one", 3)
	list.open(LEVELS, progress)
	check(not list.button(1).disabled)
	check_eq(list.sheet.find_children("*", "Button", true, false).size(), 4, "no button twice")
	list.close()
	check(not list.is_open())
	SceneHarness.close(list.sheet)


func test_a_star_row_is_as_wide_as_its_stars() -> void:
	var row := StarRow.create(1, 20.0)
	check_eq(row.won, 1)
	check_near(row.get_minimum_size().x, 20.0 * 3 + 4.0 * 2, 0.001)
	check_near(row.get_minimum_size().y, 20.0, 0.001)
	row.free()


func test_the_end_sheet_says_how_a_level_went() -> void:
	var end := LevelEndSheet.new(UiTheme.build())
	SceneHarness.add(end.sheet)
	check(not end.is_open())
	end.open("Level cleared", "In 3 moves.", 2, true)
	check(end.is_open())
	check_eq(end.title(), "Level cleared")
	check_eq(end.text(), "In 3 moves.")
	check_eq(end.stars_shown(), 2)
	check(end.next_button().visible)
	end.open("Out of moves", "Bad luck.", 0, false)
	check_eq(end.title(), "Out of moves")
	check_eq(end.stars_shown(), 0, "a level lost shows no stars")
	check(not end.next_button().visible)
	end.close()
	check(not end.is_open())
	SceneHarness.close(end.sheet)


func test_the_end_sheets_buttons_are_reported() -> void:
	var end := LevelEndSheet.new(UiTheme.build())
	SceneHarness.add(end.sheet)
	end.open("Level cleared", "", 3, true)
	var heard: Array[String] = []
	end.next_pressed.connect(func() -> void: heard.append("next"))
	end.again_pressed.connect(func() -> void: heard.append("again"))
	end.levels_pressed.connect(func() -> void: heard.append("levels"))
	for text: String in ["Next level", "Try again", "Levels"]:
		for node in end.sheet.find_children("*", "Button", true, false):
			if (node as Button).text == text:
				(node as Button).pressed.emit()
	check_eq(heard, ["next", "again", "levels"] as Array[String])
	SceneHarness.close(end.sheet)
