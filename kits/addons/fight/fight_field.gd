class_name FightField
extends RefCounted
## A fight seen from above or behind: one hero who walks, strikes what is
## in front, uses skills that then have to wait, and drinks; and enemies
## that sleep until woken, come for the hero, wind up every blow where it
## can be seen, shoot, and keep out of one another. A game owns one of
## these, tells it the ground, the hero's numbers and the kinds of enemy,
## puts enemies in, and steps it; what a kill is worth and what a death
## costs are the game's, through the two hooks. It takes its chances from
## the generator it is handed. The contract is contracts/behavior/fight.md.

const TICKS_PER_SECOND := 30
const SHOT_RADIUS := 0.28
## How far a shot flies, and how near one who shoots likes to be, and no
## nearer than.
const SHOT_REACH := 15.0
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
## An enemy going home walks this much faster than it chases.
const _HOME_PACE := 1.6

## The hero's numbers before anything is worn: speed, radius, reach, arc
## (degrees), attack_seconds and potion_heals. The skills, each with id,
## kind (&"around" or &"dash"), damage, reach or distance, and cooldown.
## The kinds of enemy by id, each with kind (&"ranged" for one that
## shoots), speed, radius, reach, windup, rest, and optionally shot_speed
## and volley.
var hero: Dictionary = {}
var skills: Array[Dictionary] = []
var kinds: Dictionary = {}
## Whoever the hero is, for what they wear: it answers stat(id),
## max_life() and armour_share().
var fighter: Object
## The ground: it answers is_open(point, radius), slide(from, step,
## radius), is_clear(from, to) and toward(from, to, radius).
var ground: Object
var rng: SeededRng
var events: EventLog
var at := Vector2.ZERO
var facing := Vector2.RIGHT
var life := 0.0
var potions := 0
var is_dead := false
## Each enemy: id (int), kind (StringName), at and home (Vector2), life
## and full (float), damage (float), boss (bool), state (&"asleep",
## &"chasing", &"winding", &"resting" or &"going_home"), ticks (int, left
## of that state), whole (int, what a wind-up began at), shoots (bool,
## whether the blow being wound up is a shot), aim (Vector2), and
## whatever else the game put there.
var enemies: Array[Dictionary] = []
## Each shot in the air: at and step (Vector2), damage (float) and ticks
## (int, left to fly).
var shots: Array[Dictionary] = []
## Called with an enemy that has just died, for the game to count it and
## leave what it leaves; and with nothing when the hero has, for the game
## to say so.
var fell: Callable
var died: Callable
## Called with an enemy asleep and how far off the hero is, to say
## whether it wakes; without one, it wakes within [member wake_distance].
var wakes: Callable
var wake_distance := 9.0
## Called with an enemy that is awake, to say whether it has been led too
## far and goes home, whole again; without one, none ever does.
var strays: Callable

var _steer := Vector2.ZERO
var _holding := false
var _queued := false
var _swing_wait := 0
var _skill_waits: Array[int] = []
var _skill_wholes: Array[int] = []
var _shield := 0
var _next_id := 1
## Ticks since an enemy was last awake or the hero last hurt.
var _calm := 1000000


static func create(
	hero_numbers: Dictionary,
	hero_skills: Array[Dictionary],
	enemy_kinds: Dictionary,
	who: Object,
	where: Object,
	generator: SeededRng,
	log: EventLog
) -> FightField:
	var field := FightField.new()
	field.hero = hero_numbers
	field.skills = hero_skills
	field.kinds = enemy_kinds
	field.fighter = who
	field.ground = where
	field.rng = generator
	field.events = log
	field.life = who.max_life()
	for skill in hero_skills:
		field._skill_waits.append(0)
		field._skill_wholes.append(1)
	return field


## Says which way the hero is to walk, until told otherwise: any length
## up to 1; longer is shortened, and nonsense is ignored.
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


## Stops the hero walking and striking, as when they are put somewhere
## else.
func halt() -> void:
	_steer = Vector2.ZERO
	_holding = false
	_queued = false


## Whether any enemy was awake, or the hero hurt, within this long.
func in_fight(calm_seconds: float) -> bool:
	return _calm < int(calm_seconds * TICKS_PER_SECOND)


## Counts the time since the last fight as long past.
func settle() -> void:
	_calm = 1000000


## Uses a skill, by its place in [member skills]. On success the value is
## how many enemies it struck. Fails with [code]no_skill[/code] or
## [code]cooling[/code].
func use_skill(index: int) -> Outcome:
	if index < 0 or index >= skills.size():
		return Outcome.failure(&"no_skill", "There is no such skill.")
	if _skill_waits[index] > 0:
		return Outcome.failure(&"cooling", "That is not ready yet.")
	var skill := skills[index]
	var struck := 0
	if skill["kind"] == &"dash":
		struck = _dash(skill)
	else:
		for enemy in enemies:
			if enemy["at"].distance_to(at) <= float(skill["reach"]) + radius_of(enemy):
				struck += strike(enemy, skill["damage"])
	var shorter := clampf(fighter.stat(&"cooldown") / 100.0, 0.0, _MOST_SHORTENING)
	var wait := float(skill["cooldown"]) * (1.0 - shorter) * TICKS_PER_SECOND
	_skill_wholes[index] = maxi(int(wait), 1)
	_skill_waits[index] = _skill_wholes[index]
	events.add({"kind": &"skill", "skill": skill["id"], "struck": struck})
	sweep()
	return Outcome.success(struck)


## How much of a skill's wait is left, from 1 just used to 0 ready.
func skill_wait(index: int) -> float:
	if index < 0 or index >= _skill_waits.size():
		return 0.0
	return float(_skill_waits[index]) / _skill_wholes[index]


## Drinks a potion. On success the value is the life it gave. Fails with
## [code]no_potion[/code] or [code]not_hurt[/code].
func drink() -> Outcome:
	if potions <= 0:
		return Outcome.failure(&"no_potion", "There are no potions left.")
	if life >= fighter.max_life():
		return Outcome.failure(&"not_hurt", "There is nothing to heal.")
	potions -= 1
	var full: float = fighter.max_life()
	var healed := minf(full * float(hero["potion_heals"]), full - life)
	life += healed
	events.add({"kind": &"drank", "healed": healed})
	return Outcome.success(healed)


## Puts an enemy in, asleep, and returns it. Its life and damage are its
## kind's times what is given; [param more] is added to what it is.
func add_enemy(
	kind: StringName,
	where: Vector2,
	life_times: float = 1.0,
	damage_times: float = 1.0,
	is_boss: bool = false,
	more: Dictionary = {}
) -> Dictionary:
	var made: Dictionary = kinds[kind]
	var full: float = float(made["life"]) * life_times
	var enemy := {
		"id": _next_id,
		"kind": kind,
		"at": where,
		"home": where,
		"life": full,
		"full": full,
		"damage": float(made["damage"]) * damage_times,
		"boss": is_boss,
		"state": &"asleep",
		"ticks": 0,
		"whole": 1,
		"shoots": false,
		"aim": where,
	}
	enemy.merge(more)
	enemies.append(enemy)
	_next_id += 1
	return enemy


func radius_of(enemy: Dictionary) -> float:
	return kinds[enemy["kind"]]["radius"]


## Hurts an enemy with the hero's damage times [param times], twice over
## on a crit. Returns 1 when it landed on one still alive, for counting.
func strike(enemy: Dictionary, times: float) -> int:
	if enemy["life"] <= 0.0:
		return 0
	var crit := rng.chance(clampf(fighter.stat(&"crit") / 100.0, 0.0, 1.0))
	var damage: float = fighter.stat(&"damage") * times * (_CRIT if crit else 1.0)
	enemy["life"] -= damage
	if enemy["state"] == &"asleep" or enemy["state"] == &"going_home":
		wake(enemy)
	var leech: float = fighter.stat(&"leech")
	if leech > 0.0:
		life = minf(life + leech, fighter.max_life())
	events.add(
		{"kind": &"hit", "enemy": enemy["id"], "at": enemy["at"], "damage": damage, "crit": crit}
	)
	if enemy["life"] <= 0.0 and fell.is_valid():
		fell.call(enemy)
	return 1


## Hurts the hero, less for the armour they wear, unless they have just
## dashed. At nothing they are dead.
func hurt(damage: float) -> void:
	if _shield > 0 or is_dead:
		return
	var taken: float = damage * fighter.armour_share()
	life -= taken
	_calm = 0
	events.add({"kind": &"hurt", "damage": taken})
	if life <= 0.0:
		life = 0.0
		is_dead = true
		if died.is_valid():
			died.call()


func wake(enemy: Dictionary) -> void:
	enemy["state"] = &"chasing"
	events.add({"kind": &"woke", "enemy": enemy["id"], "boss": enemy["boss"]})


## The first part of a tick: waits run down, the hero walks, and a blow
## lands if one is wanted and the last allows.
func step_hero() -> void:
	life = minf(life, fighter.max_life())
	_shield = maxi(_shield - 1, 0)
	_calm += 1
	for index in _skill_waits.size():
		_skill_waits[index] = maxi(_skill_waits[index] - 1, 0)
	_walk()
	_swing()


## The second part of a tick: every enemy does what it does, they keep
## out of one another, shots fly, and the dead are cleared away.
func step_enemies() -> void:
	for enemy in enemies:
		_act(enemy)
	_spread()
	_fly()
	sweep()


## Clears away enemies with no life left.
func sweep() -> void:
	enemies = enemies.filter(func(enemy: Dictionary) -> bool: return enemy["life"] > 0.0)


func _walk() -> void:
	if _steer == Vector2.ZERO:
		return
	var speed: float = float(hero["speed"]) * (1.0 + fighter.stat(&"speed") / 100.0)
	at = ground.slide(at, _steer * speed / TICKS_PER_SECOND, hero["radius"])
	facing = _steer.normalized()


## A blow: it turns to the nearest enemy that is near enough, and lands
## on every enemy within its reach and its arc.
func _swing() -> void:
	if _swing_wait > 0:
		_swing_wait -= 1
		return
	if not (_holding or _queued):
		return
	_queued = false
	var reach: float = hero["reach"]
	var nearest := {}
	var least := INF
	for enemy in enemies:
		var away: float = enemy["at"].distance_to(at) - radius_of(enemy)
		if away < least and away <= reach + _AIM_BEYOND:
			least = away
			nearest = enemy
	if not nearest.is_empty() and nearest["at"] != at:
		facing = (nearest["at"] - at).normalized()
	var half := deg_to_rad(float(hero["arc"])) / 2.0
	var struck := 0
	for enemy in enemies:
		var to: Vector2 = enemy["at"] - at
		if to.length() > reach + radius_of(enemy):
			continue
		if to != Vector2.ZERO and absf(facing.angle_to(to)) > half:
			continue
		struck += strike(enemy, 1.0)
	var haste := maxf(fighter.stat(&"haste"), 0.0) / 100.0
	var wait := float(hero["attack_seconds"]) / (1.0 + haste)
	_swing_wait = maxi(int(round(wait * TICKS_PER_SECOND)), 1)
	events.add({"kind": &"swing", "struck": struck})


## Rushes the hero along the way they face, as far as the ground allows,
## hurting what is passed. Returns how many were hurt.
func _dash(skill: Dictionary) -> int:
	var struck := 0
	var touched := {}
	for index in int(float(skill["distance"]) / _DASH_STEP):
		var next := at + facing * _DASH_STEP
		if not ground.is_open(next, hero["radius"]):
			break
		at = next
		for enemy in enemies:
			if touched.has(enemy["id"]):
				continue
			if enemy["at"].distance_to(at) <= _DASH_WIDTH + radius_of(enemy):
				touched[enemy["id"]] = true
				struck += strike(enemy, skill["damage"])
	_shield = int(_SHIELD_SECONDS * TICKS_PER_SECOND)
	return struck


## What one enemy does this tick.
func _act(enemy: Dictionary) -> void:
	if enemy["life"] <= 0.0 or is_dead:
		return
	var made: Dictionary = kinds[enemy["kind"]]
	var away: float = enemy["at"].distance_to(at)
	var state: StringName = enemy["state"]
	if state != &"asleep" and state != &"going_home":
		_calm = 0
		if strays.is_valid() and strays.call(enemy):
			enemy["state"] = &"going_home"
	match enemy["state"]:
		&"asleep":
			var woken: bool = wakes.call(enemy, away) if wakes.is_valid() else away <= wake_distance
			if woken:
				wake(enemy)
		&"going_home":
			enemy["life"] = enemy["full"]
			_move(enemy, made, enemy["home"], _HOME_PACE)
			if enemy["at"].distance_to(enemy["home"]) < 0.5:
				enemy["state"] = &"asleep"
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
			if made["kind"] == &"ranged" and away < _SHOOT_BACK and enemy["at"] != at:
				var back: Vector2 = enemy["at"] + (enemy["at"] - at).normalized() * 2.0
				enemy["at"] = ground.slide(
					enemy["at"],
					(back - enemy["at"]).limit_length(float(made["speed"]) / TICKS_PER_SECOND),
					made["radius"]
				)
			if enemy["ticks"] <= 0:
				enemy["state"] = &"chasing"


func _chase(enemy: Dictionary, made: Dictionary, away: float) -> void:
	var clear: bool = ground.is_clear(enemy["at"], at)
	var reach: float = made["reach"]
	if made["kind"] == &"ranged":
		if clear and away <= _SHOOT_FROM:
			_wind_up(enemy, made, true)
		else:
			_move(enemy, made, at, 1.0)
		return
	if away <= reach + float(hero["radius"]) * 0.5:
		_wind_up(enemy, made, false)
	elif int(made.get("volley", 0)) > 0 and clear and away > reach * 1.8 and away <= SHOT_REACH:
		_wind_up(enemy, made, true)
	else:
		_move(enemy, made, at, 1.0)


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
		var near: float = float(made["reach"]) + float(hero["radius"]) + 0.3
		if enemy["at"].distance_to(at) <= near:
			hurt(enemy["damage"])
		return
	var way: Vector2 = enemy["aim"] - enemy["at"]
	way = way.normalized() if way != Vector2.ZERO else Vector2.RIGHT
	var count := maxi(int(made.get("volley", 1)), 1)
	var speed: float = float(made.get("shot_speed", 9.0)) / TICKS_PER_SECOND
	for index in count:
		var turned := way.rotated((index - (count - 1) / 2.0) * 0.26)
		(
			shots
			. append(
				{
					"at": enemy["at"] + turned * (float(made["radius"]) + SHOT_RADIUS),
					"step": turned * speed,
					"damage": enemy["damage"],
					"ticks": int(SHOT_REACH / maxf(speed, 0.01)),
				}
			)
		)
	events.add({"kind": &"shot", "enemy": enemy["id"], "count": count})


## Moves an enemy towards a place, by way of wherever the ground says is
## the way there.
func _move(enemy: Dictionary, made: Dictionary, to: Vector2, pace: float) -> void:
	var by: Vector2 = ground.toward(enemy["at"], to, made["radius"])
	var way: Vector2 = by - enemy["at"]
	if way == Vector2.ZERO:
		return
	var step := way.limit_length(float(made["speed"]) * pace / TICKS_PER_SECOND)
	enemy["at"] = ground.slide(enemy["at"], step, made["radius"])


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
			var room := radius_of(one) + radius_of(other)
			if apart.length_squared() >= room * room:
				continue
			var push := apart.normalized() if apart != Vector2.ZERO else Vector2.RIGHT
			var by := (room - apart.length()) * 0.5
			one["at"] = ground.slide(one["at"], push * by, radius_of(one))
			if other["state"] != &"winding":
				other["at"] = ground.slide(other["at"], -push * by, radius_of(other))


func _fly() -> void:
	var kept: Array[Dictionary] = []
	var near: float = SHOT_RADIUS + float(hero["radius"])
	for shot in shots:
		shot["at"] += shot["step"]
		shot["ticks"] -= 1
		if shot["ticks"] <= 0 or not ground.is_open(shot["at"], 0.0):
			continue
		if not is_dead and shot["at"].distance_to(at) <= near:
			hurt(shot["damage"])
			continue
		kept.append(shot)
	shots = kept
