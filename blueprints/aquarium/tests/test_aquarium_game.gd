extends TestCase

const DATA_PATH := "res://data/aquarium.json"
const NONE := AquariumGame.NONE


## Small, exact content. Each test overrides the few things it is about.
## A minnow gets hungry by 0.1 a tick and earns 1 a tick; a tank of four
## minnows gains 0.04 dirt a tick.
func _content(
	rules: Dictionary = {}, extra: Dictionary = {}, minnow: Dictionary = {}
) -> AquariumDefinitions:
	var base_rules := {
		"start_coins": 100,
		"max_tanks": 2,
		"sell_rate": 0.5,
		"dirt_per_size": 0.01,
		"clean_cost": 5,
		"sick_after": 3,
		"leave_after": 6,
		"young_share": 0.5,
		"catch_up_limit": 50,
		"event_every": 0,
	}
	base_rules.merge(rules, true)
	var base_minnow := {
		"id": "minnow",
		"name": "Minnow",
		"price": 10,
		"size": 1,
		"appeal": 1.0,
		"appetite": 0.1,
		"food_cost": 2,
	}
	base_minnow.merge(minnow, true)
	var data := {
		"rules": base_rules,
		"tanks":
		[
			{"id": "small", "name": "Small", "price": 30, "capacity": 4},
			{"id": "big", "name": "Big", "price": 60, "capacity": 10},
		],
		"species":
		[
			base_minnow,
			{
				"id": "whale",
				"name": "Whale",
				"price": 40,
				"size": 5,
				"appeal": 4.0,
				"appetite": 0.05,
				"food_cost": 6,
			},
		],
	}
	data.merge(extra, true)
	var outcome := AquariumDefinitions.from_dictionary(data)
	check(outcome.is_ok(), "fixture content loads: %s" % [outcome.details()])
	return outcome.value()


func _game(content: AquariumDefinitions = null) -> AquariumGame:
	return AquariumGame.create(content if content != null else _content(), 7)


func _buy(game: AquariumGame, species: StringName = &"minnow", tank: int = 0) -> int:
	var outcome := game.buy_creature(species, tank)
	check(outcome.is_ok(), "bought a %s: %s" % [species, outcome.message()])
	return outcome.value() if outcome.is_ok() else NONE


func test_a_new_aquarium() -> void:
	var game := _game()
	check_eq(game.coins, 100)
	check_eq(game.tick, 0)
	check_eq(game.tank_count(), 1)
	check_eq(game.creature_count(), 0)
	var tank := game.tank(0)
	check_eq(tank["kind"], &"small")
	check_eq(tank["capacity"], 4)
	check_eq(tank["used"], 0)
	check_near(tank["dirt"], 0.0)
	check(game.tank(1).is_empty() and game.creature(1).is_empty(), "unknown things are empty")


func test_buying_a_creature() -> void:
	var game := _game()
	var id := _buy(game)
	check_eq(game.coins, 90)
	var fish := game.creature(id)
	check_eq(fish["species"], &"minnow")
	check_eq(fish["tank"], 0)
	check_near(fish["hunger"], 0.0)
	check_near(fish["mood"], 1.0)
	check(fish["adult"], "a species with no growing time is grown at once")
	check_eq(game.tank(0)["creatures"], [id] as Array[int])
	check_eq(game.tank(0)["used"], 1)


func test_buying_is_refused_with_a_reason() -> void:
	var content := _content(
		{}, {"goals": [{"id": "two", "text": "Keep 2 creatures", "kind": "creatures", "target": 2}]}
	)
	var game := _game(content)
	check_eq(game.buy_creature(&"shark", 0).code(), &"unknown_species")
	check_eq(game.buy_creature(&"minnow", 3).code(), &"unknown_tank")
	check_eq(game.buy_creature(&"whale", 0).code(), &"no_room")
	for count in 4:
		_buy(game)
	check_eq(game.buy_creature(&"minnow", 0).code(), &"no_room")
	var poor := AquariumGame.create(_content({"start_coins": 15}), 1)
	_buy(poor)
	var refused := poor.buy_creature(&"minnow", 0)
	check_eq(refused.code(), &"cannot_afford")
	check_eq(refused.details().get("cost"), 10)
	check_eq(poor.coins, 5, "a refused purchase costs nothing")


func test_a_species_can_wait_for_a_goal() -> void:
	var content := _content(
		{"start_coins": 200},
		{
			"goals":
			[
				{
					"id": "pair",
					"text": "Keep 2 creatures",
					"kind": "creatures",
					"target": 2,
					"reward": 7
				}
			]
		}
	)
	# The whale is locked behind the goal in this content.
	var data_whale := content.kind(&"whale")
	data_whale["requires"] = &"pair"
	var game := _game(content)
	check(not game.unlocked(&"whale"))
	check(game.buy_tank(&"big").is_ok())
	var refused := game.buy_creature(&"whale", 1)
	check_eq(refused.code(), &"locked")
	check(refused.message().contains("Keep 2 creatures"), "the refusal says what to do first")
	_buy(game)
	_buy(game)
	check(game.unlocked(&"whale"), "the goal unlocks it")
	check_eq(game.coins, 200 - 60 - 20 + 7, "and pays its reward")
	check(game.buy_creature(&"whale", 1).is_ok())


func test_hunger_grows_and_feeding_resets_it() -> void:
	var game := _game()
	var id := _buy(game)
	check_eq(game.feed_tank(0).code(), &"nothing_to_feed")
	for step in 3:
		game.step()
	check_near(game.creature(id)["hunger"], 0.3, 1e-5)
	check_eq(game.feed_cost(0), 2)
	var before := game.coins
	var fed := game.feed_tank(0)
	check(fed.is_ok())
	check_eq(fed.value()["fed"], 1)
	check_eq(game.coins, before - 2)
	check_near(game.creature(id)["hunger"], 0.0)
	check_eq(game.feed_tank(9).code(), &"unknown_tank")


func test_feeding_charges_only_for_the_hungry() -> void:
	var game := _game()
	_buy(game)
	for step in 2:
		game.step()
	_buy(game)
	check_eq(game.feed_cost(0), 2, "the newcomer is not hungry yet")
	check_eq(game.feed_tank(0).value()["fed"], 1)


func test_dirt_builds_with_what_lives_there_and_cleaning_clears_it() -> void:
	var game := _game()
	check_eq(game.clean_tank(0).code(), &"already_clean")
	for count in 4:
		_buy(game)
	for step in 5:
		game.step()
	check_near(game.tank(0)["dirt"], 0.2, 1e-5)
	var before := game.coins
	check_eq(game.clean_tank(0).value(), 5)
	check_eq(game.coins, before - 5)
	check_near(game.tank(0)["dirt"], 0.0)
	var empty := _game()
	for step in 20:
		empty.step()
	check_near(empty.tank(0)["dirt"], 0.0, 1e-9, "an empty tank stays clean")


func test_mood_falls_with_hunger_and_dirt() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}))
	var id := _buy(game)
	for step in 5:
		game.step()
	check_near(game.creature(id)["mood"], 1.0, 1e-5, "half hungry is still fine")
	for step in 5:
		game.step()
	check_near(game.creature(id)["mood"], 1.0 - AquariumGame.HUNGER_WEIGHT, 1e-5)

	var dirty := _game(_content({"dirt_per_size": 0.25}, {}, {"appetite": 0.0}))
	var other := _buy(dirty)
	for step in 4:
		dirty.step()
	check_near(dirty.creature(other)["mood"], 1.0 - AquariumGame.DIRT_WEIGHT, 1e-5)


func test_a_schooling_creature_is_lonely_without_company() -> void:
	var game := _game(_content({}, {}, {"school": 2}))
	var first := _buy(game)
	check(game.creature(first)["lonely"])
	check_near(game.creature(first)["mood"], 1.0 - AquariumGame.LONELY_WEIGHT, 1e-5)
	var second := _buy(game)
	check(not game.creature(first)["lonely"] and not game.creature(second)["lonely"])
	game.buy_tank(&"small")
	check(game.move_creature(second, 1).is_ok())
	check(game.creature(first)["lonely"], "company in another tank does not count")


func test_visitors_pay_by_appeal_and_mood() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}, {}, {"appetite": 0.0}))
	_buy(game)
	_buy(game)
	check_near(game.income_rate(), 2.0, 1e-5)
	var before := game.coins
	for step in 5:
		game.step()
	check_eq(game.coins, before + 10)
	check_eq(game.earned, 10)


func test_part_coins_are_kept_until_they_add_up() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}, {}, {"appetite": 0.0, "appeal": 0.25}))
	_buy(game)
	var before := game.coins
	for step in 3:
		game.step()
	check_eq(game.coins, before, "three quarters is not yet a coin")
	game.step()
	check_eq(game.coins, before + 1)


func test_the_young_earn_a_share_until_grown() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}, {}, {"appetite": 0.0, "grow_ticks": 3}))
	var id := _buy(game)
	check(not game.creature(id)["adult"])
	check_near(game.creature(id)["income"], 0.5, 1e-5)
	for step in 3:
		game.step()
	check(game.creature(id)["adult"])
	check_near(game.creature(id)["income"], 1.0, 1e-5)


func test_neglect_makes_a_creature_sick_then_it_leaves() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}))
	var id := _buy(game)
	# Miserable from tick 10, when hunger passes the point mood drops below 0.4.
	for step in 9:
		game.step()
	check(not game.creature(id)["sick"])
	for step in 3:
		game.step()
	check(game.creature(id)["sick"], "sick after three miserable ticks")
	check_near(game.creature(id)["income"], 0.0, 1e-9, "the sick earn nothing")
	for step in 3:
		game.step()
	check(game.creature(id).is_empty(), "gone after six")
	check_eq(game.creature_count(), 0)
	var kinds := game.feed().map(func(entry: Dictionary) -> StringName: return entry["kind"])
	check(kinds.has(&"sick") and kinds.has(&"left"), "both are reported")


func test_care_brings_a_sick_creature_back() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}))
	var id := _buy(game)
	for step in 12:
		game.step()
	check(game.creature(id)["sick"])
	game.feed_tank(0)
	game.step()
	check(game.creature(id)["sick"], "recovery takes a little time")
	game.step()
	check(not game.creature(id)["sick"], "misery eases twice as fast as it builds")


func test_selling_and_moving() -> void:
	var game := _game()
	var id := _buy(game)
	check_eq(game.move_creature(id, 0).code(), &"same_tank")
	check_eq(game.move_creature(id, 1).code(), &"unknown_tank")
	check_eq(game.move_creature(99, 0).code(), &"unknown_creature")
	check_eq(game.sell_creature(99).code(), &"unknown_creature")
	var before := game.coins
	check_eq(game.sell_creature(id).value(), 5)
	check_eq(game.coins, before + 5)
	check_eq(game.creature_count(), 0)


func test_moving_needs_room() -> void:
	var game := _game()
	game.buy_tank(&"small")
	for count in 4:
		_buy(game, &"minnow", 1)
	var id := _buy(game)
	check_eq(game.move_creature(id, 1).code(), &"no_room")


func test_buying_tanks() -> void:
	var game := _game()
	check_eq(game.buy_tank(&"pond").code(), &"unknown_tank")
	var bought := game.buy_tank(&"big")
	check_eq(bought.value(), 1)
	check_eq(game.coins, 40)
	check_eq(game.tank(1)["capacity"], 10)
	check_eq(game.buy_tank(&"small").code(), &"no_room", "two tanks is this aquarium's limit")
	var poor := AquariumGame.create(_content({"start_coins": 10}), 1)
	check_eq(poor.buy_tank(&"small").code(), &"cannot_afford")


func _with_upgrades() -> AquariumDefinitions:
	return _content(
		{},
		{
			"upgrades":
			[
				{
					"id": "shop",
					"name": "Shop",
					"cost": 20,
					"modifiers": [{"stat": "income", "op": "scale", "value": 0.5}],
				},
				{
					"id": "pumps",
					"name": "Pumps",
					"cost": 20,
					"requires": ["shop"],
					"modifiers":
					[
						{"stat": "capacity", "op": "add", "value": 2},
						{"stat": "feed_cost", "op": "multiply", "value": 0.5},
						{"stat": "clean_cost", "op": "multiply", "value": 0.4},
					],
				},
			]
		}
	)


func test_upgrades_change_the_numbers() -> void:
	var game := _game(_with_upgrades())
	_buy(game)
	check_eq(game.buy_upgrade(&"gold").code(), &"unknown_upgrade")
	check_eq(game.buy_upgrade(&"pumps").code(), &"locked")
	check(game.buy_upgrade(&"shop").is_ok())
	check(game.owns(&"shop"))
	check_eq(game.buy_upgrade(&"shop").code(), &"already_owned")
	check_near(game.income_rate(), 1.5, 1e-5)
	check(game.buy_upgrade(&"pumps").is_ok())
	check_eq(game.tank(0)["capacity"], 6)
	check_eq(game.clean_cost(), 2)
	game.step()
	check_eq(game.feed_cost(0), 1)
	check_near(game.stat(&"nonsense"), 0.0)


func test_goals_are_met_and_paid_once() -> void:
	var content := _content(
		{"dirt_per_size": 0.0},
		{
			"goals":
			[
				{"id": "one", "text": "One", "kind": "creatures", "target": 1, "reward": 3},
				{"id": "kinds", "text": "Kinds", "kind": "species", "target": 2, "reward": 5},
				{"id": "tanks", "text": "Tanks", "kind": "tanks", "target": 2, "reward": 0},
				{"id": "rich", "text": "Rich", "kind": "earned", "target": 4, "reward": 11},
				{"id": "glad", "text": "Glad", "kind": "content", "target": 2, "reward": 0},
				{"id": "old", "text": "Old", "kind": "adults", "target": 3, "reward": 0},
			]
		},
		{"appetite": 0.0}
	)
	var game := _game(content)
	var id := _buy(game)
	check_eq(game.coins, 93, "the first goal pays at once")
	check(game.goals()[0]["done"])
	check_eq(game.goals()[1]["progress"], 1)
	game.sell_creature(id)
	_buy(game)
	check_eq(game.coins, 93 + 5 - 10, "a goal is paid only once")
	game.step()
	game.step()
	check(not game.goals()[3]["done"])
	game.step()
	game.step()
	check(game.goals()[3]["done"], "earning is checked every tick")
	check_eq(game.goals()[3]["progress"], 4, "progress never passes the target")
	check(not game.goals()[4]["done"] and not game.goals()[5]["done"])
	_buy(game)
	check(game.goals()[4]["done"], "two content creatures")


func _with_event(event: Dictionary) -> AquariumDefinitions:
	return _content(
		{"event_every": 2, "event_chance": 1.0, "dirt_per_size": 0.0},
		{"events": [event]},
		{"appetite": 0.0}
	)


func test_events_come_on_schedule() -> void:
	var game := _game(_with_event({"id": "gift", "text": "A gift.", "coins": 9}))
	game.step()
	check_eq(game.coins, 100)
	game.step()
	check_eq(game.coins, 109)
	check_eq(game.feed()[-1]["kind"], &"event")


func test_an_events_effect_wears_off() -> void:
	var game := _game(
		_with_event(
			{
				"id": "trip",
				"text": "A trip.",
				"modifiers": [{"stat": "income", "op": "scale", "value": 1.0, "ticks": 2}],
			}
		)
	)
	_buy(game)
	game.step()
	game.step()
	check_near(game.income_rate(), 2.0, 1e-5, "doubled once the event has come")
	game.step()
	check_near(game.income_rate(), 1.0, 1e-5, "and back after its two ticks")


func test_no_events_when_turned_off_or_unlucky() -> void:
	var content := _content(
		{"event_every": 1, "event_chance": 0.0},
		{"events": [{"id": "gift", "text": "A gift.", "coins": 9}]}
	)
	var game := _game(content)
	for step in 20:
		game.step()
	check_eq(game.coins, 100)


func test_catching_up_is_capped_and_nothing_happens_by_chance() -> void:
	var content := _content(
		{"dirt_per_size": 0.0, "event_every": 1, "event_chance": 1.0},
		{"events": [{"id": "gift", "text": "A gift.", "coins": 1000}]}
	)
	var game := _game(content)
	_buy(game)
	var report := game.catch_up(500)
	check_eq(report["asked"], 500)
	check_eq(report["ticks"], 50, "no more than the limit")
	check_eq(game.tick, 50)
	check(report["earned"] > 0 and report["earned"] == game.earned)
	check(game.coins < 1000, "nothing happens by chance while away")
	check_eq(game.catch_up(-5)["ticks"], 0)


func test_while_away_hunger_and_dirt_stop_where_they_begin_to_matter() -> void:
	var game := _game()
	var id := _buy(game)
	for extra in 3:
		_buy(game)
	game.catch_up(40)
	check_near(game.creature(id)["hunger"], AquariumGame.HUNGRY_FROM, 1e-9, "hungry, no more")
	check_near(game.tank(0)["dirt"], AquariumGame.DIRTY_FROM, 1e-9, "dirty, no more")
	check_near(game.creature(id)["mood"], 1.0, 1e-9, "so nobody is unhappy yet")
	check(not game.creature(id)["sick"])
	check(game.feed_cost(0) > 0, "there is feeding to do on coming back")
	game.step()
	check(game.creature(id)["hunger"] > AquariumGame.HUNGRY_FROM, "back at play, time bites again")


func test_while_away_what_was_already_bad_gets_no_worse() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}))
	var id := _buy(game)
	for step in 10:
		game.step()
	check_near(game.creature(id)["hunger"], 1.0, 1e-9)
	game.catch_up(50)
	check_near(game.creature(id)["hunger"], 1.0, 1e-9, "hunger is held where it was")
	check(not game.creature(id).is_empty(), "nobody leaves while away")
	check(game.creature(id)["sick"], "but one left miserable comes back unwell")
	game.step()
	game.step()
	check(not game.creature(id).is_empty(), "and there is time to put it right")


func test_visitors_pay_a_share_while_the_player_is_away() -> void:
	var rules := {"dirt_per_size": 0.0, "young_share": 1.0, "catch_up_limit": 10}
	var minnow := {"appetite": 0.0}
	var here := _game(_content(rules, {}, minnow))
	_buy(here)
	for step in 10:
		here.step()
	check_eq(here.earned, 10, "a minnow earns 1 a tick at play")
	var quarter := rules.duplicate()
	quarter["away_share"] = 0.25
	var away := _game(_content(quarter, {}, minnow))
	_buy(away)
	check_eq(away.catch_up(10)["earned"], 2, "a quarter of 10, in whole coins")
	var nothing := rules.duplicate()
	nothing["away_share"] = 0.0
	var idle := _game(_content(nothing, {}, minnow))
	_buy(idle)
	check_eq(idle.catch_up(10)["earned"], 0)


func test_feed_is_capped_and_counted() -> void:
	var game := _game(_content({"start_coins": 100000}))
	for round in 30:
		var id := _buy(game)
		game.sell_creature(id)
	check_eq(game.feed().size(), AquariumGame.MAX_FEED)
	check_eq(game.reported, 60)


func test_same_seed_same_names() -> void:
	var content: AquariumDefinitions = AquariumDefinitions.load_file(DATA_PATH).value()
	var names := []
	for run in 2:
		var game := AquariumGame.create(content, 42)
		var given := []
		for count in 3:
			given.append(game.creature(game.buy_creature(&"guppy", 0).value())["name"])
		names.append(given)
	check_eq(names[0], names[1])


func test_save_round_trip_continues_identically() -> void:
	var content: AquariumDefinitions = AquariumDefinitions.load_file(DATA_PATH).value()
	var game := AquariumGame.create(content, 99)
	for step in 400:
		game.play_suggested()
		game.step()
	var text := JSON.stringify(game.to_dictionary())
	var restored := AquariumGame.restore(content, JSON.parse_string(text))
	check(restored.is_ok(), "restores: %s" % [restored.details()])
	if restored.is_failure():
		return
	var copy: AquariumGame = restored.value()
	check_eq(copy.coins, game.coins)
	check_eq(copy.creature_ids(), game.creature_ids())
	for step in 400:
		game.play_suggested()
		game.step()
		copy.play_suggested()
		copy.step()
	check_eq(JSON.stringify(copy.to_dictionary()), JSON.stringify(game.to_dictionary()))


func _check_refused(content: AquariumDefinitions, save: Dictionary, label: String) -> void:
	var outcome := AquariumGame.restore(content, save)
	check_eq(outcome.code(), &"save_incompatible", label)
	check(not outcome.details().get("problems", []).is_empty(), "%s is explained" % label)


func test_restore_refuses_what_does_not_fit() -> void:
	var content := _with_upgrades()
	var game := _game(content)
	_buy(game)
	var good := game.to_dictionary()
	check(AquariumGame.restore(content, good).is_ok())

	var save: Dictionary = good.duplicate(true)
	save["creatures"][0]["species"] = "eel"
	_check_refused(content, save, "an unknown species")
	save = good.duplicate(true)
	save["creatures"][0]["tank"] = 4
	_check_refused(content, save, "a tank that is not there")
	save = good.duplicate(true)
	save["tanks"][0]["kind"] = "pond"
	_check_refused(content, save, "an unknown kind of tank")
	save = good.duplicate(true)
	save["upgrades"] = ["gold"]
	_check_refused(content, save, "an unknown upgrade")
	save = good.duplicate(true)
	save["coins"] = -1
	_check_refused(content, save, "negative coins")
	save = good.duplicate(true)
	save["creatures"][0]["id"] = 50
	_check_refused(content, save, "an id that could be given again")
	save = good.duplicate(true)
	save.erase("rng")
	_check_refused(content, save, "a missing random stream")
	save = good.duplicate(true)
	for extra in 5:
		var twin: Dictionary = save["creatures"][0].duplicate()
		twin["id"] = extra + 2
		save["creatures"].append(twin)
	save["next_id"] = 10
	_check_refused(content, save, "an overfull tank")


func test_the_suggested_keeper_looks_after_things_first() -> void:
	var game := _game(_content({"dirt_per_size": 0.0}))
	_buy(game)
	for step in 4:
		game.step()
	check_eq(game.suggest()["do"], &"feed")
	check(game.play_suggested().is_ok())
	check_eq(game.suggest()["do"], &"buy_creature", "then it spends what it can spare")


func test_the_suggested_keeper_grows_the_shipped_aquarium() -> void:
	var content: AquariumDefinitions = AquariumDefinitions.load_file(DATA_PATH).value()
	for seed_value in [1, 2, 3]:
		var game := AquariumGame.create(content, seed_value)
		for step in 3600:
			for action in 4:
				if game.play_suggested().is_failure():
					break
			game.step()
		var done := 0
		for goal in game.goals():
			if goal["done"]:
				done += 1
		check(game.tank_count() >= 2, "seed %d: a second tank within an hour" % seed_value)
		check(done >= 6, "seed %d: %d goals done within an hour" % [seed_value, done])
		check(game.creature_count() >= 8, "seed %d: a stocked aquarium" % seed_value)


func test_a_tank_can_be_rebuilt_as_another_kind() -> void:
	var game := _game()
	var id := _buy(game)
	for step in 3:
		game.step()
	var dirt: float = game.tank(0)["dirt"]
	var before := game.coins
	check_eq(game.replace_cost(0, &"big"), 60 - 15, "the old tank's sale comes off the price")
	check_eq(game.replace_tank(0, &"big").value(), 45)
	check_eq(game.coins, before - 45)
	check_eq(game.tank(0)["capacity"], 10)
	check_eq(game.creature(id)["tank"], 0, "its creatures stay")
	check_near(game.tank(0)["dirt"], dirt, 1e-9, "and so does its water")
	check_eq(game.tank_count(), 1)


func test_rebuilding_is_refused_with_a_reason() -> void:
	var game := _game()
	check_eq(game.replace_tank(0, &"small").code(), &"same_kind")
	check_eq(game.replace_tank(0, &"pond").code(), &"unknown_tank")
	check_eq(game.replace_tank(5, &"big").code(), &"unknown_tank")
	check_eq(game.replace_cost(5, &"big"), 0)
	var poor := AquariumGame.create(_content({"start_coins": 20}), 1)
	check_eq(poor.replace_tank(0, &"big").code(), &"cannot_afford")
	game.replace_tank(0, &"big")
	_buy(game, &"whale")
	check_eq(game.replace_tank(0, &"small").code(), &"no_room", "its creatures would not fit")


func test_the_suggested_keeper_meets_every_shipped_goal() -> void:
	var content: AquariumDefinitions = AquariumDefinitions.load_file(DATA_PATH).value()
	# Seed 2026 once left the keeper with a gap too small for anything it
	# wanted, where it sat on its coins instead of buying another tank.
	for seed_value in [5, 7, 11, 2026]:
		var game := AquariumGame.create(content, seed_value)
		for step in 3600:
			for action in 4:
				if game.play_suggested().is_failure():
					break
			game.step()
		for goal in game.goals():
			check(goal["done"], "seed %d: '%s' is done within an hour" % [seed_value, goal["text"]])
		var left := game.feed().filter(func(e: Dictionary) -> bool: return e["kind"] == &"left")
		check_eq(left.size(), 0, "seed %d: nobody leaves" % seed_value)
		check_eq(game.tank_count(), content.max_tanks, "seed %d: every spot is used" % seed_value)


func test_coins_given_from_outside_are_not_takings() -> void:
	var game := _game()
	var before := game.coins
	var reported := game.reported
	var given := game.receive(500, "A sack of coins arrives.")
	check(given.is_ok())
	check_eq(given.value(), 500)
	check_eq(game.coins, before + 500)
	check_eq(game.earned, 0, "a gift counts towards no goal")
	check_eq(game.feed_since(reported)[0]["kind"], &"gift")
	check_eq(game.receive(0).code(), &"nothing_to_give")
	check_eq(game.receive(-5).code(), &"nothing_to_give")
	check_eq(game.coins, before + 500)
	var most := game.receive(AquariumDefinitions.MAX_COINS)
	check_eq(game.coins, AquariumDefinitions.MAX_COINS, "the purse has a limit")
	check_eq(most.value(), AquariumDefinitions.MAX_COINS - before - 500, "and says what fitted")
	var again := AquariumGame.restore(game.definitions, game.to_dictionary())
	check_eq((again.value() as AquariumGame).coins, game.coins, "gifts are saved with the rest")


func test_an_advantage_from_outside_lasts_until_it_is_taken_away() -> void:
	var game := _game()
	var more: Array = [{"stat": "income", "op": "multiply", "value": 1.25}]
	check(not game.has_perk(&"gold_sign"))
	check_near(game.stat(&"income"), 1.0, 1e-6)
	var given := game.set_perk(&"gold_sign", more, true, "A gold sign goes up.")
	check(given.is_ok() and given.value(), "it is given")
	check(game.has_perk(&"gold_sign"))
	check_near(game.stat(&"income"), 1.25, 1e-6)
	check_eq(game.feed()[-1]["text"], "A gold sign goes up.")
	var reported := game.reported
	var again := game.set_perk(&"gold_sign", more, true, "A gold sign goes up.")
	check(again.is_ok() and not again.value(), "giving it twice changes nothing")
	check_near(game.stat(&"income"), 1.25, 1e-6)
	check_eq(game.reported, reported, "and says nothing")

	var kept: AquariumGame = AquariumGame.restore(game.definitions, game.to_dictionary()).value()
	check(kept.has_perk(&"gold_sign"), "it is saved with the aquarium")
	check_near(kept.stat(&"income"), 1.25, 1e-6)

	var taken := game.set_perk(&"gold_sign", more, false)
	check(taken.is_ok() and taken.value())
	check_near(game.stat(&"income"), 1.0, 1e-6, "taken away, things are as they were")
	check(game.set_perk(&"", more, true).is_failure())
	var bad := game.set_perk(&"odd", [{"stat": "income", "op": "nonsense", "value": 2.0}], true)
	check(bad.is_failure() and not game.has_perk(&"odd"), "one that cannot be read is refused")
