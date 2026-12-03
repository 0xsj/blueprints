extends TestCase

const DATA_PATH := "res://data/topple.json"


static func small() -> Dictionary:
	return {
		"table": {"width": 8, "depth": 4, "fall_line": -1},
		"kinds":
		[
			{"id": "wood", "density": 8, "color": "#c58b4e"},
			{"id": "gold", "role": "gold", "density": 10},
			{"id": "blue", "role": "keep", "density": 10},
		],
		"levels":
		[
			{
				"id": "one",
				"name": "One",
				"balls": 2,
				"par": 1,
				"pieces":
				[
					{"kind": "wood", "at": [0, 0, 0], "size": [1, 1, 1]},
					{"kind": "gold", "at": [0, 1, 0], "size": [0.5, 0.5, 0.5]},
					{"kind": "blue", "at": [2, 0, 0], "size": [0.5, 0.5, 0.5]},
				],
			},
			{
				"id": "two",
				"name": "Two",
				"balls": 3,
				"par": 2,
				"solution": [[0.1, 0.5]],
				"pieces": [{"kind": "gold", "at": [0, 0, 0], "size": [1, 1, 1]}],
			},
		],
	}


func _problems(data: Dictionary) -> String:
	var outcome := ToppleDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_levels_load() -> void:
	var loaded := ToppleDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var content: ToppleDefinitions = loaded.value()
	check(content.levels.size() >= 10, "there are levels enough to be a game")
	var ids := {}
	for level in content.levels:
		ids[level["id"]] = true
		check(content.count(level, ToppleDefinitions.Role.GOLD) > 0)
		check(int(level["par"]) <= int(level["balls"]))
		check(not (level["solution"] as Array).is_empty(), "%s has a solution" % level["id"])
	check_eq(ids.size(), content.levels.size(), "ids are unique")


func test_a_piece_is_written_by_its_foot_and_kept_by_its_middle() -> void:
	var content: ToppleDefinitions = ToppleDefinitions.from_dictionary(small()).value()
	var level := content.levels[0]
	check_eq(level["pieces"][0]["at"], Vector3(0.0, 0.5, 0.0))
	check_eq(level["pieces"][1]["at"], Vector3(0.0, 1.25, 0.0))
	check_eq(level["pieces"][1]["role"], int(ToppleDefinitions.Role.GOLD))
	check_eq(content.count(level, ToppleDefinitions.Role.KEEP), 1)
	check_eq(content.count(level, ToppleDefinitions.Role.PLAIN), 1)
	check_eq(content.level_index(&"two"), 1)
	check_eq(content.level_index(&"none"), -1)
	check_eq(content.levels[1]["solution"], [Vector2(0.1, 0.5)])
	check_near(content.kind(&"wood")["density"], 8.0)
	check(content.kind(&"none").is_empty())


func test_a_level_without_gold_is_refused() -> void:
	var data := small()
	data["levels"][1]["pieces"][0]["kind"] = "wood"
	check(_problems(data).contains("at least one gold"))


func test_a_block_in_the_air_is_refused() -> void:
	var data := small()
	data["levels"][0]["pieces"][1]["at"] = [0, 1.4, 0]
	check(_problems(data).contains("piece 1 starts in the air"), _problems(data))


func test_a_block_beside_its_support_is_in_the_air() -> void:
	var data := small()
	data["levels"][0]["pieces"][1]["at"] = [1.5, 1, 0]
	check(_problems(data).contains("piece 1 starts in the air"), _problems(data))


func test_blocks_inside_each_other_are_refused() -> void:
	var data := small()
	data["levels"][0]["pieces"][2]["at"] = [0.4, 0, 0]
	check(_problems(data).contains("pieces 0 and 2 start inside each other"), _problems(data))


func test_a_block_off_the_table_is_refused() -> void:
	var data := small()
	data["levels"][0]["pieces"][2]["at"] = [3.9, 0, 0]
	check(_problems(data).contains("wholly on the table"), _problems(data))
	data = small()
	data["levels"][0]["pieces"][2]["at"] = [2, -0.5, 0]
	check(_problems(data).contains("below the table top"), _problems(data))


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["levels"][0]["pieces"][0]["kind"] = "ice"
	data["levels"][0]["pieces"][1]["size"] = [1, 1]
	data["levels"][1]["par"] = 5
	data["levels"][1]["solution"] = [[0.1, 0.5], [2, 0.5], "x", [0, 0], [0, 0]]
	data["levels"].append(data["levels"][1].duplicate(true))
	var problems := _problems(data)
	check(problems.contains("levels[0].pieces[0]: unknown kind 'ice'"), problems)
	check(problems.contains("levels[0].pieces[1].size: must be three numbers"), problems)
	check(problems.contains("levels[1]: par"), problems)
	check(problems.contains("levels[1].solution[1]: turn"), problems)
	check(problems.contains("levels[1].solution[2]: a throw is written"), problems)
	check(problems.contains("more balls than the level gives"), problems)
	check(problems.contains("levels[2]: duplicate id 'two'"), problems)


func test_what_is_not_an_object_is_refused() -> void:
	check(ToppleDefinitions.from_dictionary([]).is_failure())
	check(ToppleDefinitions.load_file("res://data/none.json").is_failure())
