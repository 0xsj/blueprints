class_name SurvivorRun
extends RefCounted
## One run: the player, the enemies closing in, the bolts in the air and
## the gems on the ground. It is stepped a fixed number of times a second
## and takes its chances from its seed alone, so the same seed steered
## the same way plays out the same. The contract is
## contracts/behavior/arena-survivor.md.

const TICKS_PER_SECOND := 30
## The most gems lying about; past this the oldest is folded into the next.
const MOST_GEMS := 120
## How far a bolt reaches from its own middle.
const BOLT_RADIUS := 0.15
## How far apart the bolts of one shot fan out, in radians.
const _FAN := 0.22
const _SPAWN_TRIES := 8

var content: SurvivorDefinitions
var run_seed := 0
var tick := 0
var position := Vector2.ZERO
var health := 0.0
var max_health := 0.0
var level := 1
var xp := 0
var kills := 0
var is_won := false
var is_lost := false
## Each enemy is a dictionary with: id (int, its own number), kind
## (StringName), at (Vector2), health and full (float), speed (float) and
## wait (int, ticks until it can hurt the player again).
var enemies: Array[Dictionary] = []
## Each bolt in the air: at and step (Vector2, where it is and how far it
## goes a tick), damage (float), ticks (int, left to fly), pierce (int)
## and hit (an Array of the ids of enemies it has been through).
var bolts: Array[Dictionary] = []
## Each gem on the ground: at (Vector2) and xp (int).
var gems: Array[Dictionary] = []
## What is on offer while a level gained waits to be spent: for each, kind
## (&"weapon" or &"passive"), id (StringName), level (int, what taking it
## would bring it to), name and description (String).
var offers: Array[Dictionary] = []
var events := EventLog.new(300)

var _rng: SeededRng
var _steer := Vector2.ZERO
## Weapon id to its level, 1 for one just taken; and how long each waits.
var _weapons: Dictionary = {}
var _waits: Dictionary = {}
## Passive id to how often it has been taken.
var _passives: Dictionary = {}
## Enemy id to the tick a blade may hurt it again.
var _bladed: Dictionary = {}
var _speed_bonus := 0.0
var _pickup_bonus := 0.0
var _next_id := 1
var _next_lot := 0
var _bosses_sent := 0
## Levels gained and not yet spent.
var _owed := 0


## A run from this seed, with the content's first weapon in hand.
static func create(definitions: SurvivorDefinitions, seed_value: int) -> SurvivorRun:
	var run := SurvivorRun.new()
	run.content = definitions
	run.run_seed = seed_value
	run._rng = SeededRng.new(seed_value)
	run.max_health = definitions.player_health
	run.health = run.max_health
	if definitions.first_weapon != &"":
		run._weapons[definitions.first_weapon] = 1
	return run


func is_over() -> bool:
	return is_won or is_lost


func seconds() -> float:
	return float(tick) / TICKS_PER_SECOND


func seconds_left() -> float:
	return maxf(content.run_seconds - seconds(), 0.0)


## Experience the next level takes.
func xp_needed() -> int:
	return content.xp_for(level)


## The level a weapon has reached, 0 for one not held.
func weapon_level(id: StringName) -> int:
	return _weapons.get(id, 0)


## How often a passive has been taken.
func passive_level(id: StringName) -> int:
	return _passives.get(id, 0)


## True while a level gained waits to be spent; the run stands still.
func awaiting_choice() -> bool:
	return not offers.is_empty()


func speed() -> float:
	return content.player_speed * (1.0 + _speed_bonus)


func pickup_range() -> float:
	return content.pickup_range * (1.0 + _pickup_bonus)


## Where the blades are, for drawing, and for the run itself.
func blade_positions() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for id in content.weapon_ids:
		var described := content.weapon(id)
		if described["kind"] != &"blades" or weapon_level(id) == 0:
			continue
		var stats: Dictionary = described["levels"][weapon_level(id) - 1]
		var turned: float = seconds() * stats["speed"] * TAU
		for blade in int(stats["count"]):
			var angle := turned + TAU * blade / int(stats["count"])
			found.append(position + Vector2.from_angle(angle) * stats["radius"])
	return found


## Says which way the player is heading: a direction whose length is how
## hard the stick is pushed, held to 1. Anything not a number stops them.
func steer(direction: Vector2) -> void:
	_steer = direction.limit_length(1.0) if direction.is_finite() else Vector2.ZERO


## Takes one of the things on offer. Fails with [code]no_choice[/code]
## when nothing is, and [code]bad_choice[/code] for a number that is not
## one of them.
func choose(index: int) -> Outcome:
	if offers.is_empty():
		return Outcome.failure(&"no_choice", "There is nothing to choose.")
	if index < 0 or index >= offers.size():
		return Outcome.failure(&"bad_choice", "That is not on offer.")
	var taken := offers[index]
	var id: StringName = taken["id"]
	if taken["kind"] == &"weapon":
		_weapons[id] = taken["level"]
	else:
		_passives[id] = taken["level"]
		_apply(content.passive(id))
	events.add({"kind": &"chosen", "id": id, "level": taken["level"]})
	offers = []
	_owed -= 1
	if _owed > 0:
		_offer()
	return Outcome.success(id)


## Moves the run on by one tick. Nothing moves while a choice is waited
## for, or once it is over.
func step() -> void:
	if is_over() or awaiting_choice():
		return
	tick += 1
	_move()
	_spawn()
	_approach()
	if is_lost:
		return
	_fire()
	_fly()
	_cut()
	_gather()
	if _owed > 0 and offers.is_empty():
		_offer()
	if not is_over() and seconds() >= content.run_seconds:
		is_won = true
		events.add({"kind": &"won", "kills": kills, "level": level})


func _move() -> void:
	position += _steer * speed() / TICKS_PER_SECOND
	position = position.limit_length(content.arena_radius - content.player_radius)


## Brings in a lot of enemies when one is due, and a boss when its time
## comes.
func _spawn() -> void:
	while _bosses_sent < content.bosses.size() and content.bosses[_bosses_sent]["at"] <= seconds():
		_add_enemy(content.bosses[_bosses_sent]["enemy"])
		_bosses_sent += 1
	var phase := content.phase_at(seconds())
	if phase.is_empty() or tick < _next_lot:
		return
	_next_lot = tick + maxi(int(round(phase["every"] * TICKS_PER_SECOND)), 1)
	var kinds: Array[StringName] = phase["enemies"]
	if kinds.is_empty():
		return
	for index in int(phase["count"]):
		if enemies.size() >= content.most_enemies:
			return
		_add_enemy(kinds[_rng.range_int(0, kinds.size() - 1)])


func _add_enemy(kind: StringName) -> void:
	var described := content.enemy(kind)
	var at := Vector2.ZERO
	var found := false
	for attempt in _SPAWN_TRIES:
		at = position + Vector2.from_angle(_rng.next_float() * TAU) * content.spawn_distance
		if at.length() <= content.arena_radius:
			found = true
			break
	if not found:
		at = at.limit_length(content.arena_radius)
	var full: float = described["health"] * (1.0 + content.tougher_a_minute * seconds() / 60.0)
	(
		enemies
		. append(
			{
				"id": _next_id,
				"kind": kind,
				"at": at,
				"health": full,
				"full": full,
				"speed": described["speed"] * lerpf(0.9, 1.1, _rng.next_float()),
				"wait": 0,
			}
		)
	)
	_next_id += 1


## Walks every enemy at the player, and hurts the player with those that
## have reached them.
func _approach() -> void:
	var gap := maxi(int(round(content.hurt_gap * TICKS_PER_SECOND)), 1)
	for enemy in enemies:
		var described := content.enemy(enemy["kind"])
		var to_player: Vector2 = position - enemy["at"]
		var distance := to_player.length()
		var touching: float = described["radius"] + content.player_radius
		if distance > touching:
			var stride: float = minf(enemy["speed"] / TICKS_PER_SECOND, distance - touching * 0.9)
			enemy["at"] += to_player / distance * stride
		if enemy["wait"] > 0:
			enemy["wait"] -= 1
		elif distance <= touching:
			enemy["wait"] = gap
			health -= described["damage"]
			events.add({"kind": &"hurt", "damage": described["damage"]})
	if health <= 0.0:
		health = 0.0
		is_lost = true
		events.add({"kind": &"lost", "seconds": seconds(), "kills": kills})


## Fires each bolt weapon and each pulse that is ready.
func _fire() -> void:
	for id in content.weapon_ids:
		var held := weapon_level(id)
		var described := content.weapon(id)
		if held == 0 or described["kind"] == &"blades":
			continue
		if _waits.get(id, 0) > 0:
			_waits[id] -= 1
			continue
		var stats: Dictionary = described["levels"][held - 1]
		var fired := false
		if described["kind"] == &"bolt":
			fired = _shoot(id, stats)
		else:
			fired = _pulse(id, stats)
		if fired:
			_waits[id] = maxi(int(round(stats["cooldown"] * TICKS_PER_SECOND)) - 1, 0)


func _shoot(id: StringName, stats: Dictionary) -> bool:
	var nearest := {}
	var least := INF
	for enemy in enemies:
		var distance := position.distance_squared_to(enemy["at"])
		if distance < least:
			least = distance
			nearest = enemy
	if nearest.is_empty():
		return false
	var aim: float = (nearest["at"] - position).angle()
	var count: int = stats["count"]
	for index in count:
		var angle := aim + (index - (count - 1) / 2.0) * _FAN
		(
			bolts
			. append(
				{
					"at": position,
					"step": Vector2.from_angle(angle) * stats["speed"] / TICKS_PER_SECOND,
					"damage": stats["damage"],
					"ticks": int(TICKS_PER_SECOND * 1.4),
					"pierce": stats["pierce"],
					"hit": [],
				}
			)
		)
	events.add({"kind": &"shot", "weapon": id, "count": count})
	return true


func _pulse(id: StringName, stats: Dictionary) -> bool:
	var reach: float = stats["radius"]
	var struck := false
	for enemy in enemies:
		var within: float = reach + content.enemy(enemy["kind"])["radius"]
		if position.distance_to(enemy["at"]) <= within:
			enemy["health"] -= stats["damage"]
			struck = true
	if not struck:
		return false
	events.add({"kind": &"pulsed", "weapon": id, "at": position, "radius": reach})
	_bury()
	return true


## Moves every bolt on, and hurts the first enemy each one meets.
func _fly() -> void:
	var kept: Array[Dictionary] = []
	var struck := false
	for bolt in bolts:
		bolt["at"] += bolt["step"]
		bolt["ticks"] -= 1
		var spent: bool = bolt["ticks"] <= 0
		for enemy in enemies:
			if spent:
				break
			if enemy["health"] <= 0.0 or (bolt["hit"] as Array).has(enemy["id"]):
				continue
			var within: float = content.enemy(enemy["kind"])["radius"] + BOLT_RADIUS
			if (bolt["at"] as Vector2).distance_to(enemy["at"]) > within:
				continue
			enemy["health"] -= bolt["damage"]
			struck = true
			(bolt["hit"] as Array).append(enemy["id"])
			bolt["pierce"] -= 1
			spent = bolt["pierce"] < 0
		if not spent:
			kept.append(bolt)
	bolts = kept
	if struck:
		_bury()


## Hurts every enemy a blade is touching, each no more often than the
## weapon's cooldown.
func _cut() -> void:
	var struck := false
	for id in content.weapon_ids:
		var described := content.weapon(id)
		if described["kind"] != &"blades" or weapon_level(id) == 0:
			continue
		var stats: Dictionary = described["levels"][weapon_level(id) - 1]
		var gap := maxi(int(round(stats["cooldown"] * TICKS_PER_SECOND)), 1)
		var blades := blade_positions()
		for enemy in enemies:
			if _bladed.get(enemy["id"], 0) > tick:
				continue
			var within: float = content.enemy(enemy["kind"])["radius"] + 0.35
			for blade in blades:
				if blade.distance_to(enemy["at"]) <= within:
					enemy["health"] -= stats["damage"]
					_bladed[enemy["id"]] = tick + gap
					struck = true
					break
	if struck:
		_bury()


## Takes away every enemy with no health left, and leaves a gem for each.
func _bury() -> void:
	var kept: Array[Dictionary] = []
	for enemy in enemies:
		if enemy["health"] > 0.0:
			kept.append(enemy)
			continue
		kills += 1
		_bladed.erase(enemy["id"])
		var worth: int = content.enemy(enemy["kind"])["xp"]
		events.add({"kind": &"killed", "at": enemy["at"], "enemy": enemy["kind"]})
		if worth > 0:
			if gems.size() >= MOST_GEMS:
				worth += gems.pop_front()["xp"]
			gems.append({"at": enemy["at"], "xp": worth})
	enemies = kept


## Picks up every gem in reach, and counts the levels they add up to.
func _gather() -> void:
	var reach := pickup_range()
	var kept: Array[Dictionary] = []
	var gained := 0
	for gem in gems:
		if position.distance_to(gem["at"]) <= reach:
			gained += gem["xp"]
		else:
			kept.append(gem)
	if gained == 0:
		return
	gems = kept
	xp += gained
	events.add({"kind": &"gathered", "xp": gained})
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		_owed += 1
		events.add({"kind": &"level_up", "level": level})


## Puts up to the content's number of different things on offer: weapons
## not yet at their last level and passives not yet taken their fill.
func _offer() -> void:
	var pool: Array[Dictionary] = []
	for id in content.weapon_ids:
		var described := content.weapon(id)
		if weapon_level(id) < (described["levels"] as Array).size():
			pool.append(_offer_of(&"weapon", described, weapon_level(id) + 1))
	for id in content.passive_ids:
		var described := content.passive(id)
		if passive_level(id) < int(described["most"]):
			pool.append(_offer_of(&"passive", described, passive_level(id) + 1))
	if pool.is_empty():
		_owed = 0
		return
	_rng.shuffle(pool)
	offers = pool.slice(0, content.offers)
	events.add({"kind": &"offered", "count": offers.size()})


static func _offer_of(kind: StringName, described: Dictionary, next: int) -> Dictionary:
	return {
		"kind": kind,
		"id": described["id"],
		"level": next,
		"name": described["name"],
		"description": described["description"],
	}


func _apply(described: Dictionary) -> void:
	var amount: float = described["amount"]
	match described["effect"]:
		&"max_health":
			max_health += amount
			health = minf(health + amount, max_health)
		&"speed":
			_speed_bonus += amount
		&"pickup":
			_pickup_bonus += amount
		&"heal":
			health = minf(health + max_health * amount, max_health)
