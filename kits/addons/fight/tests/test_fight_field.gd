extends TestCase

const TPS := FightField.TICKS_PER_SECOND


## Open ground with a wall at x = 10.
class Ground:
	extends RefCounted

	func is_open(point: Vector2, radius: float = 0.0) -> bool:
		return point.x < 10.0 - radius

	func slide(from: Vector2, step: Vector2, radius: float) -> Vector2:
		if is_open(from + step, radius):
			return from + step
		var along := from + Vector2(0.0, step.y)
		return along if is_open(along, radius) else from

	func is_clear(_from: Vector2, _to: Vector2) -> bool:
		return true

	func toward(_from: Vector2, to: Vector2, _radius: float = 0.0) -> Vector2:
		return to


## Someone with ten damage, a hundred life and whatever else is set.
class Fighter:
	extends RefCounted
	var stats := {&"damage": 10.0, &"life": 100.0}

	func stat(id: StringName) -> float:
		return stats.get(id, 0.0)

	func max_life() -> float:
		return stats[&"life"]

	func armour_share() -> float:
		return 100.0 / (100.0 + stat(&"armour"))


var _fighter: Fighter
var _fallen: Array = []
var _deaths := 0


func _field() -> FightField:
	_fighter = Fighter.new()
	_fallen.clear()
	_deaths = 0
	var hero := {
		"speed": 6.0,
		"radius": 0.5,
		"reach": 2.0,
		"arc": 120.0,
		"attack_seconds": 0.5,
		"potion_heals": 0.5,
	}
	var skills: Array[Dictionary] = [
		{"id": &"whirl", "kind": &"around", "damage": 2.0, "reach": 3.0, "cooldown": 4.0},
		{"id": &"dash", "kind": &"dash", "damage": 1.0, "distance": 4.0, "cooldown": 2.0},
	]
	var kinds := {
		&"dummy": _kind(&"melee", 0.0, 0.0),
		&"striker": _kind(&"melee", 10.0, 3.0),
		&"shooter": _kind(&"ranged", 8.0, 2.0),
		&"chief": _kind(&"melee", 20.0, 2.0, 3),
	}
	var made := FightField.create(
		hero, skills, kinds, _fighter, Ground.new(), SeededRng.new(3), EventLog.new(200)
	)
	made.potions = 2
	made.fell = func(enemy: Dictionary) -> void: _fallen.append(enemy["kind"])
	made.died = func() -> void: _deaths += 1
	return made


func _kind(kind: StringName, damage: float, speed: float, volley: int = 0) -> Dictionary:
	return {
		"kind": kind,
		"life": 30.0,
		"damage": damage,
		"speed": speed,
		"radius": 0.5,
		"reach": 9.0 if kind == &"ranged" else 1.5,
		"windup": 0.5,
		"rest": 1.0,
		"volley": volley,
	}


func _awake(field: FightField, kind: StringName, where: Vector2) -> Dictionary:
	var enemy := field.add_enemy(kind, where)
	enemy["state"] = &"chasing"
	return enemy


func _step(field: FightField, count: int = 1) -> void:
	for index in count:
		field.step_hero()
		field.step_enemies()


func _kinds(field: FightField) -> Array:
	return field.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_the_hero_walks_where_steered_and_the_ground_stops_them() -> void:
	var field := _field()
	check_near(field.life, 100.0)
	field.steer(Vector2(1, 0))
	_step(field, TPS)
	check_near(field.at.x, 6.0, 0.01)
	check_eq(field.facing, Vector2(1, 0))
	_step(field, TPS * 2)
	check(field.at.x < 9.51 and field.at.x > 9.2, "stopped at the wall: %s" % field.at)
	field.steer(Vector2(NAN, 0))
	field.steer(Vector2(0, 9))
	field.step_hero()
	check_near(field.at.y, 0.2, 1e-6, "nonsense is ignored and a push is never more than full")
	field.halt()
	var stood := field.at
	_step(field, 5)
	check_eq(field.at, stood)


func test_a_blow_turns_to_the_nearest_and_lands_within_reach_and_arc() -> void:
	var field := _field()
	var front := _awake(field, &"dummy", Vector2(1.5, 0))
	var behind := _awake(field, &"dummy", Vector2(-1.6, 0))
	var far := _awake(field, &"dummy", Vector2(3.0, 0.2))
	field.attack()
	field.step_hero()
	check_near(front["life"], 20.0)
	check_near(behind["life"], 30.0)
	check_near(far["life"], 30.0)
	check_eq(field.facing, Vector2(1, 0))
	_step(field, TPS)
	check_near(front["life"], 20.0, 1e-6, "one press is one blow")
	field.hold_attack(true)
	_step(field, TPS + 1)
	check(front["life"] <= 0.0 and field.enemies.size() == 2, "held, and the dead are cleared")
	check_eq(_fallen, [&"dummy"], "and the game is told")
	check(_kinds(field).has(&"swing") and _kinds(field).has(&"hit"))


func test_what_is_worn_changes_the_fight() -> void:
	var field := _field()
	_fighter.stats.merge({&"crit": 100.0, &"haste": 100.0, &"leech": 3.0, &"armour": 100.0})
	var enemy := _awake(field, &"chief", Vector2(1.5, 0))
	enemy["life"] = 100.0
	enemy["state"] = &"resting"
	enemy["ticks"] = 9999
	field.life = 50.0
	field.hold_attack(true)
	field.step_hero()
	check_near(enemy["life"], 80.0, 1e-6, "a crit is twice the damage")
	check_near(field.life, 53.0, 1e-6, "and a blow that lands gives life")
	_step(field, TPS)
	check_near(enemy["life"], 20.0, 1e-6, "with haste, twice as often")
	field.hurt(40.0)
	check_near(field.life, 42.0, 1e-6, "a hundred armour halves a blow, after leech gave nine more")


func test_skills_strike_and_then_wait() -> void:
	var field := _field()
	var one := _awake(field, &"dummy", Vector2(2.5, 0))
	var two := _awake(field, &"dummy", Vector2(-2.0, 2.0))
	check_eq(field.use_skill(0).value(), 2)
	check_near(one["life"], 10.0)
	check_near(two["life"], 10.0)
	check_eq(field.use_skill(0).code(), &"cooling")
	check_eq(field.use_skill(7).code(), &"no_skill")
	check_near(field.skill_wait(0), 1.0)
	_step(field, TPS * 2)
	check_near(field.skill_wait(0), 0.5, 0.01)
	_step(field, TPS * 2)
	check(field.use_skill(0).is_ok())
	check(field.enemies.is_empty())
	_fighter.stats[&"cooldown"] = 500.0
	_step(field, TPS * 4)
	field.use_skill(0)
	_step(field, int(TPS * 1.5))
	check(field.skill_wait(0) > 0.0, "never less than two fifths of the wait")


func test_a_dash_rushes_through_and_shrugs_off_a_blow() -> void:
	var field := _field()
	var passed := _awake(field, &"dummy", Vector2(2.0, 0.5))
	check_eq(field.use_skill(1).value(), 1)
	check_near(field.at.x, 4.0, 0.01)
	check_near(passed["life"], 20.0)
	field.hurt(50.0)
	check_near(field.life, 100.0, 1e-6, "nothing hurts just after")
	_step(field, TPS)
	field.hurt(50.0)
	check_near(field.life, 50.0)
	_step(field, TPS)
	field.use_skill(1)
	check(field.at.x < 9.51, "the ground ends a dash")


func test_a_potion_heals_and_runs_out() -> void:
	var field := _field()
	check_eq(field.drink().code(), &"not_hurt")
	field.life = 20.0
	check_near(field.drink().value(), 50.0)
	check_near(field.drink().value(), 30.0, 1e-6, "never past full")
	field.life = 10.0
	check_eq(field.drink().code(), &"no_potion")


func test_an_enemy_wakes_winds_up_and_lands_or_misses() -> void:
	var field := _field()
	var enemy := field.add_enemy(&"striker", Vector2(12, 0))
	enemy["at"] = Vector2(4, 0)
	check_eq(enemy["state"], &"asleep")
	_step(field)
	check_eq(enemy["state"], &"chasing", "within nine metres it wakes")
	_step(field)
	check(field.in_fight(4.0))
	_step(field, TPS)
	check_eq(enemy["state"], &"winding")
	check_near(field.life, 100.0, 1e-6, "the blow is shown before it lands")
	_step(field, 15)
	check_near(field.life, 90.0)
	check_eq(enemy["state"], &"resting")
	_step(field, TPS)
	check_eq(enemy["state"], &"winding")
	field.at += Vector2(-4, 0)
	_step(field, 15)
	check_near(field.life, 90.0, 1e-6, "stepped away from, it misses")
	check(
		_kinds(field).has(&"woke") and _kinds(field).has(&"windup") and _kinds(field).has(&"hurt")
	)


func test_waking_can_be_the_games_to_decide() -> void:
	var field := _field()
	var enemy := field.add_enemy(&"striker", Vector2(4, 0))
	field.wakes = func(_enemy: Dictionary, _away: float) -> bool: return false
	_step(field, 10)
	check_eq(enemy["state"], &"asleep")
	check(not field.in_fight(4.0))
	field.strike(enemy, 0.1)
	check_eq(enemy["state"], &"chasing", "a blow wakes anything")


func test_one_that_shoots_keeps_its_distance_and_its_shot_can_be_sidestepped() -> void:
	var field := _field()
	var enemy := _awake(field, &"shooter", Vector2(5, 0))
	_step(field)
	check(enemy["state"] == &"winding" and enemy["shoots"])
	_step(field, 15)
	check_eq(field.shots.size(), 1)
	_step(field, TPS)
	check_near(field.life, 92.0)
	for tick in TPS * 3:
		_step(field)
		if not field.shots.is_empty():
			break
	field.at += Vector2(0, 3)
	_step(field, 25)
	check_near(field.life, 92.0, 1e-6, "aimed where the hero stood")
	field.enemies.clear()
	field.shots.clear()
	field.shots.append({"at": Vector2(9, 5), "step": Vector2(0.3, 0), "damage": 5.0, "ticks": 99})
	_step(field, 10)
	check(field.shots.is_empty(), "a shot ends where the ground does")
	var near := _awake(field, &"shooter", field.at + Vector2(-2.0, 0))
	near["state"] = &"resting"
	near["ticks"] = TPS
	var from: float = near["at"].x
	_step(field, 10)
	check(near["at"].x < from - 0.4, "too near, it gives ground")


func test_a_volley_is_shot_from_out_of_reach() -> void:
	var field := _field()
	var enemy := _awake(field, &"chief", Vector2(4.5, 0))
	_step(field)
	check(enemy["state"] == &"winding" and enemy["shoots"])
	_step(field, 15)
	check_eq(field.shots.size(), 3)


func test_one_led_too_far_goes_home_whole_and_sleeps() -> void:
	var field := _field()
	var enemy := _awake(field, &"striker", Vector2(3, 0))
	enemy["life"] = 4.0
	field.strays = func(one: Dictionary) -> bool:
		return (one["at"] as Vector2).distance_to(one["home"]) > 6.0
	field.wakes = func(_one: Dictionary, _away: float) -> bool: return false
	field.steer(Vector2(-1, 0))
	_step(field, TPS * 14)
	check_eq(enemy["state"], &"asleep")
	check_near(enemy["life"], 30.0)
	check(enemy["at"].distance_to(Vector2(3, 0)) < 0.6, "back where it began")
	check(not field.in_fight(4.0))
	field.settle()
	check(not field.in_fight(1000.0))


func test_the_hero_dies_once_and_enemies_keep_out_of_one_another() -> void:
	var field := _field()
	var one := _awake(field, &"dummy", Vector2(3, 0))
	var two := _awake(field, &"dummy", Vector2(3.1, 0))
	_step(field, 20)
	check(one["at"].distance_to(two["at"]) > 0.9, "two that stood in one another are apart")
	field.hurt(500.0)
	field.hurt(500.0)
	check(field.is_dead)
	check_near(field.life, 0.0)
	check_eq(_deaths, 1)
	var extra := field.add_enemy(&"dummy", Vector2(5, 5), 2.0, 3.0, true, {"room": 4})
	check_near(extra["full"], 60.0)
	check_eq([extra["boss"], extra["room"]], [true, 4])
	check(extra["id"] != one["id"])
