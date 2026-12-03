extends TestCase

const DATA_PATH := "res://data/survivor.json"


static func small() -> Dictionary:
	return {
		"run": {"arena_radius": 10, "seconds": 20, "most_enemies": 5, "spawn_distance": 6},
		"player": {"health": 50, "speed": 4, "xp_first": 2, "xp_step": 1, "hurt_gap": 0.5},
		"weapons":
		[
			{
				"id": "dart",
				"name": "Dart",
				"description": "Shoots.",
				"kind": "bolt",
				"levels":
				[
					{"damage": 5, "cooldown": 0.5, "speed": 12},
					{"damage": 5, "cooldown": 0.5, "speed": 12, "count": 3, "pierce": 1},
				],
			},
			{
				"id": "ring",
				"name": "Ring",
				"description": "Circles.",
				"kind": "blades",
				"levels": [{"damage": 4, "cooldown": 0.5, "count": 2, "radius": 2, "speed": 0.5}],
			},
			{
				"id": "boom",
				"name": "Boom",
				"description": "Bursts.",
				"kind": "pulse",
				"levels": [{"damage": 7, "cooldown": 1, "radius": 3}],
			},
		],
		"passives":
		[
			{
				"id": "tough",
				"name": "Tough",
				"description": "More.",
				"effect": "max_health",
				"amount": 10,
				"most": 2
			},
			{
				"id": "quick",
				"name": "Quick",
				"description": "Faster.",
				"effect": "speed",
				"amount": 0.5
			},
			{
				"id": "reach",
				"name": "Reach",
				"description": "Further.",
				"effect": "pickup",
				"amount": 1
			},
			{
				"id": "patch",
				"name": "Patch",
				"description": "Heals.",
				"effect": "heal",
				"amount": 0.5
			},
		],
		"enemies":
		[
			{"id": "bug", "name": "Bug", "health": 10, "speed": 2, "damage": 5, "xp": 1},
			{
				"id": "ox",
				"name": "Ox",
				"health": 100,
				"speed": 1,
				"damage": 20,
				"xp": 9,
				"radius": 1
			},
		],
		"phases":
		[
			{"from": 0, "every": 1, "count": 1, "enemies": ["bug"]},
			{"from": 10, "every": 0.5, "count": 2, "enemies": ["bug", "ox"]},
		],
		"bosses": [{"at": 5, "enemy": "ox"}],
	}


static func content() -> SurvivorDefinitions:
	return SurvivorDefinitions.from_dictionary(small()).value()


## Content with no enemies coming, for tests that put their own in.
static func quiet() -> SurvivorDefinitions:
	var data := small()
	data["phases"] = [{"from": 3000, "every": 600, "enemies": ["bug"]}]
	data["bosses"] = []
	data["run"]["seconds"] = 600
	return SurvivorDefinitions.from_dictionary(data).value()


func _problems(data: Dictionary) -> String:
	var outcome := SurvivorDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_content_loads() -> void:
	var loaded := SurvivorDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: SurvivorDefinitions = loaded.value()
	check(shipped.weapon_ids.size() >= 3 and shipped.enemy_ids.size() >= 3)
	check(shipped.passive_ids.size() >= 3)
	check(shipped.phases.size() >= 3 and not shipped.bosses.is_empty())
	var kinds := {}
	for id in shipped.weapon_ids:
		kinds[shipped.weapon(id)["kind"]] = true
		check((shipped.weapon(id)["levels"] as Array).size() >= 3, "%s has levels" % id)
	check_eq(kinds.size(), 3, "a weapon of every kind")
	check(not shipped.weapon(shipped.first_weapon).is_empty())


func test_values_are_read_with_their_defaults() -> void:
	var read := content()
	check_near(read.arena_radius, 10.0)
	check_near(read.run_seconds, 20.0)
	check_near(read.player_radius, 0.4, 1e-9, "left out, so the default")
	check_eq(read.first_weapon, &"dart", "the first weapon unless another is named")
	var first: Dictionary = read.weapon(&"dart")["levels"][0]
	check_eq(first["count"], 1)
	check_eq(first["pierce"], 0)
	check_eq(read.weapon(&"dart")["levels"][1]["count"], 3)
	check_eq(read.weapon(&"ring")["kind"], &"blades")
	check_eq(read.passive(&"quick")["most"], 5)
	check_eq(read.passive(&"tough")["most"], 2)
	check_near(read.enemy(&"bug")["radius"], 0.4)
	check(read.weapon(&"none").is_empty() and read.enemy(&"none").is_empty())
	check(read.passive(&"none").is_empty())
	check_eq(read.bosses, [{"at": 5.0, "enemy": &"ox"}] as Array[Dictionary])


func test_each_level_takes_more_experience() -> void:
	var read := content()
	check_eq(read.xp_for(1), 2)
	check_eq(read.xp_for(2), 3)
	check_eq(read.xp_for(5), 6)
	check_eq(read.xp_for(0), 2)


func test_the_latest_phase_begun_is_in_force() -> void:
	var read := content()
	check_near(read.phase_at(0.0)["every"], 1.0)
	check_near(read.phase_at(9.9)["every"], 1.0)
	check_near(read.phase_at(10.0)["every"], 0.5)
	check_eq(read.phase_at(500.0)["count"], 2)
	check(SurvivorDefinitions.new().phase_at(5.0).is_empty())


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["weapons"][0]["kind"] = "laser"
	data["weapons"][1]["levels"][0]["cooldown"] = 0
	data["passives"][0]["effect"] = "luck"
	data["passives"].append(
		{"id": "dart", "name": "x", "description": "x", "effect": "heal", "amount": 1}
	)
	data["enemies"][0]["speed"] = -1
	data["phases"][1]["enemies"] = ["bug", "wolf"]
	data["phases"].append({"from": 4, "every": 1, "enemies": ["bug"]})
	data["bosses"][0]["enemy"] = "dragon"
	data["player"]["first_weapon"] = "sword"
	var problems := _problems(data)
	check(problems.contains("weapons[0]: kind"), problems)
	check(problems.contains("weapons[1].levels[0]: cooldown"), problems)
	check(problems.contains("passives[0]: effect"), problems)
	check(problems.contains("passives[4]: duplicate id 'dart'"), problems)
	check(problems.contains("enemies[0]: speed"), problems)
	check(problems.contains("phases[1]: unknown enemy 'wolf'"), problems)
	check(problems.contains("phases[2]: each phase must begin later"), problems)
	check(problems.contains("bosses[0]: unknown enemy 'dragon'"), problems)
	check(problems.contains("player: unknown first_weapon 'sword'"), problems)
	check(SurvivorDefinitions.from_dictionary([]).is_failure())
	check(SurvivorDefinitions.load_file("res://data/none.json").is_failure())
