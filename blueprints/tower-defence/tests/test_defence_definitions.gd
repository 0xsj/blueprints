extends TestCase

const DATA_PATH := "res://data/defence.json"


static func small() -> Dictionary:
	return {
		"economy": {"refund": 0.5, "wave_bonus": 10},
		"towers":
		[
			{
				"id": "bolt",
				"name": "Bolt",
				"description": "Shoots.",
				"levels":
				[
					{"cost": 10, "range": 1.5, "damage": 5, "cooldown": 0.5},
					{"cost": 8, "range": 2.5, "damage": 10, "cooldown": 0.5},
				],
			},
			{
				"id": "bomb",
				"name": "Bomb",
				"description": "Bursts.",
				"levels": [{"cost": 20, "range": 1.5, "damage": 6, "cooldown": 1, "splash": 1.2}],
			},
			{
				"id": "chill",
				"name": "Chill",
				"description": "Slows.",
				"levels":
				[
					{
						"cost": 15,
						"range": 1.5,
						"damage": 0,
						"cooldown": 1,
						"slow": 0.5,
						"slow_seconds": 2,
					}
				],
			},
		],
		"enemies":
		[
			{"id": "imp", "name": "Imp", "health": 10, "speed": 1, "bounty": 3},
			{"id": "ogre", "name": "Ogre", "health": 100, "speed": 0.5, "bounty": 9, "lives": 3},
		],
		"levels":
		[
			{
				"id": "one",
				"name": "One",
				"gold": 30,
				"lives": 5,
				"rows": ["......", "S####E", "..x..."],
				"waves":
				[[{"enemy": "imp", "count": 2, "gap": 1}], [{"enemy": "ogre", "count": 1}]],
			},
			{
				"id": "two",
				"name": "Two",
				"rows": ["S#...", ".#...", ".###E"],
				"waves": [[{"enemy": "imp", "count": 1, "delay": 2, "tough": 2}]],
			},
		],
	}


static func content() -> DefenceDefinitions:
	return DefenceDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := DefenceDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_content_loads() -> void:
	var loaded := DefenceDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: DefenceDefinitions = loaded.value()
	check(shipped.levels.size() >= 5, "there are levels enough to be a game")
	check(shipped.tower_ids.size() >= 3 and shipped.enemy_ids.size() >= 3)
	for level in shipped.levels:
		check((level["path"] as Array).size() >= 10, "%s has a path" % level["id"])
		check((level["waves"] as Array).size() >= 5, "%s has waves" % level["id"])
	for id in shipped.tower_ids:
		check((shipped.tower(id)["levels"] as Array).size() >= 2, "%s can be upgraded" % id)


func test_rows_become_a_map_with_a_path() -> void:
	var read := content()
	var level := read.levels[1]
	check_eq(level["width"], 5)
	check_eq(level["height"], 3)
	var expected: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(1, 0),
		Vector2i(1, 1),
		Vector2i(1, 2),
		Vector2i(2, 2),
		Vector2i(3, 2),
		Vector2i(4, 2)
	]
	check_eq(level["path"], expected, "from S round the corner to E")
	check_eq(DefenceDefinitions.tile(level, Vector2i(0, 0)), DefenceDefinitions.Tile.PATH)
	check_eq(DefenceDefinitions.tile(level, Vector2i(0, 1)), DefenceDefinitions.Tile.GROUND)
	check_eq(DefenceDefinitions.tile(level, Vector2i(9, 9)), DefenceDefinitions.Tile.BLOCKED)
	check_eq(DefenceDefinitions.tile(level, Vector2i(-1, 0)), DefenceDefinitions.Tile.BLOCKED)
	check_eq(
		DefenceDefinitions.tile(read.levels[0], Vector2i(2, 2)), DefenceDefinitions.Tile.BLOCKED
	)
	check_eq(level["gold"], 100, "gold and lives have defaults")
	check_eq(level["lives"], 20)
	var group: Dictionary = level["waves"][0][0]
	check_near(group["tough"], 2.0)
	check_near(group["delay"], 2.0)
	check_near(group["gap"], 1.0)


func test_towers_and_enemies_are_read_with_their_defaults() -> void:
	var read := content()
	check_eq(read.tower_ids, [&"bolt", &"bomb", &"chill"] as Array[StringName])
	var first: Dictionary = read.tower(&"bolt")["levels"][0]
	check_near(first["splash"], 0.0)
	check_near(first["slow"], 1.0, 1e-9, "no slowing unless said")
	check_near(read.tower(&"bomb")["levels"][0]["splash"], 1.2)
	check_eq(read.enemy(&"imp")["lives"], 1)
	check_eq(read.enemy(&"ogre")["lives"], 3)
	check(read.tower(&"none").is_empty() and read.enemy(&"none").is_empty())
	check_near(read.refund, 0.5)
	check_eq(read.wave_bonus, 10)
	check_eq(read.level_index(&"two"), 1)
	check_eq(read.level_ids(), [&"one", &"two"] as Array[StringName])


func test_a_path_must_be_one_line_from_s_to_e() -> void:
	var data := small()
	data["levels"][0]["rows"] = ["......", "S##.#E", "......"]
	check(_problems(data).contains("the path stops at column 2, row 1"), _problems(data))
	data["levels"][0]["rows"] = ["..#...", "S####E", "......"]
	check(_problems(data).contains("the path forks or loops at column 2, row 1"), _problems(data))
	data["levels"][0]["rows"] = ["#.....", "S####E", "......"]
	check(_problems(data).contains("forks or loops") or _problems(data).contains("not on the way"))
	data["levels"][0]["rows"] = ["S####E", "......", "..##..", "......"]
	check(_problems(data).contains("not on the way from S to E"), _problems(data))
	data["levels"][0]["rows"] = ["......", "S####.", "......"]
	check(_problems(data).contains("exactly one S and one E"), _problems(data))
	data["levels"][0]["rows"] = ["S.....", "S####E", "......"]
	check(_problems(data).contains("exactly one S and one E"), _problems(data))


func test_rows_that_are_not_a_map_are_refused_with_where_they_are() -> void:
	var data := small()
	data["levels"][0]["rows"] = ["......", "S####", "......"]
	check(_problems(data).contains("levels[0].rows[1]: every row must be 6 letters"))
	data["levels"][0]["rows"] = ["......", "S###?E", "......"]
	check(_problems(data).contains("levels[0].rows[1]: unknown letter '?'"), _problems(data))
	data["levels"][0]["rows"] = ["S###############E"]
	check(_problems(data).contains("at most 16 squares wide and 9 tall"), _problems(data))


func test_other_bad_values_are_refused() -> void:
	var data := small()
	data["levels"][0]["waves"][0][0]["enemy"] = "dragon"
	data["levels"][0]["waves"][1] = []
	data["towers"][0]["levels"][0]["cooldown"] = 0
	data["enemies"][1]["health"] = -4
	data["economy"]["two_star_lives"] = 0.9
	data["towers"].append(data["towers"][0].duplicate(true))
	data["levels"].append(data["levels"][1].duplicate(true))
	var problems := _problems(data)
	check(problems.contains("levels[0].waves[0][0]: unknown enemy 'dragon'"), problems)
	check(problems.contains("levels[0].waves[1]: a wave is a list"), problems)
	check(problems.contains("towers[0].levels[0]: cooldown"), problems)
	check(problems.contains("enemies[1]: health"), problems)
	check(problems.contains("two_star_lives must not be more"), problems)
	check(problems.contains("towers[3]: duplicate id 'bolt'"), problems)
	check(problems.contains("levels[2]: duplicate id 'two'"), problems)
	check(DefenceDefinitions.from_dictionary([]).is_failure())
	check(DefenceDefinitions.load_file("res://data/none.json").is_failure())
