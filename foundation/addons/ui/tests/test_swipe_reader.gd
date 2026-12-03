extends TestCase


func test_a_swipe_is_said_once_when_the_finger_has_gone_far_enough() -> void:
	var reader := SwipeReader.new()
	reader.pressed(Vector2(100, 100))
	check_eq(reader.moved(Vector2(110, 100)), SwipeReader.NONE, "not far enough yet")
	check_eq(reader.moved(Vector2(140, 104)), SwipeReader.RIGHT)
	check_eq(reader.moved(Vector2(200, 104)), SwipeReader.NONE, "once for each touch")
	check_eq(reader.released(Vector2(220, 104)), SwipeReader.NONE)


func test_the_longer_way_decides_the_direction() -> void:
	var cases := {
		Vector2(-50, 10): SwipeReader.LEFT,
		Vector2(50, -10): SwipeReader.RIGHT,
		Vector2(10, -50): SwipeReader.UP,
		Vector2(-10, 50): SwipeReader.DOWN,
	}
	for travel: Vector2 in cases:
		var reader := SwipeReader.new()
		reader.pressed(Vector2(300, 300))
		check_eq(reader.moved(Vector2(300, 300) + travel), cases[travel], str(travel))


func test_a_quick_flick_counts_when_the_finger_lifts() -> void:
	var reader := SwipeReader.new()
	reader.pressed(Vector2(100, 100))
	check_eq(reader.released(Vector2(100, 30)), SwipeReader.UP)
	reader.pressed(Vector2(100, 100))
	check_eq(reader.released(Vector2(104, 98)), SwipeReader.NONE, "a tap is not a swipe")


func test_nothing_is_said_without_a_press() -> void:
	var reader := SwipeReader.new()
	check_eq(reader.moved(Vector2(500, 0)), SwipeReader.NONE)
	check_eq(reader.released(Vector2(500, 0)), SwipeReader.NONE)
	reader.pressed(Vector2.ZERO)
	reader.released(Vector2.ZERO)
	check_eq(reader.moved(Vector2(500, 0)), SwipeReader.NONE, "the touch is over")
