class_name DefenceGame
extends RefCounted
## One go at one level: the gold and the lives, the towers built, the
## enemies on the path and the waves still to come. It is stepped a fixed
## number of times a second and nothing in it is left to chance, so the
## same building at the same moments plays out the same way. The contract
## is contracts/behavior/tower-defence.md.

const TICKS_PER_SECOND := 30

var content: DefenceDefinitions
var level: Dictionary
var level_index := 0
var tick := 0
var gold := 0
var lives := 0
## How many waves have been sent.
var waves_sent := 0
var is_won := false
var is_lost := false
## Each enemy on the path is a dictionary with: id (int, its own number),
## kind (StringName), health and full (float), distance (float, squares
## gone along the path), slow (float, what its speed is multiplied by)
## and slow_ticks (int, how long that lasts).
var enemies: Array[Dictionary] = []
var events := EventLog.new(400)

## Square number to the tower on it: kind (StringName), level (int, 0 as
## built), wait (int, ticks until it can fire) and spent (int).
var _towers: Dictionary = {}
## The squares with towers, in the order they were built.
var _order: Array[int] = []
## Enemies still to come in this wave: tick, kind and tough, soonest first.
var _coming: Array[Dictionary] = []
var _next_id := 1
var _wave_open := false


## A game of the level at [param index] of the content's levels.
static func create(definitions: DefenceDefinitions, index: int) -> DefenceGame:
	var game := DefenceGame.new()
	game.content = definitions
	game.level_index = clampi(index, 0, maxi(definitions.levels.size() - 1, 0))
	game.level = definitions.levels[game.level_index]
	game.gold = game.level["gold"]
	game.lives = game.level["lives"]
	return game


func is_over() -> bool:
	return is_won or is_lost


func wave_count() -> int:
	return (level["waves"] as Array).size()


## True from a wave being sent until the last of it is stopped or through.
func wave_running() -> bool:
	return _wave_open


## How many enemies of the wave in progress have yet to come in.
func coming() -> int:
	return _coming.size()


## How far along the path its end is, in squares.
func path_length() -> float:
	return float((level["path"] as Array).size() - 1)


## Where on the map something [param distance] squares along the path is,
## in squares, with the middle of the top left square at 0, 0.
func place(distance: float) -> Vector2:
	var path: Array[Vector2i] = level["path"]
	var along := clampf(distance, 0.0, path.size() - 1.0)
	var index := mini(int(along), path.size() - 2)
	return Vector2(path[index]).lerp(Vector2(path[index + 1]), along - index)


## The tower on this square, or an empty dictionary.
func tower_at(at: Vector2i) -> Dictionary:
	return _towers.get(_square(at), {})


## Every square with a tower, in the order they were built.
func tower_squares() -> Array[Vector2i]:
	var squares: Array[Vector2i] = []
	var width: int = level["width"]
	for at in _order:
		squares.append(Vector2i(at % width, at / width))
	return squares


## What the tower on this square can do at the level it has reached, as
## DefenceDefinitions describes a tower's level, or an empty dictionary.
func tower_stats(at: Vector2i) -> Dictionary:
	var held := tower_at(at)
	if held.is_empty():
		return {}
	return content.tower(held["kind"])["levels"][held["level"]]


## What the next level of the tower here costs, or -1 when there is no
## tower or no more to buy.
func upgrade_cost(at: Vector2i) -> int:
	var held := tower_at(at)
	if held.is_empty():
		return -1
	var stages: Array = content.tower(held["kind"])["levels"]
	return stages[held["level"] + 1]["cost"] if held["level"] + 1 < stages.size() else -1


## What selling the tower here gives back, 0 when there is none.
func sell_value(at: Vector2i) -> int:
	var held := tower_at(at)
	return 0 if held.is_empty() else int(floor(held["spent"] * content.refund))


## Whether a tower could stand on this square: ground, with nothing on it.
func can_build(at: Vector2i) -> bool:
	return (
		DefenceDefinitions.tile(level, at) == DefenceDefinitions.Tile.GROUND
		and not _towers.has(_square(at))
	)


## Builds a tower. Fails with [code]over[/code], [code]unknown_tower[/code],
## [code]not_ground[/code] for the path, a blocked square or off the map,
## [code]occupied[/code], or [code]cannot_afford[/code].
func build(at: Vector2i, kind: StringName) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The level is over.")
	var described := content.tower(kind)
	if described.is_empty():
		return Outcome.failure(&"unknown_tower", "There is no such tower.")
	if DefenceDefinitions.tile(level, at) != DefenceDefinitions.Tile.GROUND:
		return Outcome.failure(&"not_ground", "A tower cannot stand there.")
	if _towers.has(_square(at)):
		return Outcome.failure(&"occupied", "There is a tower there already.")
	var cost: int = described["levels"][0]["cost"]
	if gold < cost:
		return Outcome.failure(&"cannot_afford", "Not enough gold.", {"cost": cost})
	gold -= cost
	_towers[_square(at)] = {"kind": kind, "level": 0, "wait": 0, "spent": cost}
	_order.append(_square(at))
	events.add({"kind": &"built", "at": at, "tower": kind})
	return Outcome.success()


## Raises the tower on this square a level. Fails with [code]over[/code],
## [code]no_tower[/code], [code]full[/code] or [code]cannot_afford[/code].
func upgrade(at: Vector2i) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The level is over.")
	var held := tower_at(at)
	if held.is_empty():
		return Outcome.failure(&"no_tower", "There is no tower there.")
	var cost := upgrade_cost(at)
	if cost < 0:
		return Outcome.failure(&"full", "It is as good as it gets.")
	if gold < cost:
		return Outcome.failure(&"cannot_afford", "Not enough gold.", {"cost": cost})
	gold -= cost
	held["level"] += 1
	held["spent"] += cost
	events.add({"kind": &"upgraded", "at": at, "level": held["level"]})
	return Outcome.success(held["level"])


## Takes the tower on this square down for part of what it cost. Fails
## with [code]over[/code] or [code]no_tower[/code].
func sell(at: Vector2i) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The level is over.")
	if tower_at(at).is_empty():
		return Outcome.failure(&"no_tower", "There is no tower there.")
	var back := sell_value(at)
	gold += back
	_towers.erase(_square(at))
	_order.erase(_square(at))
	events.add({"kind": &"sold", "at": at, "gold": back})
	return Outcome.success(back)


## Sends the next wave. Fails with [code]over[/code],
## [code]wave_running[/code] while the last is still on the path, or
## [code]no_more_waves[/code].
func start_wave() -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The level is over.")
	if _wave_open:
		return Outcome.failure(&"wave_running", "The last wave is still coming.")
	if waves_sent >= wave_count():
		return Outcome.failure(&"no_more_waves", "There are no more waves.")
	for group: Dictionary in level["waves"][waves_sent]:
		var first := tick + 1 + _ticks(group["delay"])
		for index in int(group["count"]):
			var due := first + index * maxi(_ticks(group["gap"]), 1)
			_coming.append({"tick": due, "kind": group["enemy"], "tough": group["tough"]})
	_coming.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["tick"] < b["tick"])
	waves_sent += 1
	_wave_open = true
	events.add({"kind": &"wave_started", "wave": waves_sent})
	return Outcome.success(waves_sent)


## Moves the game on by one tick: enemies come in and walk, those that
## reach the end cost lives, and towers that are ready fire.
func step() -> void:
	if is_over():
		return
	tick += 1
	while not _coming.is_empty() and _coming[0]["tick"] <= tick:
		_spawn(_coming.pop_front())
	_walk()
	if is_lost:
		return
	for at in _order:
		_fire(at, _towers[at])
	if _wave_open and enemies.is_empty() and _coming.is_empty():
		_wave_open = false
		gold += content.wave_bonus
		events.add({"kind": &"wave_cleared", "wave": waves_sent, "gold": content.wave_bonus})
		if waves_sent >= wave_count():
			is_won = true
			events.add({"kind": &"won", "stars": stars(), "lives": lives})


## Stars for the game as it stands: none unless it is won, and then by the
## share of the level's lives that are left.
func stars() -> int:
	if not is_won:
		return 0
	var share := float(lives) / float(level["lives"])
	if share >= content.three_star_lives:
		return 3
	return 2 if share >= content.two_star_lives else 1


func _square(at: Vector2i) -> int:
	return at.y * int(level["width"]) + at.x


static func _ticks(seconds: float) -> int:
	return int(round(seconds * TICKS_PER_SECOND))


func _spawn(entry: Dictionary) -> void:
	var described := content.enemy(entry["kind"])
	var health: float = described["health"] * entry["tough"]
	var made := {
		"id": _next_id,
		"kind": entry["kind"],
		"health": health,
		"full": health,
		"distance": 0.0,
		"slow": 1.0,
		"slow_ticks": 0,
	}
	_next_id += 1
	enemies.append(made)
	events.add({"kind": &"spawned", "id": made["id"], "enemy": made["kind"]})


func _walk() -> void:
	var end := path_length()
	var kept: Array[Dictionary] = []
	for enemy in enemies:
		var speed: float = content.enemy(enemy["kind"])["speed"]
		if enemy["slow_ticks"] > 0:
			enemy["slow_ticks"] -= 1
			speed *= enemy["slow"]
		enemy["distance"] += speed / TICKS_PER_SECOND
		if enemy["distance"] < end:
			kept.append(enemy)
			continue
		var cost: int = content.enemy(enemy["kind"])["lives"]
		lives = maxi(lives - cost, 0)
		events.add({"kind": &"leaked", "id": enemy["id"], "lives": cost})
	enemies = kept
	if lives <= 0:
		is_lost = true
		events.add({"kind": &"lost", "wave": waves_sent})


## Fires a tower that is ready at the enemy in its range that is furthest
## along the path.
func _fire(at: int, held: Dictionary) -> void:
	if held["wait"] > 0:
		held["wait"] -= 1
		return
	if enemies.is_empty():
		return
	var width: int = level["width"]
	var from := Vector2(at % width, at / width)
	var stats: Dictionary = content.tower(held["kind"])["levels"][held["level"]]
	var reach: float = stats["range"]
	var target := {}
	for enemy in enemies:
		var nearer: bool = target.is_empty() or enemy["distance"] > target["distance"]
		if nearer and from.distance_to(place(enemy["distance"])) <= reach:
			target = enemy
	if target.is_empty():
		return
	held["wait"] = maxi(_ticks(stats["cooldown"]) - 1, 0)
	var hit := place(target["distance"])
	(
		events
		. add(
			{
				"kind": &"shot",
				"from": Vector2i(from),
				"to": hit,
				"tower": held["kind"],
				"splash": stats["splash"],
			}
		)
	)
	var kept: Array[Dictionary] = []
	for enemy in enemies:
		var struck: bool = enemy == target
		if not struck and stats["splash"] > 0.0:
			struck = hit.distance_to(place(enemy["distance"])) <= stats["splash"]
		if struck:
			enemy["health"] -= stats["damage"]
			if stats["slow"] < 1.0 and stats["slow_seconds"] > 0.0:
				enemy["slow"] = minf(
					stats["slow"], enemy["slow"] if enemy["slow_ticks"] > 0 else 1.0
				)
				enemy["slow_ticks"] = _ticks(stats["slow_seconds"])
		if enemy["health"] > 0.0:
			kept.append(enemy)
			continue
		var bounty: int = content.enemy(enemy["kind"])["bounty"]
		gold += bounty
		(
			events
			. add(
				{
					"kind": &"killed",
					"id": enemy["id"],
					"at": place(enemy["distance"]),
					"gold": bounty,
				}
			)
		)
	enemies = kept
