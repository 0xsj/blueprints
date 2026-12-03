extends TestCase


func test_from_rows_round_trips() -> void:
	var rows := PackedStringArray(["~~~~", "~.g~", "~fr~", "~~~~"])
	var outcome := IslandMap.from_rows(rows)
	check(outcome.is_ok(), "rows parse")
	var map: IslandMap = outcome.value()
	check_eq(map.width, 4)
	check_eq(map.height, 4)
	check_eq(map.terrain_at(Vector2i(1, 1)), IslandMap.Terrain.SAND)
	check_eq(map.terrain_at(Vector2i(2, 1)), IslandMap.Terrain.GRASS)
	check_eq(map.terrain_at(Vector2i(1, 2)), IslandMap.Terrain.FOREST)
	check_eq(map.terrain_at(Vector2i(2, 2)), IslandMap.Terrain.ROCK)
	check_eq(map.to_rows(), rows)


func test_from_rows_refuses_bad_input() -> void:
	check_eq(IslandMap.from_rows(PackedStringArray()).code(), &"invalid_map")
	check_eq(IslandMap.from_rows(PackedStringArray(["gg", "g"])).code(), &"invalid_map")
	check_eq(IslandMap.from_rows(PackedStringArray(["gx"])).code(), &"invalid_map")
	check_eq(IslandMap.from_rows(PackedStringArray([""])).code(), &"invalid_map")


func test_outside_is_water() -> void:
	var map: IslandMap = IslandMap.from_rows(PackedStringArray(["gg", "gg"])).value()
	check(not map.contains(Vector2i(-1, 0)), "negative x is outside")
	check(not map.contains(Vector2i(0, 2)), "past the last row is outside")
	check_eq(map.terrain_at(Vector2i(5, 5)), IslandMap.Terrain.WATER)


func test_generation_repeats_for_a_seed() -> void:
	var first := IslandMap.generate(24, 24, SeededRng.new(7))
	var second := IslandMap.generate(24, 24, SeededRng.new(7))
	check_eq(first.to_rows(), second.to_rows())
	var other := IslandMap.generate(24, 24, SeededRng.new(8))
	check(first.to_rows() != other.to_rows(), "another seed gives another island")


func test_generated_islands_are_playable() -> void:
	for seed_value in range(1, 31):
		var map := IslandMap.generate(24, 24, SeededRng.new(seed_value))
		var label := "seed %d" % seed_value
		check(map.count_of(IslandMap.Terrain.GRASS) >= 103, label + " has enough grass")
		check(map.count_of(IslandMap.Terrain.SAND) >= 8, label + " has a shore")
		for x in map.width:
			check_eq(map.terrain_at(Vector2i(x, 0)), IslandMap.Terrain.WATER, label + " top edge")
			check_eq(
				map.terrain_at(Vector2i(x, map.height - 1)),
				IslandMap.Terrain.WATER,
				label + " bottom edge"
			)
		for y in map.height:
			check_eq(map.terrain_at(Vector2i(0, y)), IslandMap.Terrain.WATER, label + " left edge")
			check_eq(
				map.terrain_at(Vector2i(map.width - 1, y)),
				IslandMap.Terrain.WATER,
				label + " right edge"
			)


func test_size_is_clamped() -> void:
	var small := IslandMap.generate(1, 1, SeededRng.new(1))
	check_eq(small.width, IslandMap.MIN_SIZE)
	check_eq(small.height, IslandMap.MIN_SIZE)
	var large := IslandMap.generate(1000, 1000, SeededRng.new(1))
	check_eq(large.width, IslandMap.MAX_SIZE)
	check_eq(large.height, IslandMap.MAX_SIZE)
