extends TestCase


func test_a_stick_not_held_points_nowhere() -> void:
	var stick := ThumbStick.new()
	check_eq(stick.direction(), Vector2.ZERO)
	stick.moved(Vector2(500, 500))
	check_eq(stick.direction(), Vector2.ZERO, "a drag with no touch before it is nothing")
	check(not stick.is_held())
	stick.free()


func test_the_direction_is_from_where_the_thumb_went_down() -> void:
	var stick := ThumbStick.new()
	stick.pressed(Vector2(200, 400))
	check(stick.is_held())
	check_eq(stick.direction(), Vector2.ZERO)
	stick.moved(Vector2(245, 400))
	check(stick.direction().is_equal_approx(Vector2(0.5, 0.0)), "half the reach is half a push")
	stick.moved(Vector2(200, 310))
	check(stick.direction().is_equal_approx(Vector2(0.0, -1.0)), "up the screen")
	stick.moved(Vector2(900, 400))
	check_near(stick.direction().length(), 1.0, 0.0001, "never more than a full push")
	stick.moved(Vector2(205, 402))
	check_eq(stick.direction(), Vector2.ZERO, "a twitch is not a push")
	stick.released()
	check_eq(stick.direction(), Vector2.ZERO)
	stick.free()
