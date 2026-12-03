extends TestCase


func test_a_floor_is_a_chain_of_rooms_that_do_not_touch() -> void:
	for seed_value in 30:
		var floor := CrawlFloor.build(7, SeededRng.new(seed_value))
		check_eq(floor.rooms.size(), 7)
		check_eq(floor.open.size(), 13, "and a passage between each two")
		for index in floor.rooms.size():
			for other in range(index + 1, floor.rooms.size()):
				check(
					not floor.rooms[index].grow(1.0).intersects(floor.rooms[other]),
					"seed %d: rooms %d and %d stand apart" % [seed_value, index, other]
				)
		for index in range(1, floor.rooms.size()):
			var from := floor.middle(index - 1)
			var to := floor.middle(index)
			check_near(from.distance_to(to), CrawlFloor.PITCH, 1e-6, "neighbours are a pitch apart")
			check(
				floor.is_clear(from, to, 0.7),
				"seed %d: the way to room %d is clear" % [seed_value, index]
			)


func test_the_same_seed_lays_the_same_floor() -> void:
	var one := CrawlFloor.build(6, SeededRng.new(4))
	var two := CrawlFloor.build(6, SeededRng.new(4))
	check_eq(one.rooms, two.rooms)
	check(one.rooms != CrawlFloor.build(6, SeededRng.new(5)).rooms)
	check_eq(CrawlFloor.build(0, SeededRng.new(1)).rooms.size(), 2, "never fewer than two rooms")


func _two_rooms() -> CrawlFloor:
	var floor := CrawlFloor.new()
	floor.rooms = [Rect2(-6, -6, 12, 12), Rect2(16, -6, 12, 12)]
	floor.open = [floor.rooms[0], floor.rooms[1], Rect2(0, -2, 22, 4)]
	return floor


func test_a_body_stands_only_where_there_is_floor() -> void:
	var floor := _two_rooms()
	check(floor.is_open(Vector2.ZERO))
	check(floor.is_open(Vector2(5.9, 5.9)))
	check(not floor.is_open(Vector2(5.9, 5.9), 0.5), "a body does not fit in the corner")
	check(floor.is_open(Vector2(11, 0), 0.5), "it does in the passage")
	check(not floor.is_open(Vector2(11, 3), 0.5), "not in the wall beside it")
	check(not floor.is_open(Vector2(40, 0)))
	check_eq(floor.room_at(Vector2(1, 1)), 0)
	check_eq(floor.room_at(Vector2(20, 1)), 1)
	check_eq(floor.room_at(Vector2(12, 0)), 1, "in the passage, the nearer room")
	check_eq(floor.middle(1), Vector2(22, 0))
	check_eq(floor.middle(9), Vector2(22, 0))


func test_walking_slides_along_walls_and_is_eased_through_a_doorway() -> void:
	var floor := _two_rooms()
	check_eq(floor.slide(Vector2.ZERO, Vector2(1, 0), 0.5), Vector2(1, 0))
	var along := floor.slide(Vector2(5.4, 4.0), Vector2(0.2, 0.2), 0.5)
	check_eq(along, Vector2(5.4, 4.2), "along the wall")
	var corner := floor.slide(Vector2(5.4, 5.4), Vector2(0.2, 0.2), 0.5)
	check_eq(corner, Vector2(5.4, 5.4), "a corner stops")
	# Just beside the doorway, walking straight at the wall.
	var eased := floor.slide(Vector2(5.4, 1.7), Vector2(0.2, 0.0), 0.5)
	check(eased.y < 1.7 and is_equal_approx(eased.x, 5.4), "eased towards the opening: %s" % eased)
	for step in 20:
		eased = floor.slide(eased, Vector2(0.2, 0.0), 0.5)
	check(eased.x > 7.0, "and then through it: %s" % eased)
	var far := floor.slide(Vector2(5.4, 4.0), Vector2(0.2, 0.0), 0.5)
	check_eq(far, Vector2(5.4, 4.0), "but not from far along the wall")


func test_the_nearest_standing_place_is_found() -> void:
	var floor := _two_rooms()
	check_eq(floor.nearest_open(Vector2(1, 1), 0.5), Vector2(1, 1))
	check_eq(floor.nearest_open(Vector2(5.9, 0.0), 0.5), Vector2(5.9, 0.0), "the passage has it")
	var held := floor.nearest_open(Vector2(5.9, 4.0), 0.5)
	check(held.distance_to(Vector2(5.5, 4.0)) < 0.01 and floor.is_open(held, 0.5), str(held))
	held = floor.nearest_open(Vector2(11, 3), 0.5)
	check(held.distance_to(Vector2(11, 1.5)) < 0.01 and floor.is_open(held, 0.5), str(held))


func test_the_way_round_a_corner_goes_by_the_middles_of_rooms() -> void:
	var floor := _two_rooms()
	check(floor.is_clear(Vector2(0, 0), Vector2(22, 0)))
	check(not floor.is_clear(Vector2(0, 5), Vector2(22, 5)))
	check_eq(
		floor.toward(Vector2(0, 0), Vector2(20, 1)), Vector2(20, 1), "in sight, straight there"
	)
	check_eq(floor.toward(Vector2(-4, 5), Vector2(20, 5)), Vector2(0, 0), "else this room's middle")
	check_eq(floor.toward(Vector2(3, 0), Vector2(27, 5.5), 0.5), Vector2(22, 0), "then the next's")
	check_eq(floor.toward(Vector2(-4, 5), Vector2(4, 5)), Vector2(4, 5))
	var rng := SeededRng.new(2)
	for count in 20:
		check(floor.rooms[1].grow(-1.5).has_point(floor.spot_in(1, rng)))
