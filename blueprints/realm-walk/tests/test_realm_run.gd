extends TestCase

const Small := preload("res://tests/test_realm_definitions.gd")
const DATA_PATH := "res://data/realm.json"
const TPS := RealmRun.TICKS_PER_SECOND

var _hero: RealmHero


## The small island with the hero in its village: ten damage a blow.
func _run() -> RealmRun:
	_hero = RealmHero.create(Small.content())
	return RealmRun.create(_hero.content, _hero, 5)


func _steps(run: RealmRun, count: int) -> void:
	for index in count:
		run.step()


func _kinds(run: RealmRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


## Stands the hero in the dummies' camp with nobody in it, where an enemy
## put beside them is within its leash.
func _to_camp(run: RealmRun) -> void:
	run.at = Vector2(0, 30)
	run._out[0] = true


## Puts an enemy of that camp this far from the hero, awake.
func _put(run: RealmRun, kind: StringName, offset: Vector2) -> Dictionary:
	run.call(&"_add", kind, run.at + offset, run.content.camps[0], false)
	var enemy: Dictionary = run.enemies.back()
	enemy["state"] = &"chasing"
	return enemy


func test_a_hero_begins_in_the_village_with_nothing_about() -> void:
	var run := _run()
	check_eq(run.at, Vector2.ZERO)
	check_near(run.life, 100.0)
	check_eq(_hero.potions, 2)
	check(run.enemies.is_empty(), "no camp is near enough to matter")
	check(_hero.found.has(&"village"), "where they stand is found at once")
	check(not run.in_fight())
	check_eq(run.objective()["npc"], &"elder", "with no quest, the nearest who has one")


func test_a_camp_comes_out_as_the_hero_nears_and_is_put_away_behind_them() -> void:
	var run := _run()
	run.step()
	check_eq(run.enemies.size(), 2, "the dummies thirty metres off are out")
	for enemy in run.enemies:
		check_eq(enemy["state"], &"asleep")
		check(enemy["at"].distance_to(Vector2(0, 30)) <= 5.01)
	run.at = Vector2(-70, 0)
	run.step()
	check(run.enemies.is_empty(), "far behind, and asleep, they are put away")
	run.at = Vector2(40, 20)
	run.step()
	check_eq(run.enemies.size(), 4, "both camps are in reach from here")
	var king := run.enemies.filter(func(enemy: Dictionary) -> bool: return enemy["boss"])
	check_eq(king.size(), 1)
	check_near(king[0]["full"], 400.0, 1e-6, "half as much again for each step of danger")


func test_enemies_wake_near_chase_and_go_home_when_led_too_far() -> void:
	var run := _run()
	run.at = Vector2(60, 33)
	run.step()
	var wolves := run.enemies.filter(
		func(enemy: Dictionary) -> bool: return enemy["kind"] == &"wolf"
	)
	var wolf: Dictionary = wolves[0]
	_steps(run, 6)
	check_eq(wolf["state"], &"chasing", "within twelve metres it wakes")
	check(run.in_fight())
	wolf["life"] = 5.0
	# Led away faster than it can follow.
	run.steer(Vector2(0, -1))
	_steps(run, TPS * 40)
	check_eq(wolf["state"], &"asleep", "it gave up, went home and slept")
	check_near(wolf["life"], wolf["full"], 1e-6, "and is whole again")
	check(wolf["at"].distance_to(wolf["home"]) < 0.6)
	check(not run.in_fight())


func test_a_camp_cleared_stays_empty_for_a_while_and_then_fills_again() -> void:
	var run := _run()
	run.at = Vector2(0, 24)
	run.step()
	for enemy in run.enemies:
		enemy["life"] = 1.0
		enemy["at"] = run.at + Vector2(1.2, 0)
	run.use_skill(0)
	check(run.enemies.is_empty())
	check(_kinds(run).has(&"camp_cleared"))
	check_eq(_hero.kills, 2)
	_steps(run, TPS * 9)
	check(run.enemies.is_empty(), "nothing for ten seconds")
	_steps(run, TPS * 2)
	check_eq(run.enemies.size(), 2, "then they are back")


func test_fighting_is_as_in_the_relic_crawl() -> void:
	var run := _run()
	_to_camp(run)
	var front := _put(run, &"dummy", Vector2(1.5, 0))
	var behind := _put(run, &"dummy", Vector2(-1.6, 0))
	run.attack()
	run.step()
	check_near(front["life"], 20.0)
	check_near(behind["life"], 30.0)
	check_eq(run.use_skill(0).value(), 2)
	check_eq(run.use_skill(0).code(), &"cooling")
	check(run.skill_wait(0) > 0.9)
	run.life = 20.0
	check_near(run.drink().value(), 50.0)
	check_eq(_hero.potions, 1)
	run.life = 100.0
	check_eq(run.drink().code(), &"not_hurt")
	var wolf := _put(run, &"wolf", Vector2(0, 1.2))
	_steps(run, 2)
	check_eq(wolf["state"], &"winding")
	_steps(run, 15)
	check_near(run.life, 90.0, 1e-6, "a blow wound up and landed")
	check(_kinds(run).has(&"hurt"))


func test_a_shot_flies_and_can_be_sidestepped() -> void:
	var run := _run()
	_to_camp(run)
	var archer := _put(run, &"archer", Vector2(6, 0))
	_steps(run, 16)
	check_eq(run.shots.size(), 1)
	run.at += Vector2(0, 3)
	_steps(run, 25)
	check_near(run.life, 100.0, 1e-6, "aimed where the hero stood")
	archer["life"] = 0.0


func test_life_comes_back_out_of_a_fight_and_potions_in_the_village() -> void:
	var run := _run()
	run.life = 40.0
	_steps(run, TPS)
	check_near(run.life, 50.0, 0.5, "a tenth of full life a second on the small island")
	_hero.potions = 0
	run.step()
	check_eq(_hero.potions, 2, "the village is safe, and fills them")
	check(_kinds(run).has(&"restocked"))
	_to_camp(run)
	_put(run, &"dummy", Vector2(3, 0))
	run.life = 40.0
	_steps(run, TPS)
	check_near(run.life, 40.0, 1e-6, "nothing comes back while an enemy is awake")


func test_speaking_gathering_and_killing_carry_a_quest_through() -> void:
	var run := _run()
	check_eq(run.nearby()["id"], &"elder")
	var said: Dictionary = run.interact().value()
	check_eq(said["gave"], &"first")
	check_eq(said["says"], "Bring herbs and fell a dummy.")
	check(_kinds(run).has(&"quest_taken"))
	var goal := run.objective()
	check_eq(goal["text"], "First things")
	check_eq(goal["step"]["target"], &"herb")
	check_eq(goal["step"]["have"], 0)
	check_eq(goal["at"], Vector2(5, 5), "the nearest herb")
	check_eq(run.interact().value()["says"], "Mind how you go.", "asked again, small talk")
	run.at = Vector2(6, 5)
	var near := run.nearby()
	check_eq([near["kind"], near["what"], near["name"]], [&"node", &"herb", "Herb"])
	check_eq(run.interact().value()["what"], &"herb")
	check(not run.is_grown(near["id"]))
	check_eq(_hero.materials[&"herb"], 1)
	check(_kinds(run).has(&"gathered") and _kinds(run).has(&"quest_moved"))
	check_eq(run.objective()["at"], Vector2(8, 5), "on to the one still grown")
	run.interact()
	check_eq(run.objective()["step"]["target"], &"dummy")
	check_eq(run.objective()["at"], Vector2(0, 30), "the camp that has them")
	_to_camp(run)
	check_eq(run.interact().code(), &"nothing_near")
	var dummy := _put(run, &"dummy", Vector2(1.5, 0))
	dummy["life"] = 1.0
	run.attack()
	run.step()
	check(_kinds(run).has(&"quest_ready"))
	goal = run.objective()
	check(goal["step"].is_empty(), "nothing left but to hand it in")
	check_eq(goal["npc"], &"elder")
	run.at = Vector2(1, 0)
	said = run.interact().value()
	check_eq(said["finished"], &"first")
	check_eq(said["says"], "Well done.")
	check_eq(said["item"]["slot"], &"weapon", "the thing promised")
	check_eq(said["item"]["rarity"], &"fine")
	check_eq(_hero.gear.held.size(), 1)
	check(_hero.gold >= 7)
	check_eq(_hero.level, 2, "a hundred xp is a level here")
	check(_kinds(run).has(&"quest_done") and _kinds(run).has(&"level_up"))
	said = run.interact().value()
	check_eq(said["gave"], &"second", "and the next is offered")
	_steps(run, TPS * 21)
	check(run.is_grown(0), "what was gathered grows back")


func test_a_place_is_found_once_and_counts_for_a_quest() -> void:
	var run := _run()
	_hero.journal.take(&"first")
	_hero.journal.active[&"first"] = [2, 1] as Array[int]
	run.interact()
	run.interact()
	check_eq(_hero.journal.tracked(), &"second")
	check_eq(run.objective()["at"], Vector2(40, 0))
	run.at = Vector2(36, 0)
	run.step()
	check(_hero.found.has(&"tower"))
	check_eq(_kinds(run).count(&"discovered"), 2, "the village at the start, and now this")
	check_eq(run.objective()["step"]["target"], &"friend")
	var xp := _hero.xp
	run.step()
	check_eq(_hero.xp, xp, "found once")
	run.at = Vector2(40, 0)
	check_eq(run.nearby()["id"], &"friend")
	check_eq(run.interact().value()["says"], "Quiet up here.")
	check(_kinds(run).has(&"quest_ready"))


func test_a_fallen_hero_wakes_in_the_village_with_everything() -> void:
	var run := _run()
	run.at = Vector2(40, 20)
	run.step()
	_hero.gold = 30
	_hero.potions = 0
	run.call(&"_hurt", 500.0)
	check(run.is_dead)
	check_eq(_hero.deaths, 1)
	var tick := run.tick
	run.step()
	check_eq(run.tick, tick, "nothing moves while they lie there")
	check_eq(run.use_skill(0).code(), &"dead")
	check_eq(run.interact().code(), &"dead")
	run.revive()
	check(not run.is_dead)
	check_eq(run.at, Vector2.ZERO)
	check_near(run.life, 100.0)
	check_eq([_hero.gold, _hero.potions], [30, 2])
	check(run.enemies.is_empty())
	check(_kinds(run).has(&"died") and _kinds(run).has(&"revived"))


func test_a_hero_is_saved_where_they_stand_and_restored() -> void:
	var run := _run()
	run.interact()
	run.at = Vector2(6.5, 5)
	run.interact()
	run.step()
	_hero.gold = 12
	_hero.gain_xp(150)
	_hero.gear.take(
		{"base": &"ring", "slot": &"charm", "rarity": &"plain", "level": 1, "stats": {&"crit": 5}}
	)
	_hero.gear.equip(0)
	var saved: Variant = JSON.parse_string(JSON.stringify(_hero.to_dictionary()))
	var back: RealmHero = RealmHero.restore(_hero.content, saved).value()
	check_eq(back.to_dictionary(), _hero.to_dictionary())
	check_eq(back.at, Vector2(6.5, 5))
	check_eq(back.journal.progress(&"first", 0), 1)
	check_eq(back.materials[&"herb"], 1)
	check(back.found.has(&"village"))
	check_near(back.stat(&"crit"), 5.0)
	var bad: Dictionary = saved.duplicate(true)
	bad["level"] = 99
	bad["at"] = "home"
	bad["active"] = {"first": [1]}
	var refused := RealmHero.restore(_hero.content, bad)
	check_eq(refused.code(), &"save_incompatible")
	var problems := "\n".join(refused.details()["problems"])
	check(
		problems.contains("save: level") and problems.contains("at must be two numbers"), problems
	)
	check(problems.contains("save.active.first"), problems)
	saved["at"] = [500, 500]
	back = RealmHero.restore(_hero.content, saved).value()
	check_eq(back.at, Vector2.ZERO, "saved where there is now sea, they wake at the start")


func test_the_pilot_walks_the_whole_story() -> void:
	var content: RealmDefinitions = RealmDefinitions.load_file(DATA_PATH).value()
	var hero := RealmHero.create(content)
	var run := RealmRun.create(content, hero, 4)
	check(RealmPilot.new().play(run, 1800.0), "every quest done in under half an hour of its time")
	check(hero.journal.all_done())
	check_eq(hero.found.size(), 4, "it went everywhere the story sends it")
	check(hero.level >= 6 and hero.kills >= 30)
	check(not hero.gear.worn.is_empty(), "wearing what it found")
	var again_hero := RealmHero.create(content)
	var again := RealmRun.create(content, again_hero, 4)
	RealmPilot.new().play(again, 1800.0)
	check_eq([again.tick, again_hero.gold, again_hero.kills], [run.tick, hero.gold, hero.kills])
