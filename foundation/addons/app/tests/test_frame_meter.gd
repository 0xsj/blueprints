extends TestCase


func test_nothing_is_published_until_a_stretch_has_passed() -> void:
	var meter := FrameMeter.new()
	check_eq(meter.text(), "measuring…")
	for frame in 59:
		check(not meter.add(1.0 / 60.0), "frame %d does not complete a stretch" % frame)
	check_eq(meter.fps, 0.0)


func test_a_steady_second_gives_its_frame_rate() -> void:
	var meter := FrameMeter.new()
	var published := 0
	for frame in 61:
		if meter.add(1.0 / 60.0):
			published += 1
	check_eq(published, 1)
	check_near(meter.fps, 60.0, 0.5)
	check_near(meter.average_ms, 16.67, 0.05)
	check_near(meter.worst_ms, 16.67, 0.05)
	check(meter.text().begins_with("60 fps"), meter.text())


func test_one_slow_frame_shows_as_the_worst_not_the_average() -> void:
	var meter := FrameMeter.new()
	for frame in 30:
		meter.add(0.016)
	meter.add(0.1)
	for frame in 40:
		meter.add(0.016)
	check_near(meter.worst_ms, 100.0, 0.01)
	check(meter.average_ms < 20.0, "the average hardly moves")
	check_near(meter.slowest_ms, 100.0, 0.01)


func test_each_stretch_starts_afresh_but_the_slowest_is_kept() -> void:
	var meter := FrameMeter.new()
	meter.add(0.2)
	for frame in 60:
		meter.add(0.02)
	check_near(meter.worst_ms, 200.0, 0.01)
	for frame in 60:
		meter.add(0.02)
	check_near(meter.worst_ms, 20.0, 0.01, "the next stretch has no slow frame")
	check_near(meter.fps, 50.0, 1.0)
	check_near(meter.slowest_ms, 200.0, 0.01, "the slowest frame is remembered")
	meter.reset()
	check_eq(meter.slowest_ms, 0.0)
	check_eq(meter.text(), "measuring…")


func test_stalls_and_nonsense_are_left_out() -> void:
	var meter := FrameMeter.new()
	check(not meter.add(0.0))
	check(not meter.add(-1.0))
	check(not meter.add(NAN))
	check(not meter.add(INF))
	check(not meter.add(5.0), "five seconds is the app being away, not a frame")
	check_eq(meter.slowest_ms, 0.0)
