extends TestCase

const DATA_PATH := "res://data/aquarium.json"


func _minimal() -> Dictionary:
	return {
		"rules": {"start_coins": 50},
		"tanks": [{"id": "small", "name": "Small", "price": 20, "capacity": 4}],
		"species":
		[{"id": "fish", "name": "Fish", "price": 10, "size": 1, "appeal": 1.0, "appetite": 0.1}],
	}


func _problems(data: Dictionary) -> String:
	var outcome := AquariumDefinitions.from_dictionary(data)
	check(outcome.is_failure(), "the content is refused")
	return "\n".join(outcome.details().get("problems", []))


func test_shipped_content_loads() -> void:
	var outcome := AquariumDefinitions.load_file(DATA_PATH)
	check(outcome.is_ok(), "shipped content loads: %s" % [outcome.details()])
	if outcome.is_failure():
		return
	var content: AquariumDefinitions = outcome.value()
	check(content.species_ids.size() >= 5, "several species")
	check(content.tank_ids.size() >= 2, "more than one kind of tank")
	check(not content.goal_ids.is_empty(), "goals")
	check(not content.names.is_empty(), "names")


func test_every_shipped_species_can_be_reached() -> void:
	var content: AquariumDefinitions = AquariumDefinitions.load_file(DATA_PATH).value()
	var biggest := 0
	for id in content.tank_ids:
		biggest = maxi(biggest, content.tank(id)["capacity"])
	for id in content.species_ids:
		var entry := content.kind(id)
		check(entry["size"] * entry["school"] <= biggest, "%s and its school fit a tank" % id)
		check(entry["appeal"] > 0.0, "%s earns something" % id)


func test_minimal_content_loads_with_defaults() -> void:
	var outcome := AquariumDefinitions.from_dictionary(_minimal())
	check(outcome.is_ok(), "minimal content loads: %s" % [outcome.details()])
	var content: AquariumDefinitions = outcome.value()
	check_eq(content.start_coins, 50)
	check_eq(content.kind(&"fish")["school"], 1)
	check_eq(content.kind(&"fish")["requires"], &"")
	check(content.events.is_empty() and content.goal_ids.is_empty(), "optional lists may be absent")


func test_not_an_object_is_refused() -> void:
	check(AquariumDefinitions.from_dictionary([]).is_failure())
	check(AquariumDefinitions.load_file("res://data/missing.json").is_failure())


func test_duplicate_ids_are_reported() -> void:
	var data := _minimal()
	data["species"].append(data["species"][0].duplicate())
	data["tanks"].append(data["tanks"][0].duplicate())
	var text := _problems(data)
	check(text.contains("species[1]") and text.contains("tanks[1]"), text)


func test_unknown_references_are_reported() -> void:
	var data := _minimal()
	data["species"][0]["requires"] = "nowhere"
	data["upgrades"] = [
		{
			"id": "pump",
			"name": "Pump",
			"cost": 5,
			"requires": ["ghost"],
			"modifiers": [{"stat": "income", "op": "scale", "value": 0.1}],
		}
	]
	var text := _problems(data)
	check(text.contains("unknown goal 'nowhere'"), text)
	check(text.contains("unknown upgrade 'ghost'"), text)


func test_a_start_must_be_possible() -> void:
	var data := _minimal()
	data["species"][0]["price"] = 500
	check(_problems(data).contains("none can be bought and housed at the start"))
	data = _minimal()
	data["species"][0]["size"] = 9
	check(_problems(data).contains("none can be bought and housed at the start"))


func test_modifiers_are_checked() -> void:
	var data := _minimal()
	data["upgrades"] = [
		{
			"id": "a",
			"name": "A",
			"cost": 1,
			"modifiers": [{"stat": "luck", "op": "add", "value": 1}],
		},
		{
			"id": "b",
			"name": "B",
			"cost": 1,
			"modifiers": [{"stat": "income", "op": "add", "value": 1, "ticks": 5}],
		},
		{"id": "c", "name": "C", "cost": 1},
	]
	data["events"] = [
		{"id": "e", "text": "E", "modifiers": [{"stat": "income", "op": "add", "value": 1}]}
	]
	var text := _problems(data)
	check(text.contains("unknown stat 'luck'"), text)
	check(text.contains("must not have ticks"), text)
	check(text.contains("an upgrade needs modifiers"), text)
	check(text.contains("needs ticks above 0"), text)


func test_rule_numbers_are_checked() -> void:
	var data := _minimal()
	data["rules"] = {"start_coins": 50, "sick_after": 30, "leave_after": 30, "max_tanks": 99}
	var text := _problems(data)
	check(text.contains("leave_after must be more than sick_after"), text)
	check(text.contains("max_tanks"), text)


func test_every_problem_is_listed_at_once() -> void:
	var data := _minimal()
	data["species"][0].erase("name")
	data["tanks"][0]["capacity"] = 0
	data["goals"] = [{"id": "g", "text": "G", "kind": "wishes", "target": 1}]
	var outcome := AquariumDefinitions.from_dictionary(data)
	check(outcome.details().get("problems", []).size() >= 3, "three mistakes, three problems")
