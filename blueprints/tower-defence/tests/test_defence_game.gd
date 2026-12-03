extends TestCase

const Small := preload("res://tests/test_defence_definitions.gd")
const TPS := DefenceGame.TICKS_PER_SECOND


## The first small level: a straight path along row 1 of six squares, 30
## gold and 5 lives; wave one is two imps a second apart, wave two an ogre.
func _game() -> DefenceGame:
	return DefenceGame.create(Small.content(), 0)


func _run(game: DefenceGame, seconds: float) -> void:
	for step in int(round(seconds * TPS)):
		game.step()


func _kinds(game: DefenceGame) -> Array:
	return game.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_game_begins_with_the_levels_gold_and_lives() -> void:
	var game := _game()
	check_eq(game.gold, 30)
	check_eq(game.lives, 5)
	check_eq(game.wave_count(), 2)
	check_eq(game.waves_sent, 0)
	check(not game.wave_running() and not game.is_over())
	check_near(game.path_length(), 5.0)
	check_eq(game.place(0.0), Vector2(0, 1))
	check_eq(game.place(2.5), Vector2(2.5, 1))
	check_eq(game.place(99.0), Vector2(5, 1), "held to the end of the path")
	_run(game, 3.0)
	check_eq(game.tick, 90)
	check(game.enemies.is_empty(), "nothing comes until a wave is sent")


func test_a_tower_is_built_on_ground_for_its_cost() -> void:
	var game := _game()
	check(game.can_build(Vector2i(2, 0)))
	check(game.build(Vector2i(2, 0), &"bolt").is_ok())
	check_eq(game.gold, 20)
	check_eq(game.tower_at(Vector2i(2, 0))["kind"], &"bolt")
	check_eq(game.tower_squares(), [Vector2i(2, 0)] as Array[Vector2i])
	check(not game.can_build(Vector2i(2, 0)))
	check_eq(game.build(Vector2i(2, 0), &"bolt").code(), &"occupied")
	check_eq(game.build(Vector2i(2, 1), &"bolt").code(), &"not_ground", "the path")
	check_eq(game.build(Vector2i(2, 2), &"bolt").code(), &"not_ground", "a blocked square")
	check_eq(game.build(Vector2i(9, 9), &"bolt").code(), &"not_ground", "off the map")
	check_eq(game.build(Vector2i(3, 0), &"laser").code(), &"unknown_tower")
	game.gold = 19
	check_eq(game.build(Vector2i(3, 0), &"bomb").code(), &"cannot_afford")
	check_eq(game.gold, 19, "a build refused costs nothing")
	check(game.tower_at(Vector2i(3, 0)).is_empty())


func test_a_tower_is_upgraded_and_sold() -> void:
	var game := _game()
	var at := Vector2i(2, 0)
	check_eq(game.upgrade(at).code(), &"no_tower")
	check_eq(game.sell(at).code(), &"no_tower")
	check_eq(game.upgrade_cost(at), -1)
	check_eq(game.sell_value(at), 0)
	game.build(at, &"bolt")
	check_near(game.tower_stats(at)["range"], 1.5)
	check_eq(game.upgrade_cost(at), 8)
	check_eq(game.sell_value(at), 5, "half of the 10 spent")
	check(game.upgrade(at).is_ok())
	check_eq(game.gold, 12)
	check_near(game.tower_stats(at)["range"], 2.5)
	check_eq(game.upgrade_cost(at), -1)
	check_eq(game.upgrade(at).code(), &"full")
	check_eq(game.sell_value(at), 9, "half of the 18 spent")
	check_eq(game.sell(at).value(), 9)
	check_eq(game.gold, 21)
	check(game.can_build(at), "and the ground is free again")
	check(game.tower_squares().is_empty())
	check_eq(_kinds(game), [&"built", &"upgraded", &"sold"])
	game.gold = 3
	game.build(Vector2i(3, 0), &"bolt")
	check_eq(game.upgrade(Vector2i(3, 0)).code(), &"no_tower", "it could not be afforded")


func test_a_wave_comes_in_one_at_a_time() -> void:
	var game := _game()
	check_eq(game.start_wave().value(), 1)
	check(game.wave_running())
	check_eq(game.coming(), 2)
	check_eq(game.start_wave().code(), &"wave_running")
	game.step()
	check_eq(game.enemies.size(), 1, "the first comes in at once")
	_run(game, 0.9)
	check_eq(game.enemies.size(), 1)
	_run(game, 0.2)
	check_eq(game.enemies.size(), 2, "the second a second later")
	check_eq(game.coming(), 0)
	check_near(game.enemies[0]["distance"], 1.1, 0.05, "an imp walks a square a second")
	check(game.enemies[0]["id"] != game.enemies[1]["id"])


func test_enemies_that_get_through_cost_lives() -> void:
	var game := _game()
	game.start_wave()
	_run(game, 5.2)
	check_eq(game.lives, 4, "the first imp reached the end")
	_run(game, 1.0)
	check_eq(game.lives, 3)
	check(not game.wave_running(), "and the wave is over")
	check_eq(game.gold, 40, "which still pays its bonus")
	check_eq(_kinds(game).slice(-3), [&"leaked", &"leaked", &"wave_cleared"])
	game.start_wave()
	_run(game, 11.0)
	check_eq(game.lives, 0, "an ogre costs three")
	check(game.is_lost and game.is_over())
	check_eq(game.stars(), 0)
	check_eq(_kinds(game).back(), &"lost")
	var tick := game.tick
	game.step()
	check_eq(game.tick, tick, "nothing moves once it is over")
	check_eq(game.build(Vector2i(0, 0), &"bolt").code(), &"over")
	check_eq(game.start_wave().code(), &"over")


func test_a_tower_shoots_what_comes_in_reach_and_is_paid_for_it() -> void:
	var game := _game()
	game.build(Vector2i(2, 0), &"bolt")
	game.start_wave()
	_run(game, 0.3)
	check(not _kinds(game).has(&"shot"), "out of reach at the start of the path")
	_run(game, 1.2)
	check(_kinds(game).has(&"shot"))
	var shot: Dictionary = {}
	for entry in game.events.recent():
		if entry["kind"] == &"shot" and shot.is_empty():
			shot = entry
	check_eq(shot["from"], Vector2i(2, 0))
	check_eq(shot["tower"], &"bolt")
	check(Vector2(2, 0).distance_to(shot["to"]) <= 1.5 + 0.001, "it fired within its range")
	_run(game, 5.0)
	check_eq(game.lives, 5, "two shots stop an imp, and nothing got through")
	check_eq(_kinds(game).count(&"killed"), 2)
	check_eq(game.gold, 20 + 3 + 3 + 10, "a bounty for each and the wave's bonus")


func test_a_tower_waits_out_its_cooldown() -> void:
	var content := Small.content()
	content.enemy(&"imp")["health"] = 1000.0
	var game := DefenceGame.create(content, 0)
	game.build(Vector2i(2, 0), &"bolt")
	game.start_wave()
	_run(game, 2.5)
	var shots := _kinds(game).count(&"shot")
	check(shots >= 2 and shots <= 4, "about two shots a second once in reach: %d" % shots)


func test_the_enemy_furthest_along_is_shot_first() -> void:
	var content := Small.content()
	content.enemy(&"imp")["health"] = 1000.0
	var game := DefenceGame.create(content, 0)
	game.start_wave()
	_run(game, 2.6)
	game.build(Vector2i(2, 0), &"bolt")
	game.step()
	var first: Dictionary = game.enemies[0]
	var second: Dictionary = game.enemies[1]
	check(first["distance"] > second["distance"])
	check(first["health"] < first["full"], "the leader was hit")
	check_near(second["health"], second["full"], 1e-9, "and the one behind was not")


func test_a_splash_hurts_everything_near_where_it_lands() -> void:
	var content := Small.content()
	content.enemy(&"imp")["health"] = 1000.0
	var game := DefenceGame.create(content, 0)
	game.gold = 100
	game.start_wave()
	_run(game, 2.6)
	game.build(Vector2i(2, 0), &"bomb")
	game.step()
	check(game.enemies[0]["health"] < game.enemies[0]["full"])
	check(game.enemies[1]["health"] < game.enemies[1]["full"], "a square behind, inside the burst")


func test_a_slowed_enemy_walks_slower_for_a_while() -> void:
	var content := Small.content()
	content.enemy(&"imp")["speed"] = 0.5
	var game := DefenceGame.create(content, 0)
	game.build(Vector2i(1, 0), &"chill")
	game.start_wave()
	_run(game, 2.2)
	var enemy: Dictionary = game.enemies[0]
	check(enemy["slow_ticks"] > 0, "it was chilled")
	var before: float = enemy["distance"]
	_run(game, 1.0)
	check_near(enemy["distance"] - before, 0.25, 0.03, "half of half a square a second")


func test_seeing_off_every_wave_wins_with_stars_by_lives() -> void:
	var content := Small.content()
	content.enemy(&"ogre")["health"] = 20.0
	var game := DefenceGame.create(content, 0)
	game.build(Vector2i(2, 0), &"bolt")
	game.build(Vector2i(3, 0), &"bolt")
	game.start_wave()
	_run(game, 8.0)
	check(not game.is_over(), "a wave is still to come")
	game.start_wave()
	_run(game, 12.0)
	check(game.is_won)
	check_eq(game.stars(), 3)
	check_eq(_kinds(game).back(), &"won")
	check_eq(game.start_wave().code(), &"over")
	for case: Array in [[5, 3], [4, 3], [3, 2], [2, 2], [1, 1]]:
		game.lives = case[0]
		check_eq(game.stars(), case[1], "%d of 5 lives left" % case[0])


func test_no_wave_can_be_sent_after_the_last() -> void:
	var game := _game()
	game.lives = 100
	game.start_wave()
	_run(game, 8.0)
	game.start_wave()
	_run(game, 12.0)
	check(game.is_won, "the ogre walked through, and there were lives to spare")
	check_eq(game.waves_sent, 2)


func test_the_same_play_plays_out_the_same() -> void:
	var content: DefenceDefinitions = DefenceDefinitions.load_file(Small.DATA_PATH).value()
	var first := DefenceGame.create(content, 1)
	var second := DefenceGame.create(content, 1)
	DefencePilot.new().play(first, TPS * 60)
	DefencePilot.new().play(second, TPS * 60)
	check(first.tick > 100)
	check_eq(first.gold, second.gold)
	check_eq(first.lives, second.lives)
	check_eq(first.enemies, second.enemies)
	check_eq(first.tower_squares(), second.tower_squares())
