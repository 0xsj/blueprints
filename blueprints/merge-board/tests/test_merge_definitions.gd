extends TestCase

const DATA_PATH := "res://data/merge.json"


static func small() -> Dictionary:
	return {
		"board": {"columns": 3, "rows": 2},
		"energy":
		{
			"most": 5,
			"seconds": 10,
			"spawn_cost": 1,
			"refill_cost": 4,
			"refill_energy": 2,
			"level_energy": 3
		},
		"spawning": {"second_tier_chance": 0, "third_tier_chance": 0},
		"orders":
		{"slots": 2, "two_item_chance": 0, "least_tier": 2, "tiers_above_level": 1, "most_tier": 3},
		"levels": {"xp_first": 2, "xp_step": 2, "most": 4},
		"chains":
		[
			{
				"id": "rock",
				"name": "Rock pile",
				"color": "#888888",
				"items": ["Pebble", "Stone", "Boulder", "Crag"]
			},
			{"id": "wood", "name": "Wood pile", "level": 2, "items": ["Twig", "Stick", "Log"]},
		],
	}


static func content() -> MergeDefinitions:
	return MergeDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := MergeDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_content_loads() -> void:
	var loaded := MergeDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: MergeDefinitions = loaded.value()
	check(shipped.chain_ids.size() >= 2)
	check(shipped.cell_count() >= 20)
	var later := 0
	for id in shipped.chain_ids:
		check(shipped.tiers(id) >= 6, "%s is a long chain" % id)
		later += 1 if int(shipped.chain(id)["level"]) > 1 else 0
	check(later >= 1, "a chain opens later")


func test_chains_and_numbers_are_read() -> void:
	var read := content()
	check_eq(read.chain_ids, [&"rock", &"wood"] as Array[StringName])
	check_eq(read.cell_count(), 6)
	check_eq(read.tiers(&"rock"), 4)
	check_eq(read.tiers(&"none"), 0)
	check_eq(read.item_name(&"rock", 1), "Pebble")
	check_eq(read.item_name(&"rock", 4), "Crag")
	check_eq(read.item_name(&"rock", 5), "")
	check_eq(read.item_name(&"rock", 0), "")
	check_eq(read.chain(&"rock")["level"], 1, "open from the start unless said")
	check_eq(read.chain(&"wood")["level"], 2)
	check_eq(read.energy_most, 5)
	check_eq(read.xp_for(1), 2)
	check_eq(read.xp_for(3), 6)


func test_a_thing_is_worth_the_first_tier_things_that_went_into_it() -> void:
	check_eq(MergeDefinitions.worth(1), 1)
	check_eq(MergeDefinitions.worth(2), 2)
	check_eq(MergeDefinitions.worth(5), 16)
	check_eq(MergeDefinitions.worth(0), 1)


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["chains"][0]["items"] = ["Pebble"]
	data["chains"][1]["items"] = ["Twig", 4, "Log"]
	data["chains"].append({"id": "wood", "name": "x", "items": ["a", "b", "c"]})
	data["board"]["columns"] = 12
	data["board"]["rows"] = 10
	data["spawning"]["second_tier_chance"] = 0.8
	data["spawning"]["third_tier_chance"] = 0.5
	data["orders"]["most_tier"] = 1
	var problems := _problems(data)
	check(problems.contains("chains[0]: a chain has 2 to 12 items"), problems)
	check(problems.contains("chains[1]: every item must be a name"), problems)
	check(problems.contains("board: a board holds at most 80 squares"), problems)
	check(problems.contains("the two chances must not add up to more than 1"), problems)
	check(problems.contains("most_tier must not be less than least_tier"), problems)
	data = small()
	data["chains"].append(data["chains"][0].duplicate(true))
	check(_problems(data).contains("chains[2]: duplicate id 'rock'"))
	data = small()
	data["chains"][0]["level"] = 2
	check(_problems(data).contains("at least one chain must be open at level 1"))
	data = small()
	data["chains"][1]["items"] = ["Twig", "Stick"]
	check(_problems(data).contains("more items than the least tier orders ask for"))
	check(MergeDefinitions.from_dictionary([]).is_failure())
	check(MergeDefinitions.load_file("res://data/none.json").is_failure())
