class_name SurvivorPilot
extends RefCounted
## Plays a run by a plain plan, for tests, captures and `make balance`:
## it backs away from whatever is near, drifts to gems when nothing is,
## keeps off the fence, and takes weapons before anything else. It is no
## expert; it shows a run can be survived, and for how long.

## Ticks between one look round and the next.
const EVERY := 3
const _FEAR := 6.0
const _GREED := 9.0

## When false it never moves, to show what standing still comes to.
var moves := true


## Plays [param run] until it is over or [param most_ticks] have gone.
func play(run: SurvivorRun, most_ticks: int) -> void:
	for step in most_ticks:
		if run.is_over():
			return
		play_tick(run)


## One tick: spends a level if one waits, looks round now and then, and
## steps the run.
func play_tick(run: SurvivorRun) -> void:
	if run.awaiting_choice():
		run.choose(pick(run))
		return
	if moves and run.tick % EVERY == 0:
		run.steer(heading(run))
	run.step()


## Which of the things on offer it takes: health back when it is low and
## that is offered, else a weapon, else the first.
func pick(run: SurvivorRun) -> int:
	var low := run.health < run.max_health * 0.4
	var best := 0
	var best_score := -1
	for index in run.offers.size():
		var offer := run.offers[index]
		var score := 2 if offer["kind"] == &"weapon" else 1
		if offer["kind"] == &"passive":
			var effect: StringName = run.content.passive(offer["id"])["effect"]
			if low and (effect == &"heal" or effect == &"max_health"):
				score = 3
		if score > best_score:
			best_score = score
			best = index
	return best


## Which way it would go now.
func heading(run: SurvivorRun) -> Vector2:
	var away := Vector2.ZERO
	var nearest := INF
	for enemy in run.enemies:
		var from: Vector2 = run.position - enemy["at"]
		var distance := maxf(from.length(), 0.05)
		nearest = minf(nearest, distance)
		if distance < _FEAR:
			away += from / (distance * distance * distance)
	var edge := run.content.arena_radius - 3.5
	if run.position.length() > edge:
		away -= run.position.normalized() * (run.position.length() - edge) * 0.6
	if nearest > 2.6:
		var gem := _nearest_gem(run)
		if gem.is_finite():
			away += (gem - run.position).normalized() * (0.5 if nearest < _FEAR else 2.0)
	if away.length() < 0.001:
		return -run.position.normalized() * 0.3 if run.position.length() > 1.0 else Vector2.ZERO
	return away.normalized()


func _nearest_gem(run: SurvivorRun) -> Vector2:
	var best := Vector2.INF
	var least := _GREED
	for gem in run.gems:
		var distance := run.position.distance_to(gem["at"])
		if distance < least:
			least = distance
			best = gem["at"]
	return best
