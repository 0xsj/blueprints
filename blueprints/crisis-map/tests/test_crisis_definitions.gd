extends TestCase

const DATA_PATH := "res://data/crisis.json"


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))


func test_shipped_definitions_load() -> void:
	var outcome := CrisisDefinitions.load_file(DATA_PATH)
	check(outcome.is_ok(), "shipped file is valid: %s" % [outcome.details()])
	if outcome.is_failure():
		return
	var content: CrisisDefinitions = outcome.value()
	check_eq(content.terrain_ids.size(), 6)
	check_eq(content.upgrade_ids.size(), 6)
	check_eq(content.events.size(), 5)
	check(content.terrain(&"town")["town"], "the town terrain is a town")
	check_eq(content.upgrade(&"third_shift")["requires"], [&"second_shift"] as Array[StringName])
	check_eq(content.ignition_ticks, [5, 40, 75, 110, 150, 190, 225] as Array[int])
	check_near(content.base_stats[&"spread"], 0.1)
	check_eq(content.terrain(&"nowhere"), {})
	check_eq(content.upgrade(&"nothing"), {})


func test_missing_file_is_a_failure() -> void:
	check_eq(CrisisDefinitions.load_file("res://data/none.json").code(), &"definitions_missing")
	check_eq(CrisisDefinitions.from_dictionary([]).code(), &"definitions_invalid")


func test_ignition_ticks_are_sorted() -> void:
	var data := _data()
	data["scenario"]["ignition_ticks"] = [50, 5, 20]
	var content: CrisisDefinitions = CrisisDefinitions.from_dictionary(data).value()
	check_eq(content.ignition_ticks, [5, 20, 50] as Array[int])


func test_problems_are_all_reported() -> void:
	var data := _data()
	data["scenario"]["lose_towns"] = 9
	data["scenario"]["ignition_ticks"] = [5, -2, 1.5]
	data["stats"]["spread"] = 4.0
	data["stats"]["luck"] = 1.0
	data["stats"].erase("growth")
	data["terrains"][1]["flammability"] = 99
	data["terrains"].append(data["terrains"][0].duplicate())
	data["upgrades"][0]["modifiers"] = [{"stat": "crews", "op": "divide", "value": 1}]
	data["upgrades"][1]["requires"] = ["hoverboards"]
	data["upgrades"][2]["modifiers"] = [{"stat": "charisma", "op": "add", "value": 1}]
	data["events"][0]["modifiers"] = [{"stat": "growth", "op": "multiply", "value": 2.0}]
	var outcome := CrisisDefinitions.from_dictionary(data)
	check_eq(outcome.code(), &"definitions_invalid")
	var text := "\n".join(outcome.details().get("problems", []))
	for expected: String in [
		"lose_towns cannot be more than towns",
		"ignition_ticks[1]: tick must be a whole number",
		"ignition_ticks[2]: tick must be a whole number",
		"stats: spread must be a number from 0.0 to 1.0",
		"stats: unknown stat 'luck'",
		"stats: growth is required",
		"terrains[1]: flammability must be a number",
		"duplicate id 'town'",
		"upgrades[0]: modifier 0 cannot be used",
		"requires unknown upgrade 'hoverboards'",
		"modifier 0 names unknown stat 'charisma'",
		"events[0]: modifier 0 needs ticks above 0",
	]:
		check(text.contains(expected), "reports: %s\n%s" % [expected, text])


func test_a_map_needs_a_town_and_something_else() -> void:
	var data := _data()
	data["terrains"] = [data["terrains"][0]]
	var text := "\n".join(CrisisDefinitions.from_dictionary(data).details().get("problems", []))
	check(text.contains("need a town terrain and another terrain"), text)
