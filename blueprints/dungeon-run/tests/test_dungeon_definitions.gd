extends TestCase

const DATA_PATH := "res://data/dungeon.json"


func _problems(data: Dictionary) -> String:
	var outcome := DungeonDefinitions.from_dictionary(data)
	check(outcome.is_failure(), "the content is refused")
	return "\n".join(outcome.details().get("problems", []))


func test_shipped_content_loads() -> void:
	var outcome := DungeonDefinitions.load_file(DATA_PATH)
	check(outcome.is_ok(), "shipped content loads: %s" % [outcome.details()])
	if outcome.is_failure():
		return
	var content: DungeonDefinitions = outcome.value()
	check(content.dungeon_ids.size() >= 2, "more than one dungeon")
	check(content.hero_ids.size() > content.party.size(), "more heroes than one party holds")
	check(content.party_is_valid(content.party), "the starting party can set out")
	check(not content.affix_ids.is_empty(), "affixes")
	check(not content.upgrade_ids.is_empty(), "upgrades")


func test_every_shipped_dungeon_ends_with_a_boss_and_every_role_is_on_offer() -> void:
	var content: DungeonDefinitions = DungeonDefinitions.load_file(DATA_PATH).value()
	for id in content.dungeon_ids:
		var sections: Array = content.dungeon(id)["sections"]
		var last: Array = sections[-1]["packs"]
		check(last[-1]["boss"], "%s ends with a boss" % id)
	var roles := {}
	var kinds := {}
	for id in content.hero_ids:
		roles[content.hero(id)["role"]] = true
		kinds[content.hero(id)["ability"]["kind"]] = true
	check_eq(roles.size(), DungeonDefinitions.ROLES.size(), "a hero of every role")
	check_eq(kinds.size(), DungeonDefinitions.ABILITY_KINDS.size(), "every kind of ability")


func test_affixes_arrive_with_the_levels() -> void:
	var content: DungeonDefinitions = DungeonDefinitions.load_file(DATA_PATH).value()
	check(content.affixes_at(1).is_empty(), "the first level has none")
	var before := 0
	for level in range(1, content.max_level + 1):
		var now := content.affixes_at(level).size()
		check(now >= before, "level %d keeps what came before" % level)
		before = now
	check_eq(before, content.affix_ids.size(), "the highest level has them all")


func test_fixture_content_loads_with_defaults() -> void:
	var outcome := DungeonDefinitions.from_dictionary(DungeonFixture.data())
	check(outcome.is_ok(), "fixture loads: %s" % [outcome.details()])
	var content: DungeonDefinitions = outcome.value()
	check_eq(content.hero(&"striker")["armor"], 1.0, "no armor unless given")
	check_eq(content.hero(&"striker")["cleave"], 0.0)
	check_eq(content.hero(&"guard")["healing"], 0)
	check_eq(content.enemy(&"ogre")["count"], 0, "a boss adds no forces unless given")
	check(content.enemy(&"grunt")["cast"].is_empty(), "an enemy need not cast")
	check(content.enemy(&"caster")["cast"]["interruptible"], "a cast can be stopped unless said")
	check_eq(content.dungeon(&"keep")["sections"][0]["packs"][2]["boss"], true)
	check(content.affix_ids.is_empty() and content.upgrade_ids.is_empty(), "both are optional")


func test_not_an_object_is_refused() -> void:
	check_eq(DungeonDefinitions.from_dictionary([]).code(), DefinitionReader.INVALID)
	check_eq(DungeonDefinitions.load_file("res://data/none.json").code(), DefinitionReader.MISSING)


func test_a_party_must_be_different_known_heroes() -> void:
	var content: DungeonDefinitions = (
		DungeonDefinitions.from_dictionary(DungeonFixture.data()).value()
	)
	check(content.party_is_valid(["guard"]))
	check(not content.party_is_valid([]), "nobody")
	check(not content.party_is_valid(["guard", "guard"]), "the same hero twice")
	check(not content.party_is_valid(["guard", "knight"]), "an unknown hero")
	var pairs: DungeonDefinitions = (
		DungeonDefinitions
		. from_dictionary(DungeonFixture.data({"party_size": 2}, {"party": ["guard"]}))
		. value()
	)
	check(pairs.party_is_valid(["guard", "cleric"]))
	check(not pairs.party_is_valid(["guard", "cleric", "striker"]), "more than the party size")
	check(_problems(DungeonFixture.data({}, {"party": ["guard", "knight"]})).contains("party"))


func test_mistakes_are_reported_with_their_place() -> void:
	var data := DungeonFixture.data()
	data["heroes"].append(data["heroes"][0].duplicate(true))
	data["enemies"].append(data["enemies"][0].duplicate(true))
	data["dungeons"][0]["sections"][0]["packs"][0]["enemies"] = ["grunt", "dragon"]
	data["heroes"][1]["ability"]["kind"] = "dance"
	data["heroes"][2]["role"] = "bard"
	var problems := _problems(data)
	check(problems.contains("heroes[4]") and problems.contains("duplicate id 'guard'"))
	check(problems.contains("enemies[4]") and problems.contains("duplicate id 'grunt'"))
	check(problems.contains("unknown enemy 'dragon'"), "an unknown enemy in a pack")
	check(problems.contains("heroes[1].ability"), "an unknown kind of ability")
	check(problems.contains("heroes[2]"), "an unknown role")


func test_a_dungeon_must_hold_the_forces_it_asks_for() -> void:
	var data := DungeonFixture.data()
	data["dungeons"][1]["required_forces"] = 7
	check(_problems(data).contains("requires 7 forces but holds only 6"))
	data = DungeonFixture.data({"two_chest": 0.5, "three_chest": 0.7})
	check(_problems(data).contains("three_chest"))


func test_modifiers_are_checked() -> void:
	var good := {"stat": "hero_damage", "op": "scale", "value": 0.5}
	var upgrade := {"id": "might", "name": "Might", "cost": 10, "modifiers": [good]}
	var loaded := DungeonDefinitions.from_dictionary(
		DungeonFixture.data({}, {"upgrades": [upgrade]})
	)
	check(loaded.is_ok(), "a good upgrade loads")

	var unknown := upgrade.duplicate(true)
	unknown["modifiers"][0]["stat"] = "luck"
	check(
		_problems(DungeonFixture.data({}, {"upgrades": [unknown]})).contains("unknown stat 'luck'")
	)
	var timed := upgrade.duplicate(true)
	timed["modifiers"][0]["ticks"] = 5
	check(_problems(DungeonFixture.data({}, {"upgrades": [timed]})).contains("must not have ticks"))
	var empty := upgrade.duplicate(true)
	empty["modifiers"] = []
	check(_problems(DungeonFixture.data({}, {"upgrades": [empty]})).contains("needs modifiers"))
	var needy := upgrade.duplicate(true)
	needy["requires"] = ["gold"]
	check(
		_problems(DungeonFixture.data({}, {"upgrades": [needy]})).contains("unknown upgrade 'gold'")
	)
	var idle := {"id": "idle", "name": "Idle", "from_level": 2}
	check(_problems(DungeonFixture.data({}, {"affixes": [idle]})).contains("a kind or modifiers"))
