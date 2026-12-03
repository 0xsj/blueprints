extends TestCase

const Small := preload("res://tests/test_survivor_definitions.gd")
const TPS := SurvivorRun.TICKS_PER_SECOND


func _run(content: SurvivorDefinitions = null, seed_value: int = 7) -> SurvivorRun:
	return SurvivorRun.create(content if content != null else Small.content(), seed_value)


func _steps(run: SurvivorRun, seconds: float) -> void:
	for step in int(round(seconds * TPS)):
		run.step()


## Puts an enemy where a test wants it.
func _enemy(run: SurvivorRun, kind: StringName, at: Vector2, health: float = -1.0) -> Dictionary:
	var full: float = run.content.enemy(kind)["health"] if health < 0.0 else health
	var made := {
		"id": 900 + run.enemies.size(),
		"kind": kind,
		"at": at,
		"health": full,
		"full": full,
		"speed": 0.0,
		"wait": 0,
	}
	run.enemies.append(made)
	return made


func _kinds(run: SurvivorRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_run_begins_with_full_health_and_the_first_weapon() -> void:
	var run := _run()
	check_near(run.health, 50.0)
	check_near(run.max_health, 50.0)
	check_eq(run.level, 1)
	check_eq(run.weapon_level(&"dart"), 1)
	check_eq(run.weapon_level(&"ring"), 0)
	check_eq(run.position, Vector2.ZERO)
	check_near(run.seconds_left(), 20.0)
	check_eq(run.xp_needed(), 2)
	check(not run.awaiting_choice() and not run.is_over())


func test_the_player_goes_where_they_are_steered_and_no_further_than_the_fence() -> void:
	var run := _run(Small.quiet())
	run.steer(Vector2.RIGHT)
	_steps(run, 1.0)
	check_near(run.position.x, 4.0, 0.01, "four metres a second")
	run.steer(Vector2(0.0, 0.5))
	_steps(run, 1.0)
	check_near(run.position.y, 2.0, 0.01, "half a push is half the speed")
	run.steer(Vector2(30.0, 0.0))
	_steps(run, 5.0)
	check_near(run.position.length(), 10.0 - 0.4, 0.01, "held inside the arena")
	run.steer(Vector2(NAN, 1.0))
	var at := run.position
	_steps(run, 1.0)
	check_eq(run.position, at, "what is not a direction stops them")


func test_enemies_come_in_at_a_distance_and_walk_at_the_player() -> void:
	var run := _run()
	run.step()
	check_eq(run.enemies.size(), 1, "the first lot comes at once")
	var enemy: Dictionary = run.enemies[0]
	check_near((enemy["at"] as Vector2).length(), 6.0, 0.1, "the spawn distance away")
	var before: float = (enemy["at"] as Vector2).length()
	_steps(run, 0.5)
	check((enemy["at"] as Vector2).length() < before, "and closes in")
	check(enemy["speed"] >= 1.8 and enemy["speed"] <= 2.2, "at about its speed")


func test_no_more_enemies_come_than_the_most_allowed() -> void:
	var content := Small.content()
	content.weapon(&"dart")["levels"][0]["damage"] = 0.0
	content.enemy(&"bug")["damage"] = 0.0
	content.enemy(&"ox")["damage"] = 0.0
	var run := _run(content)
	_steps(run, 15.0)
	check_eq(run.enemies.size(), 5 + 1, "five and the boss, which comes whatever")


func test_a_boss_comes_at_its_time_and_enemies_get_tougher() -> void:
	var content := Small.content()
	content.weapon(&"dart")["levels"][0]["damage"] = 0.0
	content.enemy(&"bug")["damage"] = 0.0
	var run := _run(content)
	_steps(run, 4.9)
	check(run.enemies.all(func(enemy: Dictionary) -> bool: return enemy["kind"] == &"bug"))
	_steps(run, 0.2)
	var bosses := run.enemies.filter(func(enemy: Dictionary) -> bool: return enemy["kind"] == &"ox")
	check_eq(bosses.size(), 1)
	check_near(bosses[0]["full"], 100.0 * (1.0 + 0.5 * 5.0 / 60.0), 0.5, "tougher by the minute")


func test_an_enemy_that_reaches_the_player_hurts_them_now_and_then() -> void:
	var run := _run(Small.quiet())
	run.content.weapon(&"dart")["levels"][0]["damage"] = 0.0
	_enemy(run, &"bug", Vector2(0.5, 0.0))
	run.step()
	check_near(run.health, 45.0)
	_steps(run, 0.4)
	check_near(run.health, 45.0, 1e-9, "not again within the gap")
	_steps(run, 0.2)
	check_near(run.health, 40.0)
	check(_kinds(run).has(&"hurt"))


func test_no_health_ends_the_run() -> void:
	var run := _run(Small.quiet())
	run.content.weapon(&"dart")["levels"][0]["damage"] = 0.0
	_enemy(run, &"ox", Vector2(0.5, 0.0))
	_steps(run, 2.0)
	check(run.is_lost and run.is_over())
	check_near(run.health, 0.0)
	check_eq(_kinds(run).back(), &"lost")
	var tick := run.tick
	run.step()
	check_eq(run.tick, tick, "nothing moves once it is over")


func test_a_bolt_flies_at_the_nearest_enemy_and_hurts_it() -> void:
	var run := _run(Small.quiet())
	var near := _enemy(run, &"ox", Vector2(4.0, 0.0))
	var far := _enemy(run, &"ox", Vector2(0.0, 8.0))
	run.step()
	check_eq(run.bolts.size(), 1)
	check((run.bolts[0]["step"] as Vector2).x > 0.0, "towards the nearer one")
	_steps(run, 0.4)
	check_near(near["health"], 95.0)
	check_near(far["health"], 100.0)
	check(run.bolts.is_empty(), "and the bolt is spent")
	_steps(run, 0.2)
	check_eq(run.bolts.size(), 1, "the next is fired when the cooldown is out")


func test_nothing_is_fired_with_nobody_to_fire_at() -> void:
	var run := _run(Small.quiet())
	_steps(run, 2.0)
	check(run.bolts.is_empty())
	check(not _kinds(run).has(&"shot"))


func test_more_bolts_fan_out_and_a_piercing_one_goes_on() -> void:
	var content := Small.quiet()
	var run := _run(content)
	run._weapons[&"dart"] = 2
	var first := _enemy(run, &"bug", Vector2(3.0, 0.0), 100.0)
	var behind := _enemy(run, &"bug", Vector2(5.5, 0.0), 100.0)
	run.step()
	check_eq(run.bolts.size(), 3, "three bolts a shot at the second level")
	var angles := run.bolts.map(
		func(bolt: Dictionary) -> float: return (bolt["step"] as Vector2).angle()
	)
	check(angles[0] < angles[1] and angles[1] < angles[2], "fanned out")
	_steps(run, 0.45)
	check_near(first["health"], 95.0)
	check_near(behind["health"], 95.0, 1e-9, "the middle bolt went through to the one behind")


func test_a_kill_leaves_a_gem_and_gems_are_picked_up_in_reach() -> void:
	var run := _run(Small.quiet())
	_enemy(run, &"bug", Vector2(3.0, 0.0), 4.0)
	_steps(run, 0.4)
	check_eq(run.kills, 1)
	check(run.enemies.is_empty())
	check_eq(run.gems.size(), 1)
	check_eq(run.gems[0]["at"], Vector2(3.0, 0.0))
	check_eq(run.xp, 0, "out of reach where it lies")
	run.steer(Vector2.RIGHT)
	_steps(run, 0.5)
	check(run.gems.is_empty(), "walked up to, it is taken")
	check_eq(run.xp, 1)
	check(_kinds(run).has(&"killed") and _kinds(run).has(&"gathered"))


func test_enough_experience_gains_a_level_and_stops_the_run_for_a_choice() -> void:
	var run := _run(Small.quiet())
	run.gems.append({"at": Vector2.ZERO, "xp": 2})
	run.step()
	check_eq(run.level, 2)
	check_eq(run.xp, 0)
	check(run.awaiting_choice())
	check_eq(run.offers.size(), 3, "three things on offer")
	var ids := {}
	for offer in run.offers:
		ids[offer["id"]] = true
		check(not (offer["name"] as String).is_empty())
	check_eq(ids.size(), 3, "all different")
	var tick := run.tick
	run.step()
	check_eq(run.tick, tick, "the run waits")
	check_eq(run.choose(7).code(), &"bad_choice")
	check_eq(run.choose(-1).code(), &"bad_choice")
	check(run.choose(0).is_ok())
	check(not run.awaiting_choice())
	check_eq(run.choose(0).code(), &"no_choice")
	run.step()
	check_eq(run.tick, tick + 1, "and goes on")


func test_several_levels_at_once_are_spent_one_after_another() -> void:
	var run := _run(Small.quiet())
	run.gems.append({"at": Vector2.ZERO, "xp": 2 + 3 + 1})
	run.step()
	check_eq(run.level, 3)
	check_eq(run.xp, 1)
	run.choose(0)
	check(run.awaiting_choice(), "a second choice follows the first")
	run.choose(0)
	check(not run.awaiting_choice())


func test_a_weapon_taken_is_held_and_a_passive_does_what_it_says() -> void:
	var run := _run(Small.quiet())
	run.health = 20.0
	for wanted: StringName in [&"ring", &"tough", &"quick", &"reach", &"patch"]:
		run.offers = [
			{
				"kind": &"passive" if run.content.weapon(wanted).is_empty() else &"weapon",
				"id": wanted,
				"level": 1,
				"name": "x",
				"description": "x"
			}
		]
		run._owed = 1
		check(run.choose(0).is_ok())
	check_eq(run.weapon_level(&"ring"), 1)
	check_near(run.max_health, 60.0)
	check_near(run.speed(), 6.0, 0.001, "half as fast again")
	check_near(run.pickup_range(), 3.2, 0.001, "twice the reach")
	check_near(run.health, 60.0, 1e-9, "ten with the health, and half of sixty back")
	check_eq(run.passive_level(&"tough"), 1)
	check_eq(_kinds(run).count(&"chosen"), 5)


func test_what_is_full_is_not_offered_again() -> void:
	var content := Small.quiet()
	var run := _run(content)
	run._weapons = {&"dart": 2, &"ring": 1, &"boom": 1}
	run._passives = {&"tough": 2, &"quick": 5, &"reach": 5}
	run.gems.append({"at": Vector2.ZERO, "xp": 2})
	run.step()
	check_eq(run.offers.size(), 1, "only the one thing left")
	check_eq(run.offers[0]["id"], &"patch")
	check_eq(run.offers[0]["level"], 1)


func test_blades_circle_the_player_and_cut_what_they_touch() -> void:
	var run := _run(Small.quiet())
	run.content.weapon(&"dart")["levels"][0]["damage"] = 0.0
	check(run.blade_positions().is_empty(), "none without the weapon")
	run._weapons[&"ring"] = 1
	var blades := run.blade_positions()
	check_eq(blades.size(), 2)
	check_near(blades[0].distance_to(run.position), 2.0, 0.001)
	check_near(blades[0].distance_to(blades[1]), 4.0, 0.001, "opposite each other")
	var enemy := _enemy(run, &"ox", Vector2(2.0, 0.0))
	enemy["at"] = run.blade_positions()[0]
	_steps(run, 3.0 / TPS)
	check_near(enemy["health"], 96.0, 1e-9, "cut once, not every tick")
	_steps(run, 2.2)
	check(enemy["health"] < 96.0, "and again when a blade comes round")


func test_a_pulse_hurts_everything_close_and_nothing_far() -> void:
	var run := _run(Small.quiet())
	run.content.weapon(&"dart")["levels"][0]["damage"] = 0.0
	run._weapons[&"boom"] = 1
	var near := _enemy(run, &"ox", Vector2(2.0, 0.0))
	var also := _enemy(run, &"ox", Vector2(0.0, -3.5))
	var far := _enemy(run, &"ox", Vector2(7.0, 0.0))
	run.step()
	check_near(near["health"], 93.0)
	check_near(also["health"], 93.0, 1e-9, "its own size counts towards the reach")
	check_near(far["health"], 100.0)
	check(_kinds(run).has(&"pulsed"))
	_steps(run, 0.5)
	check_near(near["health"], 93.0, 1e-9, "not again until its cooldown is out")


func test_lasting_the_time_out_wins() -> void:
	var content := Small.quiet()
	content.run_seconds = 2.0
	var run := _run(content)
	_steps(run, 1.9)
	check(not run.is_over())
	_steps(run, 0.2)
	check(run.is_won)
	check_near(run.seconds_left(), 0.0)
	check_eq(_kinds(run).back(), &"won")


func test_the_same_seed_steered_the_same_way_plays_out_the_same() -> void:
	var content: SurvivorDefinitions = SurvivorDefinitions.load_file(Small.DATA_PATH).value()
	var first := SurvivorRun.create(content, 11)
	var second := SurvivorRun.create(content, 11)
	var other := SurvivorRun.create(content, 12)
	for run: SurvivorRun in [first, second, other]:
		SurvivorPilot.new().play(run, TPS * 40)
	check(first.tick > TPS * 20)
	check_eq(first.position, second.position)
	check_eq(first.kills, second.kills)
	check_eq(first.enemies, second.enemies)
	check(first.position != other.position, "and another seed another way")
