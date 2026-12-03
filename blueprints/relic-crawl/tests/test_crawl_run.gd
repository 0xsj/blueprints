extends TestCase

const Small := preload("res://tests/test_crawl_definitions.gd")
const DATA_PATH := "res://data/crawl.json"
const TPS := CrawlRun.TICKS_PER_SECOND

var _hero: CrawlHero


## A floor of the small dungeon with nobody on it, the hero in the middle
## of its first room: ten damage a blow every half second, reach 2.
func _empty(floor_index: int = 0) -> CrawlRun:
	_hero = CrawlHero.create(Small.content())
	_hero.floor_index = floor_index
	var run := CrawlRun.create(_hero.content, _hero, 7)
	run.enemies.clear()
	return run


## Puts an enemy this far from the hero, awake unless said.
func _put(run: CrawlRun, kind: StringName, offset: Vector2, awake: bool = true) -> Dictionary:
	run.call(&"_add", kind, run.at + offset, 0, kind == &"chief")
	var enemy: Dictionary = run.enemies.back()
	if awake:
		enemy["state"] = &"chasing"
	return enemy


func _steps(run: CrawlRun, count: int) -> void:
	for index in count:
		run.step()


func _kinds(run: CrawlRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func _wear(stats: Dictionary, base: StringName = &"ring") -> void:
	var slot: StringName = _hero.content.gear.base(base)["slot"]
	_hero.worn[slot] = {"base": base, "slot": slot, "rarity": &"plain", "level": 1, "stats": stats}


func test_a_floor_begins_with_the_hero_alone_in_the_first_room() -> void:
	_hero = CrawlHero.create(Small.content())
	var run := CrawlRun.create(_hero.content, _hero, 7)
	check_eq(run.at, run.layout.middle(0))
	check_near(run.life, 100.0)
	check_eq(run.potions, 2)
	check_eq(run.layout.rooms.size(), 3)
	check_eq(run.enemies.size(), 4, "a pack of two, and the boss with one guard")
	for enemy in run.enemies:
		check(enemy["room"] > 0, "nobody is in the first room")
		check_eq(enemy["state"], &"asleep")
		check(run.layout.is_open(enemy["at"], 0.5))
	check_eq(run.boss()["kind"], &"chief")
	check_eq(run.boss()["at"], run.layout.middle(2))
	check(not run.stairs_open)
	check(not run.is_over())
	check_eq(run.danger, 1)


func test_the_hero_walks_where_steered_and_stops_at_walls() -> void:
	var run := _empty()
	var from := run.at
	run.steer(Vector2(1, 0))
	_steps(run, TPS)
	check_near(run.at.x - from.x, 6.0, 0.01, "six metres a second")
	check_eq(run.facing, Vector2(1, 0))
	run.steer(Vector2(0, -8))
	run.step()
	check_near(from.y - run.at.y, 0.2, 0.001, "a push is never more than a full one")
	run.steer(Vector2(NAN, 0))
	run.step()
	check_near(from.y - run.at.y, 0.4, 0.001, "nonsense changes nothing")
	run.steer(Vector2(0, -1))
	_steps(run, TPS * 5)
	check(run.layout.is_open(run.at, 0.5), "a wall stops them")
	check_near(run.at.y, run.layout.rooms[0].position.y + 0.5, 0.21)
	run.steer(Vector2.ZERO)
	var stood := run.at
	_steps(run, 10)
	check_eq(run.at, stood)


func test_a_blow_lands_on_what_is_in_front_and_within_reach() -> void:
	var run := _empty()
	var front := _put(run, &"dummy", Vector2(1.5, 0))
	var behind := _put(run, &"dummy", Vector2(-1.6, 0))
	var far := _put(run, &"dummy", Vector2(3.0, 0.2))
	run.attack()
	run.step()
	check_near(front["life"], 20.0, 1e-6, "the nearest is turned to and struck")
	check_near(behind["life"], 30.0, 1e-6, "not the one behind")
	check_near(far["life"], 30.0, 1e-6, "nor one out of reach")
	check_eq(run.facing, Vector2(1, 0))
	check(_kinds(run).has(&"swing") and _kinds(run).has(&"hit"))
	_steps(run, TPS)
	check_near(front["life"], 20.0, 1e-6, "one press is one blow")
	run.hold_attack(true)
	_steps(run, TPS)
	check_near(front["life"], 0.0, 1.0, "held, a blow every half second")
	check_eq(run.enemies.size(), 2, "and the dead are gone")
	_steps(run, 20)
	run.hold_attack(false)
	check(behind["life"] < 30.0, "then the next nearest is turned to")
	check_eq(run.facing, Vector2(-1, 0))


func test_a_kill_gives_xp_gold_and_a_count() -> void:
	var run := _empty()
	var enemy := _put(run, &"dummy", Vector2(1.5, 0))
	var where: Vector2 = enemy["at"]
	run.life = 40.0
	run.hold_attack(true)
	_steps(run, TPS * 2)
	check_eq(run.kills, 1)
	check_eq(_hero.kills, 1)
	check_eq(_hero.level, 2, "ten xp is a level in the small dungeon")
	check_near(run.life, 110.0, 1e-6, "and a level heals")
	check(_kinds(run).has(&"killed") and _kinds(run).has(&"level_up"))
	check_eq(run.drops.size(), 1)
	check_eq(run.drops[0]["gold"], 2)
	check(run.drops[0]["at"].distance_to(where) < 0.2)
	run.hold_attack(false)
	run.steer(Vector2(1, 0))
	_steps(run, 10)
	check_eq(_hero.gold, 2, "walked over, gold is picked up")
	check_eq(run.gold_found, 2)
	check(run.drops.is_empty())


func test_what_is_worn_changes_how_the_hero_fights() -> void:
	var run := _empty()
	_wear({&"crit": 100, &"haste": 100, &"leech": 3})
	var enemy := _put(run, &"chief", Vector2(1.5, 0))
	enemy["state"] = &"resting"
	enemy["ticks"] = 9999
	run.life = 50.0
	run.hold_attack(true)
	run.step()
	check_near(enemy["life"], 80.0, 1e-6, "a crit is twice the damage")
	check_near(run.life, 53.0, 1e-6, "and a blow that lands gives life")
	_steps(run, TPS)
	check_near(enemy["life"], 20.0, 1e-6, "with haste, twice as often: three more in a second")


func test_whirl_strikes_all_around_and_then_waits() -> void:
	var run := _empty()
	var one := _put(run, &"dummy", Vector2(2.5, 0))
	var two := _put(run, &"dummy", Vector2(-2.0, 2.0))
	var far := _put(run, &"dummy", Vector2(4.5, 0))
	check_near(run.skill_wait(0), 0.0)
	check_eq(run.use_skill(0).value(), 2)
	check_near(one["life"], 10.0)
	check_near(two["life"], 10.0)
	check_near(far["life"], 30.0)
	check_near(run.skill_wait(0), 1.0)
	check_eq(run.use_skill(0).code(), &"cooling")
	_steps(run, TPS * 2)
	check_near(run.skill_wait(0), 0.5, 0.01)
	_steps(run, TPS * 2)
	check(run.use_skill(0).is_ok(), "four seconds later it is ready")
	check_eq(run.enemies.size(), 1)
	check_eq(run.use_skill(5).code(), &"no_skill")
	_wear({&"cooldown": 50})
	_steps(run, TPS * 4)
	run.use_skill(0)
	_steps(run, TPS * 2)
	check(run.use_skill(0).is_ok(), "used with half the cooldown, it is ready in half the time")
	_wear({&"cooldown": 500})
	_steps(run, TPS * 2)
	run.use_skill(0)
	_steps(run, int(TPS * 1.5))
	check(run.skill_wait(0) > 0.0, "though never less than two fifths of it")
	_steps(run, 5)
	check_near(run.skill_wait(0), 0.0)


func test_dash_rushes_through_enemies_and_nothing_hurts_meanwhile() -> void:
	var run := _empty()
	var passed := _put(run, &"dummy", Vector2(2.0, 0.5))
	var aside := _put(run, &"dummy", Vector2(2.0, 3.0))
	var from := run.at
	run.steer(Vector2(1, 0))
	run.step()
	run.steer(Vector2.ZERO)
	check_eq(run.use_skill(1).value(), 1)
	check_near(run.at.x - from.x, 4.2, 0.01, "four metres on from where it began")
	check_near(passed["life"], 20.0)
	check_near(aside["life"], 30.0)
	run.call(&"_hurt", 50.0)
	check_near(run.life, 100.0, 1e-6, "a blow just after is shrugged off")
	_steps(run, TPS)
	run.call(&"_hurt", 50.0)
	check_near(run.life, 50.0)
	_steps(run, TPS)
	run.steer(Vector2(1, 0))
	run.step()
	run.use_skill(1)
	check(run.layout.is_open(run.at, 0.5), "a wall ends a dash")


func test_enemies_sleep_until_seen_struck_or_walked_in_on() -> void:
	var run := _empty()
	var near := _put(run, &"striker", Vector2(4.0, 0), false)
	run.step()
	check_eq(near["state"], &"chasing", "in sight and near, it wakes")
	check(_kinds(run).has(&"woke"))
	run = _empty()
	var far := _put(run, &"striker", Vector2(0, 0), false)
	far["at"] = run.layout.middle(1)
	far["room"] = 1
	_steps(run, 5)
	check_eq(far["state"], &"asleep", "a room away it sleeps on")
	run.at = run.layout.rooms[1].position + Vector2(0.6, 0.6)
	run.step()
	check_eq(far["state"], &"chasing", "until its room is walked into")
	run = _empty()
	var struck := _put(run, &"dummy", Vector2(1.5, 0), false)
	struck["room"] = 2
	run.call(&"_strike", struck, 1.0)
	check_eq(struck["state"], &"chasing", "a blow wakes anything")


func test_a_striker_closes_winds_up_and_lands_its_blow() -> void:
	var run := _empty()
	var enemy := _put(run, &"striker", Vector2(4.0, 0))
	_steps(run, TPS)
	check_eq(enemy["state"], &"winding", "three metres a second: there within the second")
	check(_kinds(run).has(&"windup"))
	check_near(run.life, 100.0, 1e-6, "the blow is shown before it lands")
	_steps(run, 15)
	check_near(run.life, 90.0)
	check_eq(enemy["state"], &"resting")
	check(_kinds(run).has(&"hurt"))
	_steps(run, TPS)
	check_eq(enemy["state"], &"winding", "and after a second's rest it winds up again")
	run.at += Vector2(-4, 0)
	_steps(run, 15)
	check_near(run.life, 90.0, 1e-6, "a blow stepped away from misses")


func test_armour_takes_the_edge_off_a_blow() -> void:
	var run := _empty()
	_wear({&"armour": 100}, &"coat")
	run.call(&"_hurt", 40.0)
	check_near(run.life, 80.0)


func test_a_shooter_shoots_from_afar_and_its_shot_can_be_sidestepped() -> void:
	var run := _empty()
	var enemy := _put(run, &"shooter", Vector2(5.0, 0))
	run.step()
	check_eq(enemy["state"], &"winding")
	check(enemy["shoots"])
	_steps(run, 15)
	check_eq(run.shots.size(), 1)
	check(_kinds(run).has(&"shot"))
	_steps(run, TPS)
	check_near(run.life, 92.0, 1e-6, "it flies across and hits")
	check(run.shots.is_empty())
	# The next is aimed where the hero stood when it was wound up.
	for tick in TPS * 3:
		run.step()
		if not run.shots.is_empty():
			break
	run.at += Vector2(0, 3.0)
	_steps(run, 25)
	check_near(run.life, 92.0, 1e-6, "a step aside and it flies by")
	run.shots.clear()
	run.enemies.clear()
	var step := Vector2(0, -0.3)
	run.shots.append({"at": run.at + Vector2(3, 0), "step": step, "damage": 5.0, "ticks": 999})
	_steps(run, TPS * 2)
	check(run.shots.is_empty(), "a shot ends at a wall")
	run.shots.append(
		{"at": run.at + Vector2(3, 0), "step": Vector2.ZERO, "damage": 5.0, "ticks": 3}
	)
	_steps(run, 3)
	check(run.shots.is_empty(), "or when it has flown as far as it can")


func test_a_shooter_backs_away_from_a_hero_too_near() -> void:
	var run := _empty()
	var enemy := _put(run, &"shooter", Vector2(2.0, 0))
	enemy["state"] = &"resting"
	enemy["ticks"] = TPS
	var from: float = enemy["at"].x
	_steps(run, 10)
	check(enemy["at"].x > from + 0.4, "it gives ground while it rests")


func test_a_boss_shoots_a_volley_when_out_of_reach() -> void:
	var run := _empty()
	var enemy := _put(run, &"chief", Vector2(4.5, 0))
	run.step()
	check(enemy["state"] == &"winding" and enemy["shoots"])
	_steps(run, 15)
	check_eq(run.shots.size(), 3)


func test_the_boss_dead_the_way_down_opens() -> void:
	var run := _empty()
	var enemy := _put(run, &"chief", Vector2(1.5, 0))
	enemy["life"] = 5.0
	run.attack()
	run.step()
	check(run.stairs_open)
	check(_kinds(run).has(&"boss_down"))
	var things := run.drops.filter(
		func(drop: Dictionary) -> bool: return not drop["item"].is_empty()
	)
	check_eq(things.size(), 2, "a boss leaves two things")
	for drop: Dictionary in things:
		check_eq(drop["item"]["rarity"], &"fine", "and none of them plain")
		check(run.layout.is_open(drop["at"], 0.5), "where they can be walked over")
	check(not run.is_done)
	run.at = run.stairs + Vector2(1.0, 0)
	run.step()
	check(run.is_done and run.is_over())
	check_eq(_kinds(run).back(), &"done")
	var tick := run.tick
	run.step()
	check_eq(run.tick, tick, "nothing moves once it is over")
	check_eq(run.use_skill(0).code(), &"over")
	check_eq(run.drink().code(), &"over")


func test_things_go_into_the_bag_until_it_is_full() -> void:
	var run := _empty()
	var item := GearItems.roll(_hero.content.gear, SeededRng.new(1), 1)
	for count in 4:
		run.drops.append({"at": run.at, "gold": 0, "item": item})
	run.step()
	check_eq(_hero.bag.size(), 3)
	check_eq(run.items_found, 3)
	check_eq(run.drops.size(), 1, "the fourth stays on the ground")
	check_eq(_kinds(run).count(&"bag_full"), 1)
	_steps(run, 10)
	check_eq(_kinds(run).count(&"bag_full"), 1, "said once while they stand on it")
	_hero.sell(0)
	run.step()
	check_eq(_hero.bag.size(), 3, "room made, it is picked up")
	check(run.drops.is_empty())


func test_a_potion_heals_and_there_are_only_so_many() -> void:
	var run := _empty()
	check_eq(run.drink().code(), &"not_hurt")
	run.life = 20.0
	check_near(run.drink().value(), 50.0)
	check_near(run.life, 70.0)
	check_near(run.drink().value(), 30.0, 1e-6, "never past full")
	check_eq(run.potions, 0)
	run.life = 10.0
	check_eq(run.drink().code(), &"no_potion")
	check(_kinds(run).has(&"drank"))


func test_the_hero_dies_and_the_floor_is_over() -> void:
	var run := _empty()
	_put(run, &"striker", Vector2(1.0, 0))
	run.life = 5.0
	_steps(run, TPS)
	check(run.is_dead and run.is_over())
	check_near(run.life, 0.0)
	check_eq(_hero.deaths, 1)
	check_eq(_kinds(run).back(), &"died")


func test_a_more_dangerous_floor_has_stronger_enemies_worth_more() -> void:
	var run := _empty(1)
	check_eq(run.danger, 3)
	var enemy := _put(run, &"striker", Vector2(1.5, 0))
	check_near(enemy["full"], 60.0, 1e-6, "half as much again for each step of danger")
	check_near(enemy["damage"], 20.0)
	enemy["life"] = 1.0
	enemy["state"] = &"resting"
	enemy["ticks"] = 99
	run.attack()
	run.step()
	check_eq(_hero.level, 2)
	check_eq(_hero.xp, 10, "twenty xp where the first floor gave ten")
	check_eq(run.drops[0]["gold"], 4)


func test_the_pilot_clears_the_first_floor_and_dresses_itself() -> void:
	var content: CrawlDefinitions = CrawlDefinitions.load_file(DATA_PATH).value()
	var hero := CrawlHero.create(content)
	var run := CrawlRun.create(content, hero, 3)
	var pilot := CrawlPilot.new()
	pilot.play(run)
	check(run.is_done, "the first floor is cleared")
	check(run.enemies.size() < 4 and run.kills >= 10)
	check(hero.level >= 2)
	check(hero.gold > 0)
	check(run.seconds() > 15.0 and run.seconds() < 240.0, "in %d seconds" % run.seconds())
	var before := hero.gold
	hero.take(
		{
			"base": &"blade",
			"slot": &"weapon",
			"rarity": &"rare",
			"level": 1,
			"stats": {&"damage": 50}
		}
	)
	hero.take(
		{
			"base": &"blade",
			"slot": &"weapon",
			"rarity": &"plain",
			"level": 1,
			"stats": {&"damage": 1}
		}
	)
	pilot.manage(hero)
	check_eq(hero.worn[&"weapon"]["stats"][&"damage"], 50, "it wears the better")
	check(hero.bag.is_empty() and hero.gold > before, "and sells the rest")
	var same_hero := CrawlHero.create(content)
	var same := CrawlRun.create(content, same_hero, 3)
	CrawlPilot.new().play(same)
	check_eq(
		[same.tick, same.kills, same_hero.gold],
		[run.tick, run.kills, before],
		"the same seed twice"
	)
	var other := CrawlRun.create(content, CrawlHero.create(content), 4)
	check(other.layout.rooms != run.layout.rooms, "another seed is another floor")


func test_every_floor_can_be_cleared_by_a_hero_strong_enough() -> void:
	var content: CrawlDefinitions = CrawlDefinitions.load_file(DATA_PATH).value()
	var pilot := CrawlPilot.new()
	for index in content.floors.size():
		var hero := CrawlHero.create(content)
		hero.floor_index = index
		hero.level = 30
		var run := CrawlRun.create(content, hero, 11 + index)
		pilot.play(run)
		check(
			run.is_done,
			"%s: every room can be reached and the stairs taken" % content.floors[index]["id"]
		)
