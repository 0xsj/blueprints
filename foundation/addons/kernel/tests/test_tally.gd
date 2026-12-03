extends TestCase


func test_each_kind_is_counted_by_itself() -> void:
	var tally := Tally.new()
	check_eq(tally.count(&"sparks"), 0, "nothing has happened yet")
	check_eq(tally.note(&"sparks"), 1)
	check_eq(tally.note(&"sparks"), 2)
	check_eq(tally.note(&"steam"), 1)
	check_eq([tally.count(&"sparks"), tally.count(&"steam"), tally.count(&"ash")], [2, 1, 0])
	check_eq(tally.total(), 3)
	check_eq(tally.kinds(), [&"sparks", &"steam"] as Array[StringName])


func test_nothing_is_counted_without_a_kind() -> void:
	var tally := Tally.new()
	check_eq(tally.note(&""), 0)
	check_eq(tally.total(), 0)
	check(tally.kinds().is_empty())


func test_clearing_forgets_everything() -> void:
	var tally := Tally.new()
	tally.note(&"coin")
	tally.clear()
	check_eq([tally.count(&"coin"), tally.total()], [0, 0])
	check_eq(tally.note(&"coin"), 1, "and counting starts again")
