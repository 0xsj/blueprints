extends TestCase

const DATA_PATH := "res://data/board.json"


func _raw() -> Dictionary:
	var loaded := DefinitionReader.load_json(DATA_PATH)
	check(loaded.is_ok(), "the shipped file parses")
	return loaded.value_or({})


func _problems(data: Dictionary) -> String:
	var outcome := BoardDefinitions.from_dictionary(data)
	check(outcome.is_failure(), "the content is refused")
	return "\n".join(outcome.details().get("problems", []))


func test_shipped_content_loads() -> void:
	var outcome := BoardDefinitions.load_file(DATA_PATH)
	check(outcome.is_ok(), "%s %s" % [outcome.message(), outcome.details()])
	if outcome.is_failure():
		return
	var content: BoardDefinitions = outcome.value()
	check_eq(content.spaces.size(), 24)
	check_eq(content.spaces[0]["kind"], "start")
	check_eq(content.hero_ids.size(), 4)
	check_eq(content.district_spaces(&"docks"), [1, 2, 4] as Array[int])
	for id in content.district_ids:
		check_eq(content.district_spaces(id).size(), 3, String(id))


func test_missing_file_is_reported() -> void:
	check_eq(BoardDefinitions.load_file("res://data/none.json").code(), DefinitionReader.MISSING)
	check_eq(BoardDefinitions.from_dictionary([]).code(), DefinitionReader.INVALID)


func test_the_start_must_come_first_and_once() -> void:
	var moved := _raw()
	var spaces: Array = moved["spaces"]
	spaces.append(spaces.pop_front())
	check(_problems(moved).contains("must be the start"), "start not first")
	var doubled := _raw()
	doubled["spaces"][6] = {"kind": "start"}
	check(_problems(doubled).contains("must be the start"), "two starts")


func test_board_size_is_limited() -> void:
	var small := _raw()
	small["spaces"] = small["spaces"].slice(0, 5)
	check(_problems(small).contains("need 8 to 48 spaces"), "too few")


func test_properties_need_a_known_district() -> void:
	var data := _raw()
	data["spaces"][1]["district"] = "nowhere"
	check(_problems(data).contains("unknown district 'nowhere'"), "unknown district")
	var unused := _raw()
	unused["districts"].append({"id": "empty", "name": "Empty"})
	check(_problems(unused).contains("district 'empty' has no properties"), "unused district")


func test_hero_modifiers_are_checked() -> void:
	var timed := _raw()
	timed["heroes"][0]["modifiers"][0]["ticks"] = 3
	check(_problems(timed).contains("must not have ticks"), "a standing bonus cannot be timed")
	var untimed := _raw()
	untimed["heroes"][0]["power"]["modifiers"][0].erase("ticks")
	check(_problems(untimed).contains("needs ticks above 0"), "a power must wear off")
	var unknown := _raw()
	unknown["heroes"][0]["modifiers"][0]["stat"] = "luck"
	check(_problems(unknown).contains("unknown stat 'luck'"), "unknown stat")


func test_powers_are_checked() -> void:
	var kind := _raw()
	kind["heroes"][1]["power"]["kind"] = "fly"
	check(_problems(kind).contains("kind must be one of"), "unknown kind")
	var amount := _raw()
	amount["heroes"][2]["power"].erase("amount")
	check(_problems(amount).contains("amount is required"), "collect needs an amount")
	var empty := _raw()
	empty["heroes"][0]["power"]["modifiers"] = []
	check(_problems(empty).contains("needs modifiers"), "a modifiers power needs some")
	var duplicate := _raw()
	duplicate["heroes"][1]["id"] = "merchant"
	check(_problems(duplicate).contains("duplicate id 'merchant'"), "duplicate hero")


func test_events_must_wear_off() -> void:
	var data := _raw()
	data["events"][4]["modifiers"][0]["ticks"] = 0
	check(_problems(data).contains("needs ticks above 0"), "an event's change must be timed")
