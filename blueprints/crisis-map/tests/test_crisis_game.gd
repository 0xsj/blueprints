extends TestCase

const DATA_PATH := "res://data/crisis.json"
const PLAYING := CrisisGame.Phase.PLAYING

# A line of regions running east, which is the way the wind blows in fixtures.
const LINE: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]


## Small, exact content. Each test overrides the few numbers it is about.
func _content(scenario: Dictionary = {}, stats: Dictionary = {}, extra: Dictionary = {}) -> Outcome:
	var data := {
		"scenario":
		{
			"radius": 1,
			"towns": 1,
			"season_ticks": 5,
			"ignition_ticks": [0],
			"start_budget": 10,
			"crews": 2,
			"event_interval": 0,
			"lose_towns": 1,
			"firebreak_cost": 4,
			"drop_cost": 3,
			"drop_cooldown": 5,
		},
		"stats":
		{
			"growth": 0.1,
			"crew_power": 0.2,
			"spread": 0.0,
			"burn_rate": 1.0,
			"income": 1.0,
			"firebreak": 0.0,
			"drop_power": 0.5,
			"wind_bonus": 0.0,
		},
		"terrains":
		[
			{
				"id": "town",
				"name": "Town",
				"town": true,
				"fuel": 10,
				"flammability": 1,
				"value": 10
			},
			{
				"id": "grass",
				"name": "Grass",
				"fuel": 10,
				"flammability": 1,
				"value": 2,
				"weight": 1
			},
			{"id": "tinder", "name": "Tinder", "fuel": 10, "flammability": 3, "value": 1},
			{"id": "lake", "name": "Lake", "fuel": 0, "flammability": 0, "value": 1},
		],
		"upgrades":
		[
			{
				"id": "crew",
				"name": "Extra crew",
				"cost": 6,
				"modifiers": [{"stat": "crews", "op": "add", "value": 1}],
			},
			{
				"id": "tools",
				"name": "Tools",
				"cost": 3,
				"requires": ["crew"],
				"modifiers": [{"stat": "crew_power", "op": "scale", "value": 0.5}],
			},
		],
	}
	data["scenario"].merge(scenario, true)
	data["stats"].merge(stats, true)
	data.merge(extra, true)
	return CrisisDefinitions.from_dictionary(data)


func _game(
	kinds: Array[StringName],
	scenario: Dictionary = {},
	stats: Dictionary = {},
	extra: Dictionary = {}
) -> CrisisGame:
	var cells: Array[Vector2i] = LINE.slice(0, kinds.size())
	var map: HexMap = HexMap.from_cells(cells).value()
	return CrisisGame.create_on(_content(scenario, stats, extra).value(), map, kinds, 1)


func _lone_fire(scenario: Dictionary = {}, stats: Dictionary = {}) -> CrisisGame:
	var game := _game([&"grass", &"lake", &"lake"], scenario, stats)
	game.step()
	return game


func test_fixture_content_is_valid() -> void:
	var outcome := _content()
	check(outcome.is_ok(), "fixture loads: %s" % [outcome.details()])


func test_a_scheduled_fire_starts_and_grows() -> void:
	var game := _lone_fire()
	var region := game.region(0)
	check(region["burning"], "the only flammable region caught fire")
	# It starts at 0.3, burns 0.3 of fuel, and grows by 0.1.
	check_near(region["heat"], 0.4)
	check_near(region["fuel"], 9.7)
	check_eq(game.burning_count(), 1)
	check_eq(game.feed()[0]["kind"], &"ignition")
	check_eq(game.feed()[0]["region"], 0)
	check_eq(game.tick, 1)


func test_an_unfought_fire_burns_the_region_out() -> void:
	var game := _lone_fire({"season_ticks": 100})
	var before := game.score()
	var steps := 0
	while game.region(0)["burning"] and steps < 200:
		game.step()
		steps += 1
	var region := game.region(0)
	check(region["burned"], "the region burned out")
	check_near(region["fuel"], 0.0)
	check_eq(game.score(), before - 2, "its value is lost")
	check_eq(game.feed()[-1]["kind"], &"burned")


func test_crews_put_a_fire_out() -> void:
	var game := _lone_fire()
	check(game.assign_crew(0).is_ok(), "first crew")
	check(game.assign_crew(0).is_ok(), "second crew")
	check_eq(game.free_crews(), 0)
	check_eq(game.assign_crew(0).code(), &"no_free_crew")
	# Each tick: +0.1 growth, -0.4 from two crews.
	game.step()
	check_near(game.region(0)["heat"], 0.1)
	game.step()
	var region := game.region(0)
	check(not region["burning"], "the fire is out")
	check(not region["burned"], "and the region survived")
	check(region["fuel"] > 0.0, "with fuel left")
	check_eq(game.free_crews(), 2, "the crews came back")
	check_eq(game.feed()[-1]["kind"], &"out")


func test_crews_can_be_recalled() -> void:
	var game := _lone_fire()
	game.assign_crew(0)
	check(game.recall_crew(0).is_ok(), "a crew comes back")
	check_eq(game.free_crews(), 2)
	check_eq(game.recall_crew(0).code(), &"no_crew_there")
	check_eq(game.assign_crew(1).code(), &"not_burning")
	check_eq(game.assign_crew(99).code(), &"unknown_region")


func test_fire_spreads_downwind_when_certain() -> void:
	# Heat 0.3 × flammability 3 × (1 + wind bonus 5) is well over 1.
	var game := _game([&"grass", &"tinder"], {}, {"spread": 1.0, "wind_bonus": 5.0})
	game.step()
	check(game.region(0)["burning"] or game.region(1)["burning"], "a fire started")
	var steps := 0
	while game.burning_count() < 2 and game.phase == PLAYING and steps < 20:
		game.step()
		steps += 1
	check_eq(game.burning_count(), 2, "both regions are burning")


func test_fire_never_spreads_when_spread_is_zero() -> void:
	var game := _game([&"grass", &"lake", &"lake"], {"season_ticks": 100}, {"spread": 0.0})
	var both := _game([&"tinder", &"tinder"], {"season_ticks": 100}, {"spread": 0.0})
	for step in 30:
		game.step()
		both.step()
	check_eq(both.burning_count() + _burned_count(both), 1, "only the region that was lit burned")
	check(not game.region(1)["burning"], "water never burns")


func test_a_perfect_firebreak_stops_a_certain_spread() -> void:
	var stats := {"spread": 1.0, "wind_bonus": 5.0, "firebreak": 0.0, "growth": 0.0}
	var game := _game([&"grass", &"tinder", &"lake"], {"ignition_ticks": [3]}, stats)
	check(game.build_firebreak(1).is_ok(), "a firebreak is cut before the fire")
	check_eq(game.budget, 6)
	# The fire may start in either region, so both get one: whichever is lit,
	# the other is protected.
	check(game.build_firebreak(0).is_ok(), "and one on the first region too")
	for step in 12:
		game.step()
	var burning_or_burned := game.burning_count() + _burned_count(game)
	check_eq(burning_or_burned, 1, "the fire stayed where it started")


func test_firebreak_refusals() -> void:
	var game := _lone_fire()
	check_eq(game.build_firebreak(0).code(), &"cannot_build", "not on a burning region")
	check_eq(game.build_firebreak(1).code(), &"cannot_build", "not on water")
	check_eq(game.build_firebreak(7).code(), &"unknown_region")
	var poor := _game([&"grass", &"grass"], {"start_budget": 3, "ignition_ticks": []})
	check_eq(poor.build_firebreak(0).code(), &"not_enough_budget")
	check_eq(poor.budget, 3, "a refused purchase costs nothing")
	var rich := _game([&"grass", &"grass"], {"ignition_ticks": []})
	rich.build_firebreak(0)
	check_eq(rich.build_firebreak(0).code(), &"already_built")
	check(rich.region(0)["firebreak"], "the firebreak is recorded")


func test_water_drop_cools_and_has_a_cooldown() -> void:
	var game := _lone_fire({"season_ticks": 100})
	check(game.water_drop(0).is_ok(), "the drop lands")
	check(not game.region(0)["burning"], "0.4 of heat minus 0.5 puts it out")
	check_eq(game.budget, 8, "ten, plus one of income, minus three")
	check_eq(game.drop_ready_in(), 5)
	check_eq(game.water_drop(0).code(), &"not_burning")

	var second := _lone_fire({"season_ticks": 100}, {"drop_power": 0.1})
	second.water_drop(0)
	check_near(second.region(0)["heat"], 0.3, 1e-9, "a weak drop only cools the fire")
	var refused := second.water_drop(0)
	check_eq(refused.code(), &"not_ready")
	check_eq(refused.details(), {"ticks": 5})
	for step in 5:
		second.step()
	check_eq(second.drop_ready_in(), 0, "the cooldown counts down with the ticks")


func test_income_arrives_each_tick() -> void:
	var game := _game([&"grass"], {"ignition_ticks": [], "season_ticks": 50}, {"income": 0.5})
	check_eq(game.budget, 10)
	game.step()
	check_eq(game.budget, 10, "half a unit is not yet spendable")
	game.step()
	check_eq(game.budget, 11)


func test_upgrades_change_the_numbers() -> void:
	var game := _game([&"grass"], {"ignition_ticks": []})
	check_eq(game.buy_upgrade(&"tools").code(), &"requirement_missing")
	check_eq(game.buy_upgrade(&"nope").code(), &"unknown_upgrade")
	check_eq(game.total_crews(), 2)
	check(game.buy_upgrade(&"crew").is_ok(), "the first upgrade is bought")
	check_eq(game.total_crews(), 3)
	check_eq(game.budget, 4)
	check(game.owns(&"crew"), "and recorded")
	check_eq(game.buy_upgrade(&"crew").code(), &"already_owned")
	check(game.buy_upgrade(&"tools").is_ok(), "its follow-up can now be bought")
	check_near(game.stat(&"crew_power"), 0.3, 1e-9, "0.2 scaled up by half")
	var explained := game.stat_breakdown(&"crew_power")
	check_near(explained["base"], 0.2)
	check_eq(explained["parts"].size(), 1)
	check_eq(game.buy_upgrade(&"tools").code(), &"already_owned")


func test_upgrades_cannot_be_bought_without_budget() -> void:
	var game := _game([&"grass"], {"ignition_ticks": [], "start_budget": 5})
	check_eq(game.buy_upgrade(&"crew").code(), &"not_enough_budget")
	check(not game.owns(&"crew"), "nothing was bought")
	check_eq(game.total_crews(), 2)


func test_events_apply_timed_modifiers() -> void:
	var events := {
		"events":
		[
			{
				"id": "heatwave",
				"text": "Heatwave.",
				"modifiers": [{"stat": "growth", "op": "multiply", "value": 2.0, "ticks": 3}],
			}
		]
	}
	var game := _game(
		[&"lake"], {"ignition_ticks": [], "event_interval": 4, "season_ticks": 50}, {}, events
	)
	for step in 4:
		game.step()
	check_near(game.stat(&"growth"), 0.1, 1e-9, "no event has happened yet")
	game.step()
	check_near(game.stat(&"growth"), 0.2, 1e-9, "the event doubles growth")
	check_eq(game.feed()[-1]["kind"], &"event")
	game.step()
	game.step()
	check_near(game.stat(&"growth"), 0.1, 1e-9, "and wears off after three ticks")


func test_wind_shift_keeps_the_wind_valid() -> void:
	var events := {"events": [{"id": "shift", "text": "Wind shift.", "wind_shift": true}]}
	var game := _game(
		[&"lake"], {"ignition_ticks": [], "event_interval": 1, "season_ticks": 60}, {}, events
	)
	var seen := {}
	for step in 50:
		game.step()
		check(game.wind >= 0 and game.wind < 6, "wind is a direction")
		seen[game.wind] = true
	check(seen.size() > 1, "the wind really changes")


func test_a_quiet_season_is_won() -> void:
	var game := _game([&"grass", &"town"], {"ignition_ticks": [], "season_ticks": 5})
	for step in 4:
		game.step()
	check_eq(game.phase, PLAYING, "the season is not over yet")
	game.step()
	check_eq(game.phase, CrisisGame.Phase.WON)
	check_eq(game.score(), 12)
	game.step()
	check_eq(game.tick, 5, "nothing happens after the end")
	check_eq(game.assign_crew(0).code(), &"game_over")
	check_eq(game.buy_upgrade(&"crew").code(), &"game_over")


func test_the_season_runs_on_until_the_fires_are_out() -> void:
	var game := _game([&"grass", &"lake"], {"ignition_ticks": [3], "season_ticks": 5})
	for step in 5:
		game.step()
	check_eq(game.phase, PLAYING, "a fire is still burning at the end of the season")
	var steps := 0
	while game.phase == PLAYING and steps < 100:
		game.step()
		steps += 1
	check_eq(game.phase, CrisisGame.Phase.WON, "it ends once the fire has burned out")


func test_losing_a_town_loses_the_season() -> void:
	var game := _game([&"town", &"lake"], {"season_ticks": 100})
	var steps := 0
	while game.phase == PLAYING and steps < 100:
		game.step()
		steps += 1
	check_eq(game.phase, CrisisGame.Phase.LOST)
	check_eq(game.towns_lost(), 1)
	check_eq(game.feed()[-1]["kind"], &"town_lost")


func test_generated_maps_follow_the_scenario() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	var game := CrisisGame.create(content, 11)
	check_eq(game.map.size(), 37)
	var towns := 0
	for index in game.map.size():
		if game.region(index)["town"]:
			towns += 1
	check_eq(towns, content.towns)
	check_eq(game.budget, content.start_budget)
	check_eq(game.total_crews(), content.crews)
	check(game.wind >= 0 and game.wind < 6, "wind is a direction")


func test_same_seed_gives_the_same_season() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	var first := _play(CrisisGame.create(content, 2026))
	var second := _play(CrisisGame.create(content, 2026))
	check_eq(first, second)
	check(first != _play(CrisisGame.create(content, 2027)), "another seed gives another season")


func test_seasons_finish_on_many_seeds() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	for seed_value in range(1, 9):
		var summary := _play(CrisisGame.create(content, seed_value))
		check(summary["phase"] != "playing", "seed %d reaches an end" % seed_value)


func test_a_saved_season_continues_exactly() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	for stop_at: int in [0, 20, 90, 180]:
		var original := CrisisGame.create(content, 31)
		_play(original, stop_at)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(original.to_dictionary()))
		var outcome := CrisisGame.restore(content, saved)
		check(outcome.is_ok(), "restore at tick %d: %s" % [stop_at, outcome.details()])
		if outcome.is_failure():
			continue
		var restored: CrisisGame = outcome.value()
		check_eq(restored.tick, original.tick)
		check_eq(restored.budget, original.budget)
		check_eq(restored.free_crews(), original.free_crews())
		check_eq(restored.towns_lost(), original.towns_lost())
		check_eq(_play(restored), _play(original), "the rest of the season from tick %d" % stop_at)


func test_damaged_saves_are_refused() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	var game := CrisisGame.create(content, 5)
	_play(game, 60)
	var good: Dictionary = JSON.parse_string(JSON.stringify(game.to_dictionary()))
	check(CrisisGame.restore(content, good).is_ok(), "the undamaged save restores")
	var damage := {
		"no cells": func(d: Dictionary) -> void: d.erase("cells"),
		"repeated cell": func(d: Dictionary) -> void: d["cells"][1] = d["cells"][0],
		"short terrain": func(d: Dictionary) -> void: d["terrain"].pop_back(),
		"unknown terrain": func(d: Dictionary) -> void: d["terrain"][0] = "lava",
		"heat out of range": func(d: Dictionary) -> void: d["heat"][0] = 7.0,
		"fractional crews": func(d: Dictionary) -> void: d["crews"][0] = 0.5,
		"too many crews out": func(d: Dictionary) -> void: d["crews"][0] = 40,
		"negative budget": func(d: Dictionary) -> void: d["budget"] = -1,
		"wind out of range": func(d: Dictionary) -> void: d["wind"] = 9,
		"unknown phase": func(d: Dictionary) -> void: d["phase"] = "paused",
		"bad rng": func(d: Dictionary) -> void: d["rng"] = {},
		"unknown upgrade": func(d: Dictionary) -> void: d["owned"] = ["laser"],
		"bad modifier": func(d: Dictionary) -> void: d["modifiers"] = [{"source": "x"}],
		"burned and burning": func(d: Dictionary) -> void: _mark_burned_and_burning(d),
	}
	for label: String in damage:
		var copy := good.duplicate(true)
		(damage[label] as Callable).call(copy)
		check_eq(CrisisGame.restore(content, copy).code(), &"save_incompatible", label)


func _mark_burned_and_burning(saved: Dictionary) -> void:
	saved["burned"][0] = 1
	saved["heat"][0] = 0.5


func _burned_count(game: CrisisGame) -> int:
	var count := 0
	for index in game.map.size():
		if game.region(index)["burned"]:
			count += 1
	return count


## Plays with a simple policy until the season ends or [param until_tick] is
## reached, and reports how it went.
func _play(game: CrisisGame, until_tick: int = 5000) -> Dictionary:
	while game.phase == PLAYING and game.tick < until_tick:
		_act(game)
		game.step()
	return {
		"phase": CrisisGame.PHASE_NAMES[game.phase],
		"tick": game.tick,
		"score": game.score(),
		"towns_lost": game.towns_lost(),
		"budget": game.budget,
	}


## Sends crews to the hottest fires, drops water on the worst, and buys the
## first upgrade it can afford.
func _act(game: CrisisGame) -> void:
	var fires: Array[Dictionary] = []
	for index in game.map.size():
		var region := game.region(index)
		if region["burning"]:
			fires.append(region)
	fires.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["heat"] > b["heat"])
	if not fires.is_empty():
		game.water_drop(fires[0]["index"])
	for fire in fires:
		if game.free_crews() <= 0:
			break
		if game.region(fire["index"])["burning"]:
			game.assign_crew(fire["index"])
	for upgrade_id in game.definitions.upgrade_ids:
		if not game.owns(upgrade_id) and game.buy_upgrade(upgrade_id).is_ok():
			break


func test_acting_beats_doing_nothing() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	var idle_score := 0
	var played_score := 0
	var idle_wins := 0
	for seed_value in range(1, 9):
		var idle := CrisisGame.create(content, seed_value)
		while idle.phase == PLAYING and idle.tick < 5000:
			idle.step()
		idle_score += idle.score()
		if idle.phase == CrisisGame.Phase.WON:
			idle_wins += 1
		played_score += _play(CrisisGame.create(content, seed_value))["score"]
	check_eq(idle_wins, 0, "a season left alone is always lost")
	check(played_score > idle_score, "fighting the fires saves more than watching them")
