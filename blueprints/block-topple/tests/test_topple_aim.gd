extends TestCase


func _content() -> ToppleDefinitions:
	return ToppleDefinitions.new()


func test_a_pull_straight_back_throws_straight() -> void:
	var aim := ToppleAim.from_drag(Vector2(0.0, 100.0), 200.0)
	check_near(aim["turn"], 0.0)
	check_near(aim["power"], 0.5)
	check(aim["thrown"])


func test_a_pull_to_one_side_throws_to_the_other() -> void:
	check_near(ToppleAim.from_drag(Vector2(-50.0, 100.0), 200.0)["turn"], 0.25)
	check_near(ToppleAim.from_drag(Vector2(500.0, 100.0), 200.0)["turn"], -1.0, 1e-9, "held")
	check_near(ToppleAim.from_drag(Vector2(0.0, 900.0), 200.0)["power"], 1.0, 1e-9, "held")


func test_a_short_pull_or_a_push_is_no_throw() -> void:
	check(not ToppleAim.from_drag(Vector2(0.0, 10.0), 200.0)["thrown"])
	check(not ToppleAim.from_drag(Vector2(30.0, -80.0), 200.0)["thrown"], "pushed forward")
	check(not ToppleAim.from_drag(Vector2(0.0, 100.0), 0.0)["thrown"], "no reach")
	check(not ToppleAim.from_drag(Vector2(NAN, 100.0), 200.0)["thrown"])


func test_power_sets_the_speed_and_turn_the_side() -> void:
	var content := _content()
	check_near(ToppleAim.velocity(content, 0.0, 0.0).length(), content.least_speed, 0.001)
	check_near(ToppleAim.velocity(content, 0.0, 1.0).length(), content.most_speed, 0.001)
	check_near(ToppleAim.velocity(content, 0.0, 9.0).length(), content.most_speed, 0.001)
	var straight := ToppleAim.velocity(content, 0.0, 0.5)
	check_near(straight.x, 0.0, 0.001)
	check(straight.z < 0.0 and straight.y > 0.0, "towards the table and a little up")
	check(ToppleAim.velocity(content, 0.5, 0.5).x > 0.0, "a turn to the right goes right")
	check(ToppleAim.velocity(content, -0.5, 0.5).x < 0.0)
	var most := ToppleAim.velocity(content, 1.0, 0.5)
	check_near(rad_to_deg(atan2(most.x, -most.z)), content.most_turn_degrees, 0.01)


func test_the_path_is_the_one_a_falling_body_takes() -> void:
	var points := ToppleAim.path(Vector3(0, 2, 0), Vector3(1, 0, -4), 10.0, 0.1, 5)
	check_eq(points.size(), 5)
	check(points[0].is_equal_approx(Vector3(0.1, 1.95, -0.4)), str(points[0]))
	check(points[4].is_equal_approx(Vector3(0.5, 0.75, -2.0)), str(points[4]))
	check(ToppleAim.path(Vector3.ZERO, Vector3.ZERO, 10.0, 0.1, 0).is_empty())
