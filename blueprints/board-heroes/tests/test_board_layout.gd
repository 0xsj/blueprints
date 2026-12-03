extends TestCase


func test_grid_sizes() -> void:
	check_eq(BoardLayout.grid_size(24), Vector2i(7, 7))
	check_eq(BoardLayout.grid_size(8), Vector2i(3, 3))
	check_eq(BoardLayout.grid_size(10), Vector2i(4, 3))
	check_eq(BoardLayout.grid_size(48), Vector2i(13, 13))
	check_eq(BoardLayout.grid_size(9), Vector2i.ZERO, "an odd loop has no grid")
	check_eq(BoardLayout.grid_size(4), Vector2i.ZERO)


func test_every_even_loop_closes() -> void:
	for count in range(8, 49, 2):
		var placed := BoardLayout.positions(count, 1.0)
		check_eq(placed.size(), count, "%d spaces are all placed" % count)
		var seen := {}
		for index in count:
			seen[placed[index]] = true
			var next := placed[(index + 1) % count]
			check_near(placed[index].distance_to(next), 1.0, 1e-5, "%d: neighbours touch" % count)
		check_eq(seen.size(), count, "%d: no two spaces share a place" % count)


func test_the_loop_starts_near_right_and_runs_clockwise() -> void:
	var placed := BoardLayout.positions(24, 1.0)
	check_eq(placed[0], Vector2(3.0, 3.0))
	check_eq(placed[1], Vector2(2.0, 3.0), "play first runs along the near edge")
	check_eq(placed[6], Vector2(-3.0, 3.0))
	check_eq(placed[12], Vector2(-3.0, -3.0))
	check_eq(placed[18], Vector2(3.0, -3.0))
	check_eq(placed[23], Vector2(3.0, 2.0))


func test_the_board_is_centred() -> void:
	for count in [8, 10, 24, 9, 15]:
		var total := Vector2.ZERO
		for point in BoardLayout.positions(count, 2.0):
			total += point
		check_near(total.length(), 0.0, 1e-3, "%d spaces balance round the origin" % count)


func test_outward_points_off_the_board() -> void:
	var facing := BoardLayout.outward(24)
	check_eq(facing.size(), 24)
	check_eq(facing[3], Vector2.DOWN, "the near row faces the camera")
	check_eq(facing[9], Vector2.LEFT)
	check_eq(facing[15], Vector2.UP)
	check_eq(facing[21], Vector2.RIGHT)
	check_eq(facing[0], Vector2.DOWN, "a corner faces one way")
	var placed := BoardLayout.positions(24, 1.0)
	for index in 24:
		check(facing[index].dot(placed[index]) > 0.0, "space %d faces away from the middle" % index)


func test_an_odd_loop_sits_on_a_circle() -> void:
	var placed := BoardLayout.positions(9, 1.0)
	check_eq(placed.size(), 9)
	var radius := placed[0].length()
	for point in placed:
		check_near(point.length(), radius, 1e-5)
	check(placed[0].distance_to(placed[1]) > 0.6, "neighbours do not overlap")
	check(placed[0].y > 0.0, "the first space is nearest the camera")
	check(placed[1].x < 0.0, "play runs clockwise seen from above")
	check_near(BoardLayout.outward(9)[0].dot(placed[0].normalized()), 1.0, 1e-5)


func test_extent_and_inside() -> void:
	check_eq(BoardLayout.extent(24, 1.0), Vector2(7.0, 7.0))
	check_eq(BoardLayout.inside(24, 1.0), Vector2(5.0, 5.0))
	check_eq(BoardLayout.extent(10, 2.0), Vector2(8.0, 6.0))
	check(BoardLayout.extent(9, 1.0).x > 2.0, "a circle has a size too")
	check_eq(BoardLayout.extent(0, 1.0), Vector2.ZERO)


func test_path_forward_and_back() -> void:
	check_eq(BoardLayout.path(8, 6, 3), [7, 0, 1] as Array[int])
	check_eq(BoardLayout.path(8, 1, -2), [0, 7] as Array[int])
	check_eq(BoardLayout.path(8, 3, 0), [] as Array[int])
	check_eq(BoardLayout.path(0, 3, 2), [] as Array[int])


func test_shortest_path() -> void:
	check_eq(BoardLayout.shortest_path(8, 7, 1), [0, 1] as Array[int])
	check_eq(BoardLayout.shortest_path(8, 1, 7), [0, 7] as Array[int])
	check_eq(BoardLayout.shortest_path(8, 0, 4), [1, 2, 3, 4] as Array[int], "a tie goes forward")
	check_eq(BoardLayout.shortest_path(8, 2, 2), [] as Array[int])
