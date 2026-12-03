extends TestCase

const DATA_PATH := "res://data/deck.json"


static func small() -> Dictionary:
	return {
		"player": {"health": 30, "energy": 3, "hand": 3, "most_in_hand": 4},
		"run": {"rest_heal": 0.5, "reward_offers": 2, "rare_chance": 0, "grow_a_stage": 0},
		"cards":
		[
			{
				"id": "hit",
				"name": "Hit",
				"description": "Deal 5.",
				"cost": 1,
				"rarity": "starter",
				"effects": [{"do": "damage", "amount": 5}]
			},
			{
				"id": "wall",
				"name": "Wall",
				"description": "Block 4.",
				"cost": 1,
				"rarity": "starter",
				"effects": [{"do": "block", "amount": 4}]
			},
			{
				"id": "sweep",
				"name": "Sweep",
				"description": "Deal 3 to all.",
				"cost": 1,
				"effects": [{"do": "damage", "amount": 3, "all": true}]
			},
			{
				"id": "flurry",
				"name": "Flurry",
				"description": "Deal 2 three times.",
				"cost": 2,
				"effects": [{"do": "damage", "amount": 2, "times": 3}]
			},
			{
				"id": "think",
				"name": "Think",
				"description": "Draw 2. Gain 1 energy.",
				"cost": 0,
				"exhaust": true,
				"effects": [{"do": "draw", "amount": 2}, {"do": "energy", "amount": 1}]
			},
			{
				"id": "hex",
				"name": "Hex",
				"description": "Weaken 2. Expose 1.",
				"cost": 1,
				"rarity": "rare",
				"effects": [{"do": "weak", "amount": 2}, {"do": "expose", "amount": 1}]
			},
		],
		"starter_deck": ["hit", "hit", "hit", "wall", "wall", "wall"],
		"enemies":
		[
			{
				"id": "imp",
				"name": "Imp",
				"health": 10,
				"moves": [{"do": "attack", "amount": 4}, {"do": "block", "amount": 3}]
			},
			{
				"id": "bat",
				"name": "Bat",
				"health": 6,
				"moves":
				[
					{"do": "attack", "amount": 2, "times": 2},
					{"do": "weaken", "amount": 1},
					{"do": "expose", "amount": 2}
				]
			},
			{"id": "king", "name": "King", "health": 20, "moves": [{"do": "attack", "amount": 6}]},
		],
		"encounters":
		[
			{"id": "imp", "enemies": ["imp"]},
			{"id": "pair", "tier": "elite", "enemies": ["imp", "bat"]},
			{"id": "king", "tier": "boss", "enemies": ["king"]},
		],
		"stages": ["fight", "rest", "boss"],
	}


static func content() -> DeckDefinitions:
	return DeckDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := DeckDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_content_loads() -> void:
	var loaded := DeckDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: DeckDefinitions = loaded.value()
	check(shipped.card_ids.size() >= 12 and shipped.enemy_ids.size() >= 5)
	check(shipped.starter_deck.size() >= 8)
	check(shipped.cards_of(&"common").size() >= 5 and shipped.cards_of(&"rare").size() >= 3)
	check(shipped.stages.size() >= 6)
	check_eq(shipped.stages[-1], &"boss", "a run ends on a boss")
	check(shipped.stages.has(&"rest") and shipped.stages.has(&"elite"))
	for id in shipped.starter_deck:
		check_eq(shipped.card(id)["rarity"], &"starter")


func test_cards_enemies_and_encounters_are_read() -> void:
	var read := content()
	var sweep := read.card(&"sweep")
	check_eq(sweep["rarity"], &"common", "common unless said otherwise")
	check(sweep["attack"] and sweep["effects"][0]["all"])
	check(not read.card(&"wall")["attack"])
	check(read.card(&"hex")["attack"], "weakening needs someone to aim at")
	check(read.card(&"think")["exhaust"] and not sweep["exhaust"])
	check_eq(read.card(&"flurry")["effects"][0]["times"], 3)
	check_eq(read.card(&"hit")["effects"][0]["times"], 1)
	check_eq(read.cards_of(&"starter"), [&"hit", &"wall"] as Array[StringName])
	check_eq(read.cards_of(&"rare"), [&"hex"] as Array[StringName])
	check_eq(read.enemy(&"bat")["moves"][0]["times"], 2)
	check_eq(read.encounters_of(&"fight").size(), 1)
	check_eq(read.encounters_of(&"elite")[0]["enemies"], [&"imp", &"bat"] as Array[StringName])
	check_eq(read.stages, [&"fight", &"rest", &"boss"] as Array[StringName])
	check(read.card(&"none").is_empty() and read.enemy(&"none").is_empty())


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["cards"][0]["effects"][0]["do"] = "burn"
	data["cards"][1]["cost"] = -1
	data["cards"].append(data["cards"][2].duplicate(true))
	data["enemies"][0]["moves"][0]["do"] = "flee"
	data["encounters"][0]["enemies"] = ["imp", "wolf"]
	data["encounters"][1]["enemies"] = ["imp", "imp", "imp", "imp"]
	data["starter_deck"].append("sword")
	data["stages"] = ["fight", "shop", "boss"]
	data["player"]["most_in_hand"] = 2
	var problems := _problems(data)
	check(problems.contains("cards[0].effects[0]: do"), problems)
	check(problems.contains("cards[1]: cost"), problems)
	check(problems.contains("cards[6]: duplicate id 'sweep'"), problems)
	check(problems.contains("enemies[0].moves[0]: do"), problems)
	check(problems.contains("encounters[0]: unknown enemy 'wolf'"), problems)
	check(problems.contains("encounters[1]: an encounter holds at most 3"), problems)
	check(problems.contains("starter_deck: unknown card 'sword'"), problems)
	check(problems.contains("stages: unknown stage 'shop'"), problems)
	check(problems.contains("most_in_hand must not be less than hand"), problems)


func test_a_stage_needs_an_encounter_and_rewards_need_a_common_card() -> void:
	var data := small()
	data["stages"] = ["fight", "elite", "boss"]
	data["encounters"].remove_at(1)
	check(_problems(data).contains("there is no encounter for a 'elite' stage"), _problems(data))
	data = small()
	for card: Dictionary in data["cards"]:
		card["rarity"] = "starter"
	check(_problems(data).contains("at least one card must be common"), _problems(data))
	check(DeckDefinitions.from_dictionary([]).is_failure())
	check(DeckDefinitions.load_file("res://data/none.json").is_failure())
