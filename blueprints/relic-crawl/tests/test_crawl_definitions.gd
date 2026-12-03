extends TestCase

const DATA_PATH := "res://data/crawl.json"


## A small dungeon: one floor of three rooms, a dummy that never hits
## back, a striker, a shooter and a boss; two things for each slot's
## worth of bases and two rarities.
static func small() -> Dictionary:
	return {
		"hero":
		{
			"life": 100,
			"damage": 10,
			"speed": 6,
			"radius": 0.5,
			"reach": 2,
			"arc": 120,
			"attack_seconds": 0.5,
			"life_per_level": 10,
			"damage_per_level": 2,
			"xp_base": 10,
			"xp_growth": 2,
			"most_level": 4,
			"potions": 2,
			"potion_heals": 0.5,
			"bag": 3,
			"pickup": 1,
		},
		"skills":
		[
			{
				"id": "whirl",
				"name": "Whirl",
				"kind": "around",
				"damage": 2,
				"reach": 3,
				"cooldown": 4
			},
			{
				"id": "dash",
				"name": "Dash",
				"kind": "dash",
				"damage": 1,
				"distance": 4,
				"cooldown": 2
			},
		],
		"enemies":
		[
			_enemy("dummy", "melee", 30, 0, 0),
			_enemy("striker", "melee", 30, 10, 3),
			_enemy("shooter", "ranged", 20, 8, 2),
			_enemy("chief", "boss", 100, 20, 2),
		],
		"bases":
		[
			{"id": "sword", "slot": "weapon", "name": "Sword", "stat": "damage", "value": 5},
			{"id": "coat", "slot": "armour", "name": "Coat", "stat": "armour", "value": 100},
			{"id": "ring", "slot": "charm", "name": "Ring", "stat": "crit", "value": 5},
		],
		"affixes":
		[
			{"id": "hale", "stat": "life", "low": 10, "high": 20, "per_level": 5},
			{"id": "quick", "stat": "haste", "low": 100, "high": 100},
		],
		"rarities":
		[
			{"id": "plain", "name": "Plain", "affixes": 0, "weight": 3, "worth": 1},
			{"id": "fine", "name": "Fine", "affixes": 2, "weight": 1, "worth": 3},
		],
		"finds": {"drop_chance": 0, "boss_drops": 2},
		"scaling": {"life": 0.5, "damage": 0.5, "xp": 0.5, "deeper": 2},
		"floors":
		[
			{
				"id": "one",
				"name": "One",
				"rooms": 3,
				"boss": "chief",
				"packs": [[{"enemy": "dummy", "count": 2}]],
				"guard": [{"enemy": "dummy", "count": 1}],
			},
			{
				"id": "two",
				"name": "Two",
				"rooms": 3,
				"danger": 3,
				"boss": "chief",
				"packs": [[{"enemy": "striker", "count": 1}]],
			},
		],
	}


static func _enemy(
	id: String, kind: String, life: float, damage: float, speed: float
) -> Dictionary:
	return {
		"id": id,
		"name": id.capitalize(),
		"kind": kind,
		"life": life,
		"damage": damage,
		"speed": speed,
		"radius": 0.5,
		"reach": 9 if kind == "ranged" else 1.5,
		"windup": 0.5,
		"rest": 1,
		"xp": 10,
		"gold_low": 2,
		"gold_high": 2,
		"volley": 3 if kind == "boss" else (1 if kind == "ranged" else 0),
	}


static func content() -> CrawlDefinitions:
	return CrawlDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := CrawlDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_dungeon_loads() -> void:
	var loaded := CrawlDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: CrawlDefinitions = loaded.value()
	check(shipped.floors.size() >= 5)
	check_eq(shipped.skills.size(), 2, "the HUD has two skill buttons")
	var danger := 0
	for floor in shipped.floors:
		check(int(floor["danger"]) > danger, "%s is more dangerous than the last" % floor["id"])
		danger = floor["danger"]
		check(not (floor["packs"] as Array).is_empty())
		check(shipped.enemy(floor["boss"])["life"] >= 100.0, "a boss is worth the name")
	for slot in GearTable.SLOTS:
		var fitting := shipped.gear.bases.filter(
			func(b: Dictionary) -> bool: return b["slot"] == slot
		)
		check(fitting.size() >= 2, "there is a choice of %s" % slot)
	check(shipped.gear.rarities.size() >= 3)
	check(shipped.gear.affixes.size() >= 6)


func test_small_content_reads_as_written() -> void:
	var read := content()
	check_eq(read.enemy_ids, [&"dummy", &"striker", &"shooter", &"chief"] as Array[StringName])
	check_eq(read.enemy(&"chief")["kind"], &"boss")
	check_eq(read.enemy(&"chief")["volley"], 3)
	check_eq(read.enemy(&"dummy")["volley"], 0)
	check(read.enemy(&"none").is_empty())
	check_eq(read.floors[0]["danger"], 1, "a floor's danger is its place unless said")
	check_eq(read.floors[1]["danger"], 3)
	check_eq(read.floors[1]["guard"], [])
	check_eq(read.floor_ids(), [&"one", &"two"] as Array[StringName])
	check_eq(read.gear.base(&"coat")["slot"], &"armour")
	check_eq(read.gear.rarity_rank(&"fine"), 1)
	check_eq(read.gear.rarity_rank(&"none"), -1)
	check_eq(read.gear.affix(&"hale")["stat"], &"life")
	check_eq(read.xp_for(1), 10)
	check_eq(read.xp_for(3), 40, "doubling each level")
	check_near(read.drop_chance, 0.0)
	check_eq(read.deeper, 2)


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["hero"]["life"] = 0
	data["skills"][1]["kind"] = "leap"
	data["skills"].append(data["skills"][0].duplicate())
	data["enemies"][0]["kind"] = "ghost"
	data["bases"][0]["slot"] = "hat"
	data["affixes"][0]["stat"] = "luck"
	data["rarities"].append(data["rarities"][0].duplicate())
	data["floors"][0]["boss"] = "nobody"
	data["floors"][0]["packs"] = [[{"enemy": "nothing", "count": 1}], "rats"]
	data["floors"][1]["rooms"] = 1
	var problems := _problems(data)
	check(problems.contains("hero: life"), problems)
	check(problems.contains("skills[1]: kind"), problems)
	check(problems.contains("skills[2]: duplicate id 'whirl'"), problems)
	check(problems.contains("enemies[0]: kind"), problems)
	check(problems.contains("bases[0]: slot"), problems)
	check(problems.contains("affixes[0]: stat"), problems)
	check(problems.contains("rarities[2]: duplicate id 'plain'"), problems)
	check(problems.contains("floors[0]: boss 'nobody' is not an enemy"), problems)
	check(problems.contains("floors[0].packs[0][0]: 'nothing' is not an enemy"), problems)
	check(problems.contains("floors[0].packs[1]: a pack is a list"), problems)
	check(problems.contains("floors[1]: rooms"), problems)
	data = small()
	data["bases"].remove_at(1)
	check(_problems(data).contains("bases: there must be something for the armour slot"))
	check(CrawlDefinitions.from_dictionary([]).is_failure())
	check(CrawlDefinitions.load_file("res://data/none.json").is_failure())
