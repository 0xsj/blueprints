extends TestCase
## The text size setting: what each choice enlarges the interface by, and
## what a screen learns of the room it has lost.


func _window() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _node() -> Node:
	var node := Node.new()
	_window().add_child(node)
	return node


func test_each_choice_is_larger_than_the_last() -> void:
	check_near(TextSize.factor(TextSize.STANDARD), 1.0, 1e-6)
	check(TextSize.factor(TextSize.LARGE) > 1.0)
	check(TextSize.factor(TextSize.LARGEST) > TextSize.factor(TextSize.LARGE))
	for choice in TextSize.CHOICES:
		check((TextSize.SETTING["options"] as Array).has(choice), "%s is offered" % choice)
		check((TextSize.SETTING["labels"] as Dictionary).has(choice), "%s has a name" % choice)
	check_eq(TextSize.SETTING["default"], TextSize.STANDARD)


func test_what_is_not_a_choice_is_the_standard_size() -> void:
	check_near(TextSize.factor("huge"), 1.0, 1e-6)
	check_near(TextSize.factor(3), 1.0, 1e-6)
	check_near(TextSize.factor(null), 1.0, 1e-6)


func test_a_choice_is_put_on_the_window() -> void:
	var node := _node()
	check_near(TextSize.apply(TextSize.LARGEST, node), TextSize.factor(TextSize.LARGEST), 1e-6)
	check_near(_window().content_scale_factor, TextSize.factor(TextSize.LARGEST), 1e-6)
	check_near(TextSize.apply("nonsense", node), 1.0, 1e-6)
	check_near(_window().content_scale_factor, 1.0, 1e-6)
	node.free()
	check_near(TextSize.apply(TextSize.LARGE, null), 0.0, 1e-6, "no node, nothing done")
	check_near(_window().content_scale_factor, 1.0, 1e-6)


func test_larger_text_leaves_the_interface_less_room() -> void:
	var node := _node()
	FitCheck.settle(node)
	check_eq(TextSize.lost(node), Vector2.ZERO, "none is lost at the standard size")
	check_eq(TextSize.feed_lines(node, 3), 3)
	TextSize.apply(TextSize.LARGEST, node)
	var lost := TextSize.lost(node)
	check(lost.x > 150.0 and lost.y > 90.0, "a sixth of each side is lost: %s" % lost)
	check_eq(TextSize.feed_lines(node, 3), 1, "a feed keeps only its latest line")
	TextSize.apply(TextSize.STANDARD, node)
	check_eq(TextSize.lost(node), Vector2.ZERO)
	check_eq(TextSize.feed_lines(node, 0), 1, "a feed always has a line")
	node.free()
	check_eq(TextSize.lost(null), Vector2.ZERO)


func test_a_sheet_keeps_to_the_screen_it_is_on() -> void:
	var sheet := UiSheet.create(UiTheme.build(), 1000, "Wide")
	var list := sheet.add_list(500)
	_window().add_child(sheet)
	FitCheck.settle(sheet)
	sheet.open()
	var scroll := list.get_parent() as ScrollContainer
	check_near(
		sheet.content.custom_minimum_size.x, 1000.0, 0.5, "as wide as asked when there is room"
	)
	check_near(scroll.custom_minimum_size.y, 500.0, 0.5)
	TextSize.apply(TextSize.LARGEST, sheet)
	sheet.fit()
	var room := sheet.get_viewport().get_visible_rect().size
	check(sheet.content.custom_minimum_size.x < room.x, "narrower than the screen")
	check(scroll.custom_minimum_size.y < 500.0, "and its list is shorter")
	check(scroll.custom_minimum_size.y >= 120.0, "but still a list")
	FitCheck.settle(sheet)
	var misfits := FitCheck.problems(sheet)
	check(misfits.is_empty(), "the sheet fits: %s" % [misfits])
	TextSize.apply(TextSize.STANDARD, sheet)
	sheet.fit()
	check_near(sheet.content.custom_minimum_size.x, 1000.0, 0.5, "and wide again afterwards")
	sheet.free()


func test_a_snug_list_hugs_its_rows_until_they_are_too_many() -> void:
	var sheet := UiSheet.create(UiTheme.build(), 600, "Rows")
	var list := sheet.add_snug_list(300)
	_window().add_child(sheet)
	var snug := list.get_parent().get_parent() as Control
	for row in 2:
		list.add_child(UiTheme.button("Row %d" % row))
	FitCheck.settle(sheet)
	var two := list.get_combined_minimum_size().y
	check(two > 100.0 and two < 300.0, "two rows need less than the most: %s" % two)
	check_near(snug.get_combined_minimum_size().y, two, 0.5, "so the list is as tall as they are")
	for row in 6:
		list.add_child(UiTheme.button("More %d" % row))
	FitCheck.settle(sheet)
	check_near(snug.get_combined_minimum_size().y, 300.0, 0.5, "eight rows stop at the most")
	TextSize.apply(TextSize.LARGEST, sheet)
	sheet.fit()
	FitCheck.settle(sheet)
	var short := snug.get_combined_minimum_size().y
	check(short < 300.0 and short >= 120.0, "and at less on a shorter screen: %s" % short)
	var misfits := FitCheck.problems(sheet)
	check(misfits.is_empty(), "nothing is cut off, the rows scroll: %s" % [misfits])
	TextSize.apply(TextSize.STANDARD, sheet)
	sheet.free()
