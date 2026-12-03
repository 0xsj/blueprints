extends TestCase


func test_a_list_can_be_cleared_by_one_of_its_own_buttons() -> void:
	var list := VBoxContainer.new()
	SceneHarness.add(list)
	for index in 3:
		var button := Button.new()
		# What a list built again on a press does: clear, then fill.
		button.pressed.connect(
			func() -> void:
				UiParts.clear(list)
				list.add_child(Label.new())
		)
		list.add_child(button)
	(list.get_child(1) as Button).pressed.emit()
	check_eq(list.get_child_count(), 1, "the three buttons are gone and the new row is there")
	check(list.get_child(0) is Label)
	SceneHarness.close(list)


func test_clearing_an_empty_container_is_nothing() -> void:
	var list := VBoxContainer.new()
	UiParts.clear(list)
	check_eq(list.get_child_count(), 0)
	list.free()
