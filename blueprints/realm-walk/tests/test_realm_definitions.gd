extends TestCase

const DATA_PATH := "res://data/realm.json"


## A small island: a safe village in its middle with an elder, a tower to
## the east with a friend, a camp of dummies to the south that never hit
## back, a camp of a wolf and a boss further off, two herbs by the
## village, and two quests from the elder, the second needing the first.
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
			"xp_base": 100,
			"xp_growth": 2,
			"most_level": 5,
			"potions": 2,
			"potion_heals": 0.5,
			"bag": 3,
			"pickup": 1,
			"regen": 0.1,
			"interact": 3,
		},
		"world": {"size": 240, "seed": 7, "start": "village"},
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
			_enemy("wolf", "melee", 30, 10, 4),
			_enemy("archer", "ranged", 20, 8, 2),
			_enemy("king", "melee", 200, 20, 2),
		],
		"bases":
		[
			{"id": "sword", "slot": "weapon", "name": "Sword", "stat": "damage", "value": 5},
			{"id": "coat", "slot": "armour", "name": "Coat", "stat": "armour", "value": 100},
			{"id": "ring", "slot": "charm", "name": "Ring", "stat": "crit", "value": 5},
		],
		"affixes": [{"id": "hale", "stat": "life", "low": 10, "high": 20}],
		"rarities":
		[
			{"id": "plain", "name": "Plain", "affixes": 0, "weight": 3},
			{"id": "fine", "name": "Fine", "affixes": 1, "weight": 1},
		],
		"finds": {"drop_chance": 0, "regrow": 20},
		"scaling": {"life": 0.5, "damage": 0.5, "xp": 0.5},
		"places":
		[
			{
				"id": "village",
				"name": "Village",
				"kind": "village",
				"at": [0, 0],
				"radius": 10,
				"safe": true,
				"xp": 0
			},
			{"id": "tower", "name": "Tower", "kind": "ruin", "at": [40, 0], "radius": 8, "xp": 50},
		],
		"npcs":
		[
			{"id": "elder", "name": "Elder", "at": [2, 0], "says": "Mind how you go."},
			{"id": "friend", "name": "Friend", "at": [40, 2], "says": "Quiet up here."},
		],
		"camps":
		[
			{
				"at": [0, 30],
				"radius": 5,
				"danger": 1,
				"pack": [{"enemy": "dummy", "count": 2}],
				"respawn": 10
			},
			{
				"at": [60, 40],
				"radius": 6,
				"danger": 3,
				"pack": [{"enemy": "wolf", "count": 1}],
				"boss": "king"
			},
		],
		"materials": [{"id": "herb", "name": "Herb"}],
		"nodes": [{"what": "herb", "at": [5, 5]}, {"what": "herb", "at": [8, 5]}],
		"quests":
		[
			{
				"id": "first",
				"name": "First things",
				"giver": "elder",
				"offer": "Bring herbs and fell a dummy.",
				"thanks": "Well done.",
				"steps":
				[
					{"kind": "gather", "what": "herb", "count": 2},
					{"kind": "kill", "enemy": "dummy", "count": 1}
				],
				"reward": {"xp": 100, "gold": 7, "slot": "weapon", "least": "fine"},
			},
			{
				"id": "second",
				"name": "To the tower",
				"giver": "elder",
				"needs": "first",
				"offer": "See my friend at the tower.",
				"thanks": "Good.",
				"steps": [{"kind": "visit", "place": "tower"}, {"kind": "talk", "npc": "friend"}],
				"reward": {"xp": 10},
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
	}


static func content() -> RealmDefinitions:
	return RealmDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := RealmDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_small_island_is_sound() -> void:
	check_eq(_problems(small()), "")


func test_the_shipped_island_loads() -> void:
	var loaded := RealmDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: RealmDefinitions = loaded.value()
	check(shipped.place(shipped.start)["safe"], "a hero begins somewhere safe")
	check(shipped.place_ids.size() >= 4 and shipped.npc_ids.size() >= 3)
	check(shipped.camps.size() >= 6 and shipped.nodes.size() >= 8)
	check(shipped.quest_ids.size() >= 6)
	check_eq(shipped.skills.size(), 2, "the HUD has two skill pads")
	var first := 0
	for id in shipped.quest_ids:
		first += 1 if shipped.quest(id)["needs"] == &"" else 0
	check(first >= 1, "some quest can be taken from the start")
	for camp in shipped.camps:
		check(
			camp["at"].distance_to(shipped.place(shipped.start)["at"]) > 30.0,
			"no camp by the start"
		)


func test_small_content_reads_as_written() -> void:
	var read := content()
	check_eq(read.start, &"village")
	check_eq(read.place(&"tower")["at"], Vector2(40, 0))
	check_eq(read.place(&"tower")["safe"], false)
	check_eq(read.npc(&"friend")["name"], "Friend")
	check_eq(read.camps[1]["boss"], &"king")
	check_eq(read.camps[0]["boss"], &"")
	check_eq(read.camps[1]["id"], 1)
	check_eq(read.nodes[1]["what"], &"herb")
	var quest := read.quest(&"first")
	check_eq(quest["steps"][0], {"kind": &"gather", "target": &"herb", "count": 2})
	check_eq(
		[quest["xp"], quest["gold"], quest["slot"], quest["least"]], [100, 7, &"weapon", &"fine"]
	)
	check_eq(read.quest(&"second")["needs"], &"first")
	check_eq(read.quest(&"second")["steps"][1], {"kind": &"talk", "target": &"friend", "count": 1})
	check_eq(read.xp_for(2), 200)
	check_near(read.regrow, 20.0)
	check(read.quest(&"none").is_empty())


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["world"]["start"] = "nowhere"
	data["places"][1]["at"] = [119, 0]
	data["places"].append(data["places"][0].duplicate())
	data["npcs"][0]["at"] = "here"
	data["camps"][0]["pack"] = [{"enemy": "ghost", "count": 1}]
	data["camps"][1]["boss"] = "nobody"
	data["nodes"][0]["what"] = "gold"
	data["quests"][0]["giver"] = "stranger"
	data["quests"][0]["steps"][1]["enemy"] = "dragon"
	data["quests"][0]["reward"]["least"] = "mythic"
	data["quests"][1]["needs"] = "third"
	data["quests"][1]["steps"][0]["kind"] = "fly"
	var problems := _problems(data)
	check(problems.contains("world: start 'nowhere' is not a place"), problems)
	check(problems.contains("places[1]: at (119, 0) is in the sea"), problems)
	check(problems.contains("places[2]: duplicate id 'village'"), problems)
	check(problems.contains("npcs[0]: at must be two numbers"), problems)
	check(problems.contains("camps[0].pack[0]: 'ghost' is not an enemy"), problems)
	check(problems.contains("camps[1]: boss 'nobody' is not an enemy"), problems)
	check(problems.contains("nodes[0]: 'gold' is not something to gather"), problems)
	check(problems.contains("quests[0]: giver 'stranger' is not a person"), problems)
	check(problems.contains("quests[0].steps[1]: enemy 'dragon' is not one there is"), problems)
	check(problems.contains("quests[0]: reward's least 'mythic' is not a rarity"), problems)
	check(
		problems.contains("quests[1]: needs 'third', which is not a quest written before it"),
		problems
	)
	check(problems.contains("quests[1].steps[0]: kind"), problems)
	check(RealmDefinitions.from_dictionary([]).is_failure())
	check(RealmDefinitions.load_file("res://data/none.json").is_failure())


func test_the_land_is_the_same_each_time_and_the_sea_is_its_edge() -> void:
	var world := RealmWorld.create(240.0, 7)
	var again := RealmWorld.create(240.0, 7)
	var other := RealmWorld.create(240.0, 8)
	var differs := false
	for index in 40:
		var point := Vector2(index * 5.0 - 100.0, index * 3.0 - 60.0)
		check_near(world.height(point), again.height(point), 1e-9)
		differs = differs or absf(world.height(point) - other.height(point)) > 0.1
	check(differs, "another seed is another island")
	for index in 80:
		var inland := Vector2.from_angle(index * 0.7) * (index * 0.9)
		check(world.is_open(inland, 0.5), "no water inland at %s" % inland)
	check(not world.is_open(Vector2(119.5, 0)), "the rim is under the sea")
	check(not world.is_open(Vector2(500, 0)), "and beyond it is nothing")
	check(
		absf(world.height(Vector2(10, 10)) - world.height(Vector2(10.5, 10))) < 0.6, "it is smooth"
	)
	check(world.is_clear(Vector2.ZERO, Vector2(60, 40)))
	check(not world.is_clear(Vector2.ZERO, Vector2(200, 0)))


func test_walking_stops_at_the_shore() -> void:
	var world := RealmWorld.create(240.0, 7)
	var at := Vector2(60, 0)
	for count in 400:
		at = world.slide(at, Vector2(0.3, 0.0), 0.5)
	check(world.is_open(at, 0.5), "still on dry land")
	check(at.x > 85.0 and at.x < 120.0, "at the coast: %s" % at)
	check_eq(world.slide(Vector2.ZERO, Vector2(1, 0), 0.5), Vector2(1, 0))
