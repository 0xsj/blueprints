extends TestCase

const NONE := DungeonRun.NONE
const GUARD_AND_STRIKER: Array = ["guard", "striker"]


func _content(
	rules: Dictionary = {}, extra: Dictionary = {}, open_limit: int = 100
) -> DungeonDefinitions:
	var outcome := DungeonDefinitions.from_dictionary(DungeonFixture.data(rules, extra, open_limit))
	check(outcome.is_ok(), "fixture content loads: %s" % [outcome.details()])
	return outcome.value()


func _run(
	party: Array = GUARD_AND_STRIKER,
	level: int = 1,
	content: DungeonDefinitions = null,
	dungeon: StringName = &"keep",
	upgrades: Array = []
) -> DungeonRun:
	var used := content if content != null else _content()
	var outcome := DungeonRun.create(used, dungeon, level, party, 7, upgrades)
	check(outcome.is_ok(), "the run starts: %s" % outcome.message())
	return outcome.value()


func _steps(run: DungeonRun, count: int) -> void:
	for step in count:
		run.step()


func _health(run: DungeonRun, hero_index: int) -> int:
	return run.hero(hero_index)["health"]


func _kinds(run: DungeonRun) -> Array:
	return run.feed().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_new_run() -> void:
	var run := _run()
	check_eq(run.phase, DungeonRun.Phase.PLAYING)
	check_eq(run.hero_count(), 2)
	check_eq(run.hero(0)["health"], 100)
	check_eq(run.hero(0)["role"], "tank")
	check_eq(run.hero(1)["cooldown"], 0, "abilities start ready")
	check_eq(run.pack_count(), 5)
	check_eq(run.enemy_count(), 7)
	check_eq(run.pack(0)["state"], &"waiting")
	check_eq(run.pack(0)["count"], 4)
	check_eq(run.pack(2)["boss"], true)
	check_eq(run.section, 0)
	check_eq(run.section_count(), 2)
	check_eq(run.section_name(1), "Hall")
	check_eq(run.forces, 0)
	check_eq(run.required_forces, 6)
	check_eq(run.time_left(), 100)
	check_eq(run.bosses_left(), 1)
	check(not run.in_combat())
	check_eq(run.focus(), NONE)
	check(run.result().is_empty(), "no result while it is being played")
	check(run.hero(9).is_empty() and run.pack(9).is_empty() and run.enemy(9).is_empty())


func test_a_run_that_cannot_start_is_refused() -> void:
	var content := _content()
	check_eq(DungeonRun.create(content, &"cave", 1, ["guard"], 1).code(), &"unknown_dungeon")
	check_eq(DungeonRun.create(content, &"keep", 0, ["guard"], 1).code(), &"bad_level")
	check_eq(DungeonRun.create(content, &"keep", 6, ["guard"], 1).code(), &"bad_level")
	check_eq(DungeonRun.create(content, &"keep", 1, [], 1).code(), &"bad_party")
	check_eq(DungeonRun.create(content, &"keep", 1, ["guard", "guard"], 1).code(), &"bad_party")
	check_eq(
		DungeonRun.create(content, &"keep", 1, ["guard"], 1, ["gold"]).code(), &"unknown_upgrade"
	)


func test_pulling_brings_a_pack_into_the_fight() -> void:
	var run := _run()
	check_eq(run.pull(0).value(), 2, "both grunts join")
	check(run.in_combat())
	check_eq(run.engaged(), [0, 1] as Array[int])
	check_eq(run.pack(0)["state"], &"fighting")
	check_eq(run.focus(), 0, "the first to join is attacked")
	check_eq(run.pull(0).code(), &"already_fighting")
	check_eq(run.pull(3).code(), &"not_here")
	check_eq(run.pull(9).code(), &"unknown_pack")
	check(run.pull(1).is_ok(), "another pack can be pulled into the same fight")
	check_eq(run.engaged(), [0, 1, 2] as Array[int])


func test_a_tick_of_fighting() -> void:
	var run := _run()
	run.pull(0)
	run.step()
	check_eq(run.enemy(0)["health"], 10, "the focus takes the guard's 10 and the striker's 20")
	check_eq(run.enemy(1)["health"], 35, "the other takes half the guard's blow")
	check_eq(_health(run, 0), 90, "each grunt's 10 is halved by armor")
	check_eq(_health(run, 1), 60, "the tank holds their attention")
	run.step()
	check(not run.enemy(0)["alive"])
	check_eq(run.forces, 2, "a kill adds its count")
	check_eq(run.enemy(1)["health"], 30)
	check_eq(_health(run, 0), 85, "a dead enemy does not strike")
	check_eq(run.focus(), 1, "the party turns to the next enemy")
	run.step()
	check_eq(run.forces, 4)
	check_eq(run.pack(0)["state"], &"cleared")
	check(not run.in_combat())
	check_eq(_health(run, 0), 85)
	check(_kinds(run).has(&"pack_down"))
	check_eq(run.pull(0).code(), &"cleared")
	check_eq(run.tick, 3)


func test_the_focus_can_be_chosen() -> void:
	var run := _run()
	run.pull(0)
	check(run.set_focus(1).is_ok())
	run.step()
	check_eq(run.enemy(1)["health"], 10)
	check_eq(run.enemy(0)["health"], 35)
	check_eq(run.set_focus(4).code(), &"not_fighting")
	check_eq(run.set_focus(99).code(), &"not_fighting")


func test_a_healer_mends_whoever_is_most_hurt() -> void:
	var run := _run(["guard", "cleric"])
	run.pull(0)
	run.step()
	check_eq(_health(run, 0), 90, "nobody was hurt yet when the healer acted")
	run.step()
	check_eq(_health(run, 0), 88, "8 mended, then 10 taken")
	check_eq(_health(run, 1), 60)


func test_without_a_tank_the_first_hero_standing_is_attacked() -> void:
	var run := _run(["striker", "mage"])
	run.pull(0)
	run.step()
	check_eq(_health(run, 0), 40, "no armor: both blows land whole")
	check_eq(_health(run, 1), 50)
	check_eq(run.enemy(0)["health"], 10)
	check_eq(run.enemy(1)["health"], 30, "the mage's whole blow splashes")


func test_the_living_recover_between_fights() -> void:
	var run := _run()
	run.pull(0)
	_steps(run, 3)
	check_eq(_health(run, 0), 85)
	run.step()
	check_eq(_health(run, 0), 95, "a tenth of full health a tick")
	run.step()
	check_eq(_health(run, 0), 100, "and no more than full")


func test_a_cast_winds_up_and_lands() -> void:
	var run := _run(["guard"])
	run.pull(1)
	_steps(run, 2)
	check_eq(run.enemy(2)["casting"], 0)
	run.step()
	check_eq(run.enemy(2)["casting"], 2, "the cast begins after its wait")
	check_eq(run.enemy(2)["cast_name"], "Bolt")
	check_eq(run.enemy(2)["cast_ticks"], 2)
	check(_kinds(run).has(&"cast"))
	run.step()
	check_eq(_health(run, 0), 100)
	run.step()
	check_eq(_health(run, 0), 80, "it lands on the whole party, armor or not")
	check_eq(run.enemy(2)["casting"], 0)
	check(_kinds(run).has(&"cast_lands"))


func test_an_interrupt_stops_a_cast() -> void:
	var run := _run()
	run.pull(1)
	check_eq(run.use_ability(1).code(), &"nothing_to_interrupt")
	check_eq(run.hero(1)["cooldown"], 0, "a refused ability is not spent")
	_steps(run, 3)
	check(run.use_ability(1).is_ok())
	check_eq(run.enemy(2)["casting"], 0)
	check_eq(run.hero(1)["cooldown"], 5)
	check(_kinds(run).has(&"interrupt"))
	_steps(run, 2)
	check_eq(_health(run, 0), 100, "the cast never lands")
	check_eq(run.use_ability(1).code(), &"cooling_down")
	check_eq(run.use_ability(1).details()["ticks"], 3)
	_steps(run, 3)
	check_eq(run.hero(1)["cooldown"], 0, "ready again after its cooldown")


func test_some_casts_cannot_be_stopped() -> void:
	var run := _run()
	run.pull(2)
	_steps(run, 4)
	check(run.enemy(3)["casting"] > 0)
	check(not run.enemy(3)["interruptible"])
	check_eq(run.use_ability(1).code(), &"cannot_interrupt")
	_steps(run, 2)
	check_eq(_health(run, 0), 20, "six blows of 10 and a smash of 40, halved by armor")


func test_a_shield_turns_blows_aside_for_its_ticks() -> void:
	var run := _run(["guard"])
	run.pull(0)
	check(run.use_ability(0).is_ok())
	check_eq(run.hero(0)["shield"], 3)
	_steps(run, 3)
	check_eq(_health(run, 0), 88, "three ticks of two blows of 2")
	check_eq(run.hero(0)["shield"], 0)
	check_eq(run.hero(0)["cooldown"], 7)
	run.step()
	check_eq(_health(run, 0), 83, "then one whole blow from the grunt still standing")


func test_a_burst_multiplies_damage_for_its_ticks() -> void:
	var run := _run(["mage"])
	run.pull(0)
	check(run.use_ability(0).is_ok())
	run.step()
	check_eq(run.enemy(0)["health"], 10)
	check_eq(run.enemy(1)["health"], 10)
	run.step()
	check_eq(run.forces, 4)
	check_eq(run.hero(0)["burst"], 0)


func test_a_heal_restores_the_whole_party() -> void:
	var run := _run(["guard", "cleric"])
	run.pull(2)
	_steps(run, 4)
	check_eq(_health(run, 0), 84, "four blows of 10, three of them mended by 8")
	check(run.use_ability(1).is_ok())
	check_eq(_health(run, 0), 100, "half of full health, and no more than full")
	check_eq(run.hero(1)["cooldown"], 10)
	check_eq(run.use_ability(5).code(), &"unknown_hero")


func test_a_fallen_hero_costs_time_and_stands_up_after_the_fight() -> void:
	var run := _run(["mage", "striker"], 2)
	run.pull(0)
	_steps(run, 3)
	check(run.hero(0)["dead"], "the mage falls on the third tick")
	check_eq(run.deaths, 1)
	check_eq(run.penalty, 5)
	check_eq(run.elapsed(), 8)
	check(_kinds(run).has(&"death"))
	check_eq(run.use_ability(0).code(), &"dead")
	run.step()
	check(not run.in_combat(), "the striker finishes the fight")
	check(not run.hero(0)["dead"])
	check_eq(_health(run, 0), 25, "back up with half its health")
	check_eq(run.elapsed(), 9)
	check_eq(run.time_left(), 91)


func test_a_wipe_resets_the_fight() -> void:
	var run := _run(["mage"])
	run.pull(2)
	_steps(run, 3)
	check_eq(run.deaths, 1)
	check_eq(run.penalty, 12, "the death and the wipe")
	check(not run.in_combat())
	check_eq(run.enemy(3)["health"], 200, "the boss recovers")
	check_eq(run.pack(2)["state"], &"waiting")
	check(not run.hero(0)["dead"])
	check_eq(_health(run, 0), 50, "the party starts again at full health")
	check(_kinds(run).has(&"wipe"))
	check(run.pull(2).is_ok(), "and can try again")


func test_the_way_on_is_barred_until_it_is_safe_to_leave() -> void:
	check_eq(_run().advance().code(), &"boss_alive")
	var run := _run(GUARD_AND_STRIKER, 1, null, &"open")
	var early := run.advance()
	check_eq(early.code(), &"forces_needed", "what is left ahead would not be enough")
	check_eq(early.details()["short"], 3)
	run.pull(0)
	check_eq(run.advance().code(), &"in_combat")
	_steps(run, 3)
	check_eq(run.advance().value(), 1)
	check_eq(run.section, 1)
	check_eq(run.tick, 6, "walking takes its ticks")
	check_eq(_health(run, 0), 100, "and the party recovers on the way")
	check(_kinds(run).has(&"advance"))
	check_eq(run.advance().code(), &"no_further")
	check_eq(run.pull(0).code(), &"not_here", "there is no going back")


func _clear_open(limit: int) -> Dictionary:
	var run := _run(GUARD_AND_STRIKER, 1, _content({}, {}, limit), &"open")
	run.pull(0)
	_steps(run, 3)
	run.advance()
	run.pull(1)
	_steps(run, 2)
	check_eq(run.phase, DungeonRun.Phase.DONE, "enough forces and no boss left")
	check_eq(run.elapsed(), 8)
	return run.result()


func test_finishing_in_time_moves_the_key_up() -> void:
	var result := _clear_open(100)
	check(result["completed"] and result["timed"])
	check_eq(result["chests"], 3)
	check_eq(result["key_change"], 3)
	check_eq(result["valor"], 20, "double for a run in time")
	check_eq(result["forces"], 6)
	check_eq(result["dungeon"], &"open")
	check_eq(_clear_open(14)["chests"], 3, "within six tenths of the limit")
	check_eq(_clear_open(13)["chests"], 2)
	check_eq(_clear_open(10)["chests"], 2, "within eight tenths")
	check_eq(_clear_open(9)["chests"], 1)
	check_eq(_clear_open(8)["chests"], 1, "on the limit is in time")
	var late := _clear_open(7)
	check(late["completed"] and not late["timed"])
	check_eq(late["chests"], 0)
	check_eq(late["key_change"], -1)
	check_eq(late["valor"], 10)


func test_a_finished_run_takes_no_more_actions() -> void:
	var run := _run(GUARD_AND_STRIKER, 1, null, &"open")
	run.pull(0)
	_steps(run, 3)
	run.advance()
	run.pull(1)
	_steps(run, 2)
	var tick := run.tick
	run.step()
	check_eq(run.tick, tick, "time stops")
	check_eq(run.pull(1).code(), &"over")
	check_eq(run.advance().code(), &"over")
	check_eq(run.use_ability(0).code(), &"over")
	check_eq(run.set_focus(0).code(), &"over")
	check_eq(run.give_up().code(), &"over")


func test_giving_up_ends_the_run_without_reward() -> void:
	var run := _run()
	run.pull(0)
	run.step()
	check(run.give_up().is_ok())
	check_eq(run.phase, DungeonRun.Phase.ABANDONED)
	check(not run.in_combat())
	var result := run.result()
	check(not result["completed"] and not result["timed"])
	check_eq(result["key_change"], -1)
	check_eq(result["valor"], 0)


func test_a_higher_key_makes_enemies_tougher() -> void:
	var run := _run(GUARD_AND_STRIKER, 2)
	check_eq(run.level, 2)
	check_eq(run.enemy(0)["max_health"], 60)
	check_eq(run.enemy(0)["damage"], 15)
	check_eq(run.enemy(3)["max_health"], 300)
	check_eq(run.hero(0)["max_health"], 100, "heroes stay as they are")
	check_eq(_run(GUARD_AND_STRIKER, 3).enemy(0)["max_health"], 90, "each level compounds")


func _champions(run: DungeonRun) -> Array[int]:
	var found: Array[int] = []
	for id in run.enemy_count():
		if run.enemy(id)["champion"]:
			found.append(id)
	return found


func test_content_without_a_chance_has_no_champions() -> void:
	for seed_value in 20:
		var run: DungeonRun = (
			DungeonRun.create(_content(), &"keep", 1, GUARD_AND_STRIKER, seed_value).value()
		)
		check_eq(_champions(run), [] as Array[int])


func test_a_champion_is_tougher_and_worth_more() -> void:
	var rules := {
		"champion_chance": 1.0, "champion_health": 2.0, "champion_damage": 1.5, "champion_forces": 3
	}
	var run := _run(GUARD_AND_STRIKER, 1, _content(rules))
	var grunt := run.enemy(0)
	check(grunt["champion"], "with a certain chance every enemy outside a boss pack is one")
	check_eq(grunt["max_health"], 80, "twice a grunt's 40")
	check_eq(grunt["damage"], 15, "half as hard again as a grunt's 10")
	check_eq(grunt["count"], 6, "three times a grunt's 2")
	check_eq(run.pack(0)["count"], 12, "and the pack is worth what its members are")
	var ogre := run.enemy(3)
	check(not ogre["champion"], "a boss is never a champion")
	check_eq(ogre["max_health"], 200)
	check_eq(_run(GUARD_AND_STRIKER, 2, _content(rules)).enemy(0)["max_health"], 120)

	check(run.pull(0).is_ok())
	check_eq(_kinds(run), [&"pull_champion"], "the feed says a champion came")
	run.set_focus(0)
	var before := run.forces
	for tick in 40:
		if not run.enemy(0)["alive"]:
			break
		run.step()
	check(not run.enemy(0)["alive"])
	check_eq(run.forces - before, 6, "killing it adds what it is worth")


func test_the_seed_decides_who_the_champions_are() -> void:
	var content := _content({"champion_chance": 0.5})
	var seen := {}
	for seed_value in 12:
		var run: DungeonRun = (
			DungeonRun.create(content, &"keep", 1, GUARD_AND_STRIKER, seed_value).value()
		)
		var again: DungeonRun = (
			DungeonRun.create(content, &"keep", 1, GUARD_AND_STRIKER, seed_value).value()
		)
		check_eq(_champions(run), _champions(again), "the same seed, the same champions")
		check(not _champions(run).has(3), "never the boss")
		seen[str(_champions(run))] = true
	check(seen.size() > 3, "different seeds give different dungeons: %d" % seen.size())


func test_a_saved_run_keeps_its_champions() -> void:
	var content := _content({"champion_chance": 0.5, "champion_forces": 2})
	var run: DungeonRun = DungeonRun.create(content, &"keep", 1, GUARD_AND_STRIKER, 5).value()
	check(not _champions(run).is_empty(), "this seed has champions")
	run.pull(0)
	_steps(run, 12)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(run.to_dictionary()))
	var restored := DungeonRun.restore(content, saved)
	check(restored.is_ok(), "the save is taken back: %s" % [restored.details()])
	var back: DungeonRun = restored.value()
	check_eq(_champions(back), _champions(run))
	check_eq(back.forces, run.forces)
	check_eq(JSON.stringify(back.to_dictionary()), JSON.stringify(run.to_dictionary()))


func _affix(id: String, level: int, more: Dictionary) -> Dictionary:
	var described := {"id": id, "name": id.capitalize(), "from_level": level}
	described.merge(more)
	return described


func test_an_affix_applies_from_its_level() -> void:
	var changes := [
		{"stat": "enemy_health", "op": "scale", "value": 1.0},
		{"stat": "boss_damage", "op": "scale", "value": 1.0},
	]
	var content := _content({}, {"affixes": [_affix("fortified", 2, {"modifiers": changes})]})
	check(_run(GUARD_AND_STRIKER, 1, content).affixes().is_empty())
	var run := _run(GUARD_AND_STRIKER, 2, content)
	check_eq(run.affixes(), [&"fortified"] as Array[StringName])
	check_eq(run.enemy(0)["max_health"], 120, "doubled on top of the level")
	check_eq(run.enemy(0)["damage"], 15, "its damage is not touched")
	check_eq(run.enemy(3)["max_health"], 300, "the boss's health is not touched")
	check_eq(run.enemy(3)["damage"], 60)
	check_near(run.stat(&"enemy_health"), 2.0, 1e-9)
	check_eq(run.stat(&"luck"), 0.0)


func test_bursting_hurts_the_party_when_an_enemy_dies() -> void:
	var bursting := _affix("bursting", 1, {"kind": "bursting", "value": 0.1})
	var run := _run(GUARD_AND_STRIKER, 1, _content({}, {"affixes": [bursting]}))
	run.pull(0)
	_steps(run, 2)
	check_eq(_health(run, 0), 75, "a tenth of full health, then the other grunt's blow")
	check_eq(_health(run, 1), 54)
	run.step()
	check_eq(_health(run, 0), 65)
	check_eq(_health(run, 1), 48)


func test_bolstering_makes_the_survivors_hit_harder() -> void:
	var bolster := _affix("bolstering", 1, {"kind": "bolster", "value": 0.5})
	var run := _run(GUARD_AND_STRIKER, 1, _content({}, {"affixes": [bolster]}))
	run.pull(0)
	run.step()
	check_eq(run.enemy(1)["damage"], 10)
	run.step()
	check_eq(run.enemy(1)["damage"], 15, "half as much again for each death")
	check_eq(_health(run, 0), 82, "90, less 15 halved and rounded")


func test_upgrades_change_the_party() -> void:
	var upgrades := [
		{
			"id": "might",
			"name": "Might",
			"cost": 10,
			"modifiers": [{"stat": "hero_damage", "op": "scale", "value": 1.0}]
		},
		{
			"id": "hide",
			"name": "Hide",
			"cost": 10,
			"modifiers": [{"stat": "damage_taken", "op": "multiply", "value": 0.4}]
		},
		{
			"id": "heart",
			"name": "Heart",
			"cost": 10,
			"modifiers": [{"stat": "hero_health", "op": "scale", "value": 0.5}]
		},
	]
	var content := _content({}, {"upgrades": upgrades})
	var strong := _run(GUARD_AND_STRIKER, 1, content, &"keep", ["might"])
	strong.pull(0)
	strong.step()
	check(not strong.enemy(0)["alive"], "double damage kills the focus at once")
	check_eq(strong.enemy(1)["health"], 30)
	var tough := _run(GUARD_AND_STRIKER, 1, content, &"keep", ["hide", "heart"])
	check_eq(tough.hero(0)["max_health"], 150)
	tough.pull(0)
	tough.step()
	check_eq(tough.hero(0)["health"], 146, "two blows of 10, halved by armor, then 0.4 of that")
	var twice := DungeonRun.create(content, &"keep", 1, ["guard"], 1, ["might", "might"])
	check_eq(twice.code(), &"unknown_upgrade")


func _fought(content: DungeonDefinitions) -> DungeonRun:
	var run := _run(["guard", "cleric", "striker", "mage"], 2, content)
	run.pull(0)
	run.pull(1)
	run.use_ability(0)
	run.use_ability(3)
	_steps(run, 4)
	return run


func test_a_saved_run_continues_exactly() -> void:
	var content := _content()
	var run := _fought(content)
	check(run.in_combat(), "saved in the middle of a fight")
	var text := JSON.stringify(run.to_dictionary())
	var restored := DungeonRun.restore(content, JSON.parse_string(text))
	check(restored.is_ok(), "the save loads: %s" % [restored.details()])
	var copy: DungeonRun = restored.value()
	check_eq(JSON.stringify(copy.to_dictionary()), text, "nothing is lost")
	check_eq(copy.focus(), run.focus())
	check_eq(copy.hero(0)["cooldown"], run.hero(0)["cooldown"])
	var first := DungeonLeader.finish(run, 1, 400)
	var second := DungeonLeader.finish(copy, 1, 400)
	check_eq(first, second, "both play out alike")
	check_eq(JSON.stringify(copy.to_dictionary()), JSON.stringify(run.to_dictionary()))
	check(first["completed"], "and the run can be finished")


func _check_refused(content: DungeonDefinitions, save: Dictionary, label: String) -> void:
	var outcome := DungeonRun.restore(content, save)
	check_eq(outcome.code(), &"save_incompatible", label)
	check(not outcome.details().get("problems", []).is_empty(), "%s is explained" % label)


func test_restore_refuses_what_does_not_fit() -> void:
	var content := _content()
	var good: Dictionary = JSON.parse_string(JSON.stringify(_fought(content).to_dictionary()))
	check(DungeonRun.restore(content, good).is_ok())
	var changes := {
		"an unknown dungeon": func(save: Dictionary) -> void: save["dungeon"] = "cave",
		"a level out of range": func(save: Dictionary) -> void: save["level"] = 9,
		"a party of twins": func(save: Dictionary) -> void: save["party"] = ["guard", "guard"],
		"an unknown upgrade": func(save: Dictionary) -> void: save["upgrades"] = ["gold"],
		"a missing random stream": func(save: Dictionary) -> void: save.erase("rng"),
		"too much health": func(save: Dictionary) -> void: save["heroes"][0]["health"] = 9999,
		"a dead hero with health": func(save: Dictionary) -> void: save["heroes"][0]["dead"] = true,
		"a missing enemy": func(save: Dictionary) -> void: save["enemies"].pop_back(),
		"forces from nowhere": func(save: Dictionary) -> void: save["forces"] = 50,
		"an unknown enemy fighting": func(save: Dictionary) -> void: save["engaged"] = [99],
		"a fight in another section": func(save: Dictionary) -> void: save["engaged"] = [4],
		"a focus outside the fight": func(save: Dictionary) -> void: save["focus"] = 6,
		"an unknown phase": func(save: Dictionary) -> void: save["phase"] = 7,
		"a finished run still fighting": func(save: Dictionary) -> void: save["phase"] = 1,
	}
	for label: String in changes:
		var save: Dictionary = good.duplicate(true)
		changes[label].call(save)
		_check_refused(content, save, label)


func test_the_same_seed_gives_the_same_run() -> void:
	var content := _content()
	var party := ["guard", "cleric", "striker", "mage"]
	var first: DungeonRun = DungeonRun.create(content, &"keep", 1, party, 42).value()
	var second: DungeonRun = DungeonRun.create(content, &"keep", 1, party, 42).value()
	check_eq(DungeonLeader.finish(first, 2, 400), DungeonLeader.finish(second, 2, 400))
	check_eq(JSON.stringify(first.to_dictionary()), JSON.stringify(second.to_dictionary()))
	check_eq(first.run_seed, 42)


func test_the_feed_keeps_the_most_recent_and_counts_them_all() -> void:
	var run := _run(["mage"])
	for attempt in 20:
		run.pull(2)
		_steps(run, 3)
	check_eq(run.deaths, 20)
	check(run.reported > DungeonRun.MAX_FEED, "twenty lost fights say a lot")
	check_eq(run.feed().size(), DungeonRun.MAX_FEED)
	check_eq(run.feed()[-1]["kind"], &"wipe", "the newest is last")
