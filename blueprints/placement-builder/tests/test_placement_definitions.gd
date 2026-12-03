extends TestCase

const DATA_PATH := "res://data/placement.json"


func _minimal() -> Dictionary:
	return {
		"starting_pack": "start",
		"buildings":
		[
			{"id": "hut", "name": "Hut", "terrains": ["grass"], "base": 1, "radius": 1},
		],
		"packs": [{"id": "start", "name": "Start", "contents": {"hut": 2}}],
	}


func test_shipped_definitions_load() -> void:
	var outcome := PlacementDefinitions.load_file(DATA_PATH)
	check(outcome.is_ok(), "shipped file is valid: %s" % [outcome.details()])
	if outcome.is_failure():
		return
	var definitions: PlacementDefinitions = outcome.value()
	check_eq(definitions.building_ids.size(), 8)
	check(definitions.has_building(&"cottage"), "cottage exists")
	check_eq(definitions.building(&"cottage").radius, 2)
	check_eq(definitions.starting_pack, &"settlers")
	check(not definitions.pack(&"settlers")["offered"], "the starting pack is never offered")


func test_missing_file_is_a_failure() -> void:
	check_eq(PlacementDefinitions.load_file("res://data/none.json").code(), &"definitions_missing")


func test_minimal_definitions_use_defaults() -> void:
	var outcome := PlacementDefinitions.from_dictionary(_minimal())
	check(outcome.is_ok(), "minimal data is valid: %s" % [outcome.details()])
	if outcome.is_failure():
		return
	var definitions: PlacementDefinitions = outcome.value()
	check_eq(definitions.map_width, 24)
	check_eq(definitions.threshold_first, 12)
	check_eq(definitions.pack(&"start")["min_level"], 0)
	check_eq(definitions.pack(&"start")["offered"], true)


func test_thresholds_grow() -> void:
	var data := _minimal()
	data["thresholds"] = {"first": 10, "growth": 4}
	var definitions: PlacementDefinitions = PlacementDefinitions.from_dictionary(data).value()
	check_eq(definitions.threshold_for(0), 0)
	check_eq(definitions.threshold_for(1), 10)
	check_eq(definitions.threshold_for(2), 24)
	check_eq(definitions.threshold_for(3), 42)


func test_problems_are_all_reported() -> void:
	var data := _minimal()
	data["buildings"][0]["radius"] = 2.5
	data["buildings"][0]["terrains"] = ["water", "lava"]
	data["buildings"][0]["bonuses"] = [
		{"kind": "building", "target": "castle", "points": 1},
		{"kind": "weather", "target": "rain", "points": 1},
	]
	data["packs"][0]["contents"] = {"castle": 1, "hut": 0}
	data["starting_pack"] = "nowhere"
	var outcome := PlacementDefinitions.from_dictionary(data)
	check_eq(outcome.code(), &"definitions_invalid")
	var problems: Array = outcome.details().get("problems", [])
	var text := "\n".join(problems)
	check(text.contains("radius must be a whole number"), "fractional radius")
	check(text.contains("cannot build on terrain 'water'"), "water is not buildable")
	check(text.contains("cannot build on terrain 'lava'"), "unknown terrain")
	check(text.contains("unknown building 'castle'"), "unknown bonus or pack target")
	check(text.contains("kind must be"), "unknown bonus kind")
	check(text.contains("hut must be a whole number from 1"), "zero count")
	check(text.contains("starting_pack 'nowhere'"), "unknown starting pack")


func test_wrong_shapes_are_refused() -> void:
	check_eq(PlacementDefinitions.from_dictionary([]).code(), &"definitions_invalid")
	check_eq(PlacementDefinitions.from_dictionary({}).code(), &"definitions_invalid")
	var data := _minimal()
	data["buildings"].append(data["buildings"][0].duplicate())
	check_eq(PlacementDefinitions.from_dictionary(data).code(), &"definitions_invalid")
