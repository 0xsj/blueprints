extends TestCase

const DATA_PATH := "res://data/push.json"


static func small() -> Dictionary:
	return {
		"levels":
		[
			{"id": "one", "name": "One", "par": 3, "rows": ["#####", "#pcx#", "#####"]},
			{
				"id": "two",
				"name": "Two",
				"par": 4,
				"solution": "RR",
				"rows": ["_#####", "#p.c.x", "#.~o.C", "######"],
			},
		],
	}


## A board from rows alone, for tests of the rules.
static func board(rows: Array, par: int = 5) -> PushBoard:
	var data := {"levels": [{"id": "test", "name": "Test", "par": par, "rows": rows}]}
	var loaded := PushDefinitions.from_dictionary(data)
	if loaded.is_failure():
		return null
	return PushBoard.create(loaded.value(), 0)


func _problems(data: Dictionary) -> String:
	var outcome := PushDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_levels_load() -> void:
	var loaded := PushDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var content: PushDefinitions = loaded.value()
	check(content.levels.size() >= 10, "there are levels enough to be a game")
	check_eq(content.level_ids().size(), content.levels.size())
	var ice := 0
	var holes := 0
	for level in content.levels:
		check(not (level["solution"] as String).is_empty(), "%s has a solution" % level["id"])
		ice += 1 if (level["tiles"] as PackedInt32Array).has(PushDefinitions.Tile.ICE) else 0
		holes += 1 if not (level["holes"] as PackedInt32Array).is_empty() else 0
	check(ice >= 2 and holes >= 2, "ice and holes are both used")


func test_rows_become_a_board() -> void:
	var content: PushDefinitions = PushDefinitions.from_dictionary(small()).value()
	var level := content.levels[1]
	check_eq(level["width"], 6)
	check_eq(level["height"], 4)
	check_eq(level["player"], 7, "squares are counted row by row from the top left")
	check_eq(level["crates"], PackedInt32Array([9, 17]))
	check_eq(level["holes"], PackedInt32Array([15]))
	check_eq(level["targets"], 2)
	var tiles: PackedInt32Array = level["tiles"]
	check_eq(tiles[0], int(PushDefinitions.Tile.VOID))
	check_eq(tiles[1], int(PushDefinitions.Tile.WALL))
	check_eq(tiles[7], int(PushDefinitions.Tile.FLOOR), "the player stands on floor")
	check_eq(tiles[11], int(PushDefinitions.Tile.TARGET))
	check_eq(tiles[14], int(PushDefinitions.Tile.ICE))
	check_eq(tiles[17], int(PushDefinitions.Tile.TARGET), "a crate written C is on a target")
	check_eq(level["solution"], "RR")
	check_eq(content.levels[0]["solution"], "", "a solution may be left out")
	check_eq(PushDefinitions.place(level, 15), Vector2i(3, 2))
	check_eq(PushDefinitions.square(level, Vector2i(3, 2)), 15)
	check_eq(content.level_index(&"two"), 1)
	check_eq(content.level_index(&"none"), -1)


func test_a_board_needs_one_player_and_a_crate_for_every_target() -> void:
	var data := small()
	data["levels"][0]["rows"] = ["#####", "#.cx#", "#####"]
	check(_problems(data).contains("exactly one player"), _problems(data))
	data["levels"][0]["rows"] = ["#####", "#pcP#", "#####"]
	check(_problems(data).contains("exactly one player"), _problems(data))
	data["levels"][0]["rows"] = ["#####", "#pc.#", "#####"]
	check(_problems(data).contains("at least one target"), _problems(data))
	data["levels"][0]["rows"] = ["#####", "#pxx#", "#####"]
	check(_problems(data).contains("a crate for every target"), _problems(data))


func test_rows_that_are_not_a_board_are_refused_with_where_they_are() -> void:
	var data := small()
	data["levels"][0]["rows"] = ["#####", "#pcx", "#####"]
	check(_problems(data).contains("levels[0].rows[1]: every row must be 5 letters"))
	data["levels"][0]["rows"] = ["#####", "#pcx?", "#####"]
	check(_problems(data).contains("levels[0].rows[1]: unknown letter '?'"), _problems(data))
	data["levels"][0]["rows"] = ["#############", "#pcx#########", "#############"]
	check(_problems(data).contains("at most 12 squares wide and 8 tall"), _problems(data))
	data["levels"][0]["rows"] = ["#########", "#pccccccc", "#xxxxxxx#"]
	check(_problems(data).contains("at most 6 crates"), _problems(data))
	data["levels"][0]["rows"] = []
	check(_problems(data).contains("rows must not be empty"), _problems(data))


func test_other_bad_values_are_refused() -> void:
	var data := small()
	data["levels"][1]["solution"] = "RX"
	data["levels"][0]["par"] = 0
	data["levels"].append(data["levels"][0].duplicate(true))
	var problems := _problems(data)
	check(problems.contains("levels[1]: solution may only hold"), problems)
	check(problems.contains("levels[0]: par"), problems)
	check(problems.contains("levels[2]: duplicate id 'one'"), problems)
	data = small()
	data["levels"][1]["solution"] = 5
	check(_problems(data).contains("solution must be a string"))
	check(PushDefinitions.from_dictionary([]).is_failure())
	check(PushDefinitions.load_file("res://data/none.json").is_failure())
