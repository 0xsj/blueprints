extends TestCase


func test_disc_sizes() -> void:
	check_eq(HexMap.disc(0).size(), 1)
	check_eq(HexMap.disc(1).size(), 7)
	check_eq(HexMap.disc(2).size(), 19)
	check_eq(HexMap.disc(3).size(), 37)
	check_eq(HexMap.disc(-4).size(), 1, "a negative radius is treated as 0")
	check_eq(HexMap.disc(99).size(), HexMap.disc(HexMap.MAX_RADIUS).size(), "radius is capped")


func test_centre_has_six_neighbours_and_corners_three() -> void:
	var map := HexMap.disc(2)
	var centre := map.index_of(Vector2i(0, 0))
	check(centre != HexMap.NONE, "the centre exists")
	check_eq(map.neighbours(centre).size(), 6)
	var corner := map.index_of(Vector2i(2, 0))
	check_eq(map.neighbours(corner).size(), 3)
	check_eq(map.neighbour(corner, 0), HexMap.NONE, "nothing lies east of the east corner")


func test_neighbours_are_mutual() -> void:
	var map := HexMap.disc(3)
	for index in map.size():
		for direction in HexMap.DIRECTIONS.size():
			var other := map.neighbour(index, direction)
			if other == HexMap.NONE:
				continue
			var back := (direction + 3) % HexMap.DIRECTIONS.size()
			check_eq(
				map.neighbour(other, back), index, "region %d direction %d" % [index, direction]
			)


func test_coordinates_round_trip() -> void:
	var map := HexMap.disc(2)
	for index in map.size():
		check_eq(map.index_of(map.cell(index)), index)
	check_eq(map.index_of(Vector2i(9, 9)), HexMap.NONE)
	check(not map.has(-1) and not map.has(map.size()), "indexes outside the map are unknown")
	check_eq(map.neighbour(-1, 0), HexMap.NONE)
	check_eq(map.neighbour(0, 6), HexMap.NONE, "there are only six directions")
	check_eq(map.neighbours(999).size(), 0)


func test_from_cells() -> void:
	var line: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	var outcome := HexMap.from_cells(line)
	check(outcome.is_ok(), "a line of three is a map")
	var map: HexMap = outcome.value()
	check_eq(map.neighbour(0, 0), 1, "east of the first is the second")
	check_eq(map.neighbour(1, 3), 0, "west of the second is the first")
	check_eq(map.neighbours(1).size(), 2)

	var empty: Array[Vector2i] = []
	check_eq(HexMap.from_cells(empty).code(), &"invalid_map")
	var repeated: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 0)]
	check_eq(HexMap.from_cells(repeated).code(), &"invalid_map")


func test_positions_are_evenly_spaced() -> void:
	var map := HexMap.disc(1)
	var centre := map.index_of(Vector2i(0, 0))
	check_near(map.position(centre).length(), 0.0, 1e-6)
	for other in map.neighbours(centre):
		check_near(map.position(other, 2.0).length(), 2.0 * sqrt(3.0), 1e-4, "region %d" % other)
