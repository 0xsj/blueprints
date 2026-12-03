class_name CrawlRun
extends RefCounted
## One attempt at one floor: the hero, the enemies in their rooms, the
## shots in the air and what lies on the ground. It is stepped a fixed
## number of times a second and takes its chances from its seed alone, so
## the same seed played the same way goes the same. What the hero keeps is
## in the CrawlHero it is given. The contract is
## contracts/behavior/relic-crawl.md.

const TICKS_PER_SECOND := 30
## An enemy wakes when the hero is this near and in plain sight, or in
## its room.
const WAKE := 7.5
const STAIRS_REACH := 1.4
const SHOT_RADIUS := 0.28
## How far a shot flies, and how near one who shoots likes to be, and no
## nearer than.
const _SHOT_REACH := 15.0
const _SHOOT_FROM := 9.0
const _SHOOT_BACK := 4.0
const _DASH_STEP := 0.4
const _DASH_WIDTH := 1.4
## Nothing hurts the hero for this long after a dash begins.
const _SHIELD_SECONDS := 0.4
## A blow turns to face an enemy this much beyond its reach.
const _AIM_BEYOND := 1.2
const _CRIT := 2.0
const _MOST_SHORTENING := 0.6

var content: CrawlDefinitions
var hero: CrawlHero
var layout: CrawlFloor
## The floor as the content describes it, and how dangerous it is.
var described: Dictionary
var danger := 1
var run_seed := 0
var tick := 0
var at := Vector2.ZERO
var facing := Vector2.RIGHT
var life := 0.0
var potions := 0
## Each enemy: id (int), kind (StringName, an enemy of the content), at
## (Vector2), life and full (float), damage (float), room (int), boss
## (bool), state (&"asleep", &"chasing", &"winding" or &"resting"), ticks
## (int, left of that state), whole (int, what a wind-up began at),
## shoots (bool, whether the blow being wound up is a shot) and aim
## (Vector2, where it was aimed).
var enemies: Array[Dictionary] = []
## Each shot in the air: at and step (Vector2), damage (float) and ticks
## (int, left to fly).
var shots: Array[Dictionary] = []
## Each thing on the ground: at (Vector2), gold (int) and item (a thing
## of CrawlItems, or empty).
var drops: Array[Dictionary] = []
## The way down, once the floor's boss is dead.
var stairs := Vector2.ZERO
var stairs_open := false
var is_done := false
var is_dead := false
var kills := 0
var gold_found := 0
var items_found := 0
var events := EventLog.new(300)

var _rng: SeededRng
var _steer := Vector2.ZERO
var _holding := false
var _queued := false
var _swing_wait := 0
var _skill_waits: Array[int] = []
var _skill_wholes: Array[int] = []
var _shield := 0
var _next_id := 1


## An attempt at the floor the hero is on.
static func create(definitions: CrawlDefinitions, the_hero: CrawlHero, seed_value: int) -> CrawlRun:
	var run := CrawlRun.new()
	run.content = definitions
	run.hero = the_hero
	run.run_seed = seed_value
	run._rng = SeededRng.new(seed_value)
	run.described = definitions.floors[the_hero.floor_index]
	run.danger = the_hero.danger()
	run.layout = CrawlFloor.build(run.described["rooms"], run._rng)
	run.at = run.layout.middle(0)
	run.life = the_hero.max_life()
	run.potions = definitions.hero["potions"]
	for skill in definitions.skills:
		run._skill_waits.append(0)
		run._skill_wholes.append(1)
	run._fill()
	return run


func is_over() -> bool:
	return is_done or is_dead


func seconds() -> float:
	return float(tick) / TICKS_PER_SECOND


func boss() -> Dictionary:
	for enemy in enemies:
		if enemy["boss"]:
			return enemy
	return {}


## Says which way the hero is to walk, until told otherwise: any length
## up to 1; longer is shortened.
func steer(direction: Vector2) -> void:
	if not (is_finite(direction.x) and is_finite(direction.y)):
		return
	_steer = direction.limit_length(1.0)


## Strikes once, as soon as the last blow allows.
func attack() -> void:
	_queued = true


## Goes on striking for as long as [param held].
func hold_attack(held: bool) -> void:
	_holding = held


## Uses a skill, by its place in the content's skills. Fails with
## [code]over[/code], [code]no_skill[/code] or [code]cooling[/code].
func use_skill(index: int) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The floor is over.")
	if index < 0 or index >= content.skills.size():
		return Outcome.failure(&"no_skill", "There is no such skill.")
	if _skill_waits[index] > 0:
		return Outcome.failure(&"cooling", "That is not ready yet.")
	var skill := content.skills[index]
	var struck := 0
	if skill["kind"] == &"dash":
		struck = _dash(skill)
	else:
		for enemy in enemies:
			if enemy["at"].distance_to(at) <= float(skill["reach"]) + _radius(enemy):
				struck += _strike(enemy, skill["damage"])
	var shorter := clampf(hero.stat(&"cooldown") / 100.0, 0.0, _MOST_SHORTENING)
	_skill_wholes[index] = maxi(
		int(float(skill["cooldown"]) * (1.0 - shorter) * TICKS_PER_SECOND), 1
	)
	_skill_waits[index] = _skill_wholes[index]
	events.add({"kind": &"skill", "skill": skill["id"], "struck": struck})
	_sweep()
	return Outcome.success(struck)


## How much of a skill's wait is left, from 1 just used to 0 ready.
func skill_wait(index: int) -> float:
	if index < 0 or index >= _skill_waits.size():
		return 0.0
	return float(_skill_waits[index]) / _skill_wholes[index]


## Drinks a potion. Fails with [code]over[/code], [code]no_potion[/code]
## or [code]not_hurt[/code].
func drink() -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The floor is over.")
	if potions <= 0:
		return Outcome.failure(&"no_potion", "There are no potions left.")
	if life >= hero.max_life():
		return Outcome.failure(&"not_hurt", "There is nothing to heal.")
	potions -= 1
	var healed := minf(
		hero.max_life() * float(content.hero["potion_heals"]), hero.max_life() - life
	)
	life += healed
	events.add({"kind": &"drank", "healed": healed})
	return Outcome.success(healed)


## Moves everything on by one tick.
func step() -> void:
	if is_over():
		return
	tick += 1
	life = minf(life, hero.max_life())
	_shield = maxi(_shield - 1, 0)
	for index in _skill_waits.size():
		_skill_waits[index] = maxi(_skill_waits[index] - 1, 0)
	_walk()
	_swing()
	for enemy in enemies:
		_act(enemy)
	_spread()
	_fly()
	_sweep()
	_gather()
	if stairs_open and not is_dead and at.distance_to(stairs) <= STAIRS_REACH:
		is_done = true
		events.add({"kind": &"done", "seconds": seconds()})


## Puts the floor's enemies in its rooms: nothing in the first, a pack in
## each of the others, and the boss with its guard in the last.
func _fill() -> void:
	var last := layout.rooms.size() - 1
	var packs: Array = described["packs"]
	for room in range(1, last):
		if packs.is_empty():
			break
		var pack: Array = packs[_rng.range_int(0, packs.size() - 1)]
		for member: Dictionary in pack:
			for count: int in member["count"]:
				_add(member["enemy"], layout.spot_in(room, _rng), room, false)
	_add(described["boss"], layout.middle(last), last, true)
	for member: Dictionary in described["guard"]:
		for count: int in member["count"]:
			_add(member["enemy"], layout.spot_in(last, _rng), last, false)
	stairs = layout.middle(last)


func _add(kind: StringName, where: Vector2, room: int, is_boss: bool) -> void:
	var made := content.enemy(kind)
	var full: float = float(made["life"]) * (1.0 + content.life_growth * (danger - 1))
	(
		enemies
		. append(
			{
				"id": _next_id,
				"kind": kind,
				"at": where,
				"life": full,
				"full": full,
				"damage": float(made["damage"]) * (1.0 + content.damage_growth * (danger - 1)),
				"room": room,
				"boss": is_boss,
				"state": &"asleep",
				"ticks": 0,
				"whole": 1,
				"shoots": false,
				"aim": where,
			}
		)
	)
	_next_id += 1


func _radius(enemy: Dictionary) -> float:
	return content.enemy(enemy["kind"])["radius"]


func _walk() -> void:
	if _steer == Vector2.ZERO:
		return
	var speed: float = float(content.hero["speed"]) * (1.0 + hero.stat(&"speed") / 100.0)
	at = layout.slide(at, _steer * speed / TICKS_PER_SECOND, content.hero["radius"])
	facing = _steer.normalized()


## A blow, when one is wanted and the last allows: it turns to the
## nearest enemy that is near enough, and lands on every enemy within its
## reach and its arc.
func _swing() -> void:
	if _swing_wait > 0:
		_swing_wait -= 1
		return
	if not (_holding or _queued):
		return
	_queued = false
	var reach: float = content.hero["reach"]
	var nearest := {}
	var least := INF
	for enemy in enemies:
		var away: float = enemy["at"].distance_to(at) - _radius(enemy)
		if away < least and away <= reach + _AIM_BEYOND:
			least = away
			nearest = enemy
	if not nearest.is_empty() and nearest["at"] != at:
		facing = (nearest["at"] - at).normalized()
	var half := deg_to_rad(float(content.hero["arc"])) / 2.0
	var struck := 0
	for enemy in enemies:
		var to: Vector2 = enemy["at"] - at
		if to.length() > reach + _radius(enemy):
			continue
		if to != Vector2.ZERO and absf(facing.angle_to(to)) > half:
			continue
		struck += _strike(enemy, 1.0)
	var haste := maxf(hero.stat(&"haste"), 0.0) / 100.0
	var wait := float(content.hero["attack_seconds"]) / (1.0 + haste)
	_swing_wait = maxi(int(round(wait * TICKS_PER_SECOND)), 1)
	events.add({"kind": &"swing", "struck": struck})


## Hurts an enemy with the hero's damage times [param times]. Returns 1
## when it landed on one still alive, for counting.
func _strike(enemy: Dictionary, times: float) -> int:
	if enemy["life"] <= 0.0:
		return 0
	var crit := _rng.chance(clampf(hero.stat(&"crit") / 100.0, 0.0, 1.0))
	var damage: float = hero.stat(&"damage") * times * (_CRIT if crit else 1.0)
	enemy["life"] -= damage
	if enemy["state"] == &"asleep":
		_wake(enemy)
	var leech := hero.stat(&"leech")
	if leech > 0.0:
		life = minf(life + leech, hero.max_life())
	events.add(
		{"kind": &"hit", "enemy": enemy["id"], "at": enemy["at"], "damage": damage, "crit": crit}
	)
	if enemy["life"] <= 0.0:
		_fell(enemy)
	return 1


func _fell(enemy: Dictionary) -> void:
	var made := content.enemy(enemy["kind"])
	kills += 1
	hero.kills += 1
	events.add({"kind": &"killed", "enemy": enemy["id"], "what": enemy["kind"], "at": enemy["at"]})
	var gold := _rng.range_int(made["gold_low"], made["gold_high"])
	if gold > 0:
		gold = int(round(gold * (1.0 + content.xp_growth * (danger - 1))))
		drops.append({"at": _ground(enemy["at"]), "gold": gold, "item": {}})
	if enemy["boss"]:
		var least: StringName = content.rarities[mini(1, content.rarities.size() - 1)]["id"]
		for count in content.boss_drops:
			_leave(enemy["at"], CrawlItems.roll(content, _rng, danger, &"", least))
		stairs_open = true
		events.add({"kind": &"boss_down", "at": enemy["at"]})
	elif _rng.chance(content.drop_chance):
		_leave(enemy["at"], CrawlItems.roll(content, _rng, danger))
	var xp := int(round(float(made["xp"]) * (1.0 + content.xp_growth * (danger - 1))))
	var gained := hero.gain_xp(xp)
	if gained > 0:
		life = hero.max_life()
		events.add({"kind": &"level_up", "level": hero.level})


## Leaves a thing on the ground near a place, where it can be reached.
func _leave(near: Vector2, item: Dictionary) -> void:
	var around := Vector2.from_angle(_rng.next_float() * TAU) * (0.8 + _rng.next_float() * 0.6)
	var where := _ground(near + around)
	drops.append({"at": where, "gold": 0, "item": item})
	events.add({"kind": &"dropped", "at": where, "rarity": item["rarity"]})


## The nearest place to a point that the hero can stand on, so that what
## lies there can be walked over.
func _ground(point: Vector2) -> Vector2:
	return layout.nearest_open(point, float(content.hero["radius"]) + 0.05)


## Rushes the hero along the way they face, as far as the floor allows,
## hurting what is passed. Returns how many were hurt.
func _dash(skill: Dictionary) -> int:
	var struck := 0
	var touched := {}
	var steps := int(float(skill["distance"]) / _DASH_STEP)
	for index in steps:
		var next := at + facing * _DASH_STEP
		if not layout.is_open(next, content.hero["radius"]):
			break
		at = next
		for enemy in enemies:
			if touched.has(enemy["id"]):
				continue
			if enemy["at"].distance_to(at) <= _DASH_WIDTH + _radius(enemy):
				touched[enemy["id"]] = true
				struck += _strike(enemy, skill["damage"])
	_shield = int(_SHIELD_SECONDS * TICKS_PER_SECOND)
	return struck


func _wake(enemy: Dictionary) -> void:
	enemy["state"] = &"chasing"
	events.add({"kind": &"woke", "enemy": enemy["id"], "boss": enemy["boss"]})


## What one enemy does this tick.
func _act(enemy: Dictionary) -> void:
	if enemy["life"] <= 0.0 or is_dead:
		return
	var made := content.enemy(enemy["kind"])
	var away: float = enemy["at"].distance_to(at)
	match enemy["state"]:
		&"asleep":
			var seen := away <= WAKE and layout.is_clear(enemy["at"], at)
			if seen or layout.rooms[enemy["room"]].has_point(at):
				_wake(enemy)
		&"chasing":
			_chase(enemy, made, away)
		&"winding":
			enemy["ticks"] -= 1
			if enemy["ticks"] <= 0:
				_land(enemy, made)
				enemy["state"] = &"resting"
				enemy["ticks"] = int(float(made["rest"]) * TICKS_PER_SECOND)
		&"resting":
			enemy["ticks"] -= 1
			if made["kind"] == &"ranged":
				_keep_away(enemy, made, away)
			if enemy["ticks"] <= 0:
				enemy["state"] = &"chasing"


func _chase(enemy: Dictionary, made: Dictionary, away: float) -> void:
	var clear := layout.is_clear(enemy["at"], at)
	var reach: float = made["reach"]
	if made["kind"] == &"ranged":
		if clear and away <= _SHOOT_FROM:
			_wind_up(enemy, made, true)
		else:
			_move(enemy, made, layout.toward(enemy["at"], at, made["radius"]))
		return
	if away <= reach + float(content.hero["radius"]) * 0.5:
		_wind_up(enemy, made, false)
	elif int(made["volley"]) > 0 and clear and away > reach * 1.8 and away <= _SHOT_REACH:
		_wind_up(enemy, made, true)
	else:
		_move(enemy, made, layout.toward(enemy["at"], at, made["radius"]))


func _wind_up(enemy: Dictionary, made: Dictionary, shoots: bool) -> void:
	enemy["state"] = &"winding"
	enemy["whole"] = maxi(int(float(made["windup"]) * TICKS_PER_SECOND), 1)
	enemy["ticks"] = enemy["whole"]
	enemy["shoots"] = shoots
	enemy["aim"] = at
	events.add({"kind": &"windup", "enemy": enemy["id"], "shoots": shoots})


## The blow an enemy wound up lands, or its shots leave.
func _land(enemy: Dictionary, made: Dictionary) -> void:
	if not enemy["shoots"]:
		var near: float = float(made["reach"]) + float(content.hero["radius"]) + 0.3
		if enemy["at"].distance_to(at) <= near:
			_hurt(enemy["damage"])
		return
	var way: Vector2 = enemy["aim"] - enemy["at"]
	way = way.normalized() if way != Vector2.ZERO else Vector2.RIGHT
	var count := maxi(int(made["volley"]), 1)
	var speed: float = float(made["shot_speed"]) / TICKS_PER_SECOND
	for index in count:
		var turned := way.rotated((index - (count - 1) / 2.0) * 0.26)
		(
			shots
			. append(
				{
					"at": enemy["at"] + turned * (float(made["radius"]) + SHOT_RADIUS),
					"step": turned * speed,
					"damage": enemy["damage"],
					"ticks": int(_SHOT_REACH / maxf(speed, 0.01)),
				}
			)
		)
	events.add({"kind": &"shot", "enemy": enemy["id"], "count": count})


func _keep_away(enemy: Dictionary, made: Dictionary, away: float) -> void:
	if away < _SHOOT_BACK and enemy["at"] != at:
		_move(enemy, made, enemy["at"] + (enemy["at"] - at).normalized() * 2.0)


func _move(enemy: Dictionary, made: Dictionary, to: Vector2) -> void:
	var way: Vector2 = to - enemy["at"]
	if way == Vector2.ZERO:
		return
	var step := way.limit_length(float(made["speed"]) / TICKS_PER_SECOND)
	enemy["at"] = layout.slide(enemy["at"], step, made["radius"])


## Keeps enemies that are awake from standing in one another.
func _spread() -> void:
	for index in enemies.size():
		var one := enemies[index]
		if one["state"] == &"asleep" or one["state"] == &"winding":
			continue
		for other_index in range(index + 1, enemies.size()):
			var other := enemies[other_index]
			if other["state"] == &"asleep":
				continue
			var apart: Vector2 = one["at"] - other["at"]
			var room := _radius(one) + _radius(other)
			if apart.length_squared() >= room * room:
				continue
			var push := apart.normalized() if apart != Vector2.ZERO else Vector2.RIGHT
			var by := (room - apart.length()) * 0.5
			one["at"] = layout.slide(one["at"], push * by, _radius(one))
			if other["state"] != &"winding":
				other["at"] = layout.slide(other["at"], -push * by, _radius(other))


func _fly() -> void:
	var kept: Array[Dictionary] = []
	var near: float = SHOT_RADIUS + float(content.hero["radius"])
	for shot in shots:
		shot["at"] += shot["step"]
		shot["ticks"] -= 1
		if shot["ticks"] <= 0 or not layout.is_open(shot["at"]):
			continue
		if not is_dead and shot["at"].distance_to(at) <= near:
			_hurt(shot["damage"])
			continue
		kept.append(shot)
	shots = kept


func _hurt(damage: float) -> void:
	if _shield > 0 or is_dead:
		return
	var taken := damage * hero.armour_share()
	life -= taken
	events.add({"kind": &"hurt", "damage": taken})
	if life <= 0.0:
		life = 0.0
		is_dead = true
		hero.deaths += 1
		events.add({"kind": &"died", "seconds": seconds()})


func _sweep() -> void:
	enemies = enemies.filter(func(enemy: Dictionary) -> bool: return enemy["life"] > 0.0)


## Picks up what the hero is standing near: gold always, a thing when
## the bag has room.
func _gather() -> void:
	if is_dead:
		return
	var kept: Array[Dictionary] = []
	for drop in drops:
		if drop["at"].distance_to(at) > float(content.hero["pickup"]):
			drop.erase("told")
			kept.append(drop)
			continue
		if int(drop["gold"]) > 0:
			hero.gold += drop["gold"]
			gold_found += drop["gold"]
			events.add({"kind": &"gold", "gold": drop["gold"]})
			continue
		if hero.take(drop["item"]):
			items_found += 1
			events.add({"kind": &"found", "item": drop["item"]})
			continue
		if not drop.has("told"):
			drop["told"] = true
			events.add({"kind": &"bag_full"})
		kept.append(drop)
	drops = kept
