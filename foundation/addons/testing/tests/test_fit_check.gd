extends TestCase
## FitCheck on screens made for the purpose: one that fits, and one of each
## way of not fitting.

var _root: Control


func _screen() -> Control:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	SceneHarness.add(_root)
	return _root


func _problems() -> Array[String]:
	FitCheck.settle(_root)
	var found := FitCheck.problems(_root)
	SceneHarness.close(_root)
	return found


func _button(text: String, width: float) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 60)
	return button


func test_a_screen_that_fits_has_no_problems() -> void:
	var column := VBoxContainer.new()
	column.position = Vector2(40, 40)
	_screen().add_child(column)
	column.add_child(_button("Feed", 200))
	var label := Label.new()
	label.text = "Coins 12"
	column.add_child(label)
	check_eq(_problems(), [] as Array[String])


func test_a_button_that_cuts_its_text_off_is_reported() -> void:
	var button := _button("A good deal too long to fit here", 90)
	button.clip_text = true
	button.position = Vector2(40, 40)
	_screen().add_child(button)
	var found := _problems()
	check_eq(found.size(), 1)
	check(found[0].contains("is cut off"), str(found))
	check(found[0].contains("A good deal"), "the report names the text")


func test_the_same_button_wide_enough_is_not() -> void:
	var button := _button("Short", 200)
	button.clip_text = true
	button.position = Vector2(40, 40)
	_screen().add_child(button)
	check_eq(_problems(), [] as Array[String])


func test_a_label_showing_fewer_lines_than_it_has_is_reported() -> void:
	var label := Label.new()
	label.text = "One long line after another that has to wrap several times over"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = 1
	label.custom_minimum_size.x = 160
	label.position = Vector2(40, 40)
	_screen().add_child(label)
	var found := _problems()
	check_eq(found.size(), 1)
	check(found[0].contains("lines show"), str(found))


func test_a_row_too_wide_for_the_screen_is_reported() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(40, 40)
	_screen().add_child(row)
	for index in 8:
		row.add_child(_button("Button %d" % index, 200))
	var found := _problems()
	check(found.size() >= 1 and found.size() < 8, "only those off the screen: %d" % found.size())
	check(found[0].contains("runs off the screen"), str(found))


func test_a_wrapped_button_grows_and_pushes_what_follows() -> void:
	var column := VBoxContainer.new()
	column.position = Vector2(40, 560)
	_screen().add_child(column)
	var wordy := _button("Words enough to need four or five lines in so narrow a button", 150)
	wordy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(wordy)
	column.add_child(_button("Below", 150))
	FitCheck.settle(_root)
	check(wordy.size.y >= 100.0, "the button is as tall as its text: %d" % wordy.size.y)
	var found := _problems()
	check(found.size() >= 1 and found[-1].contains("'Below' runs off the screen"), str(found))


func test_text_out_of_its_panel_is_reported() -> void:
	var panel := Panel.new()
	panel.position = Vector2(40, 40)
	panel.size = Vector2(200, 100)
	_screen().add_child(panel)
	var label := Label.new()
	label.text = "A line much longer than the panel it was put in"
	label.position = Vector2(10, 10)
	panel.add_child(label)
	var found := _problems()
	check_eq(found.size(), 1)
	check(found[0].contains("runs out of its panel"), str(found))


func test_what_scrolls_hidden_or_set_free_is_let_be() -> void:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(40, 40)
	scroll.size = Vector2(300, 200)
	_screen().add_child(scroll)
	var list := VBoxContainer.new()
	scroll.add_child(list)
	for index in 30:
		list.add_child(_button("Row %d" % index, 200))
	var hidden := _button("Hidden", 200)
	hidden.position = Vector2(5000, 40)
	hidden.visible = false
	_root.add_child(hidden)
	var drifting := Label.new()
	drifting.text = "+25"
	drifting.position = Vector2(-300, 40)
	drifting.set_meta(FitCheck.FREE, true)
	_root.add_child(drifting)
	check_eq(_problems(), [] as Array[String])
