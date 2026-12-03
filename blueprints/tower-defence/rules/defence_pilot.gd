class_name DefencePilot
extends RefCounted
## Plays a level by a plain plan, for tests, captures and `make balance`:
## it builds towers where the most path is in reach, in a set order of
## kinds, then spends what is left on upgrades, and sends each wave as
## soon as the last is done. It is no expert; it shows a level can be
## held, and how much is to spare.

## Ticks between one look at what could be bought and the next.
const EVERY := 15
## How many towers it builds before it turns to upgrades, to begin with
## and for each wave sent.
const _FIRST_TOWERS := 3
const _TOWERS_A_WAVE := 0.75

## The kinds it builds, in turn, round and round; the content's own order
## when empty.
var plan: Array[StringName] = []
## When false it builds nothing at all, to show what the waves do alone.
var builds := true

var _built := 0


## Plays [param game] until it is over or [param most_ticks] have gone.
func play(game: DefenceGame, most_ticks: int) -> void:
	for step in most_ticks:
		if game.is_over():
			return
		play_tick(game)


## One tick: buys what the plan says it can, sends a wave if none is
## coming, and steps the game.
func play_tick(game: DefenceGame) -> void:
	if builds and game.tick % EVERY == 0:
		spend(game)
	if not game.wave_running():
		game.start_wave()
	game.step()


## Buys towers and upgrades until the next thing wanted cannot be paid for.
func spend(game: DefenceGame) -> void:
	for purchase in 50:
		var wanted := _FIRST_TOWERS + int(game.waves_sent * _TOWERS_A_WAVE)
		var done := false
		if game.tower_squares().size() < wanted:
			done = _build(game)
		else:
			done = _upgrade(game)
		if not done:
			return


func _build(game: DefenceGame) -> bool:
	var kinds := plan if not plan.is_empty() else game.content.tower_ids
	var kind := kinds[_built % kinds.size()]
	var stats: Dictionary = game.content.tower(kind)["levels"][0]
	if game.gold < int(stats["cost"]):
		return false
	var best := Vector2i(-1, -1)
	var best_score := 0.0
	for row in int(game.level["height"]):
		for column in int(game.level["width"]):
			var at := Vector2i(column, row)
			if not game.can_build(at):
				continue
			var score := _reach(game, at, stats["range"])
			if score > best_score:
				best_score = score
				best = at
	if best.x < 0 or game.build(best, kind).is_failure():
		return false
	_built += 1
	return true


## How much of the path a tower here would reach, counting squares near
## the start for a little more, so that towers gather where enemies come
## in and have longest to be shot at.
func _reach(game: DefenceGame, at: Vector2i, reach: float) -> float:
	var path: Array[Vector2i] = game.level["path"]
	var score := 0.0
	for index in path.size():
		if Vector2(at).distance_to(Vector2(path[index])) <= reach:
			score += 1.0 + 0.3 * (1.0 - float(index) / path.size())
	return score


## Raises the tower whose next level is cheapest.
func _upgrade(game: DefenceGame) -> bool:
	var best := Vector2i(-1, -1)
	var least := -1
	for at in game.tower_squares():
		var cost := game.upgrade_cost(at)
		if cost >= 0 and (least < 0 or cost < least):
			least = cost
			best = at
	if least < 0:
		return _build(game)
	if game.gold < least:
		return false
	return game.upgrade(best).is_ok()
