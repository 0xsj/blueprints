extends SceneTree
## Looks for throws that clear each level, with the real physics, and
## prints them as the "solution" to write into data/topple.json.
##
## Run from the project directory with:
##   godot --headless --path . -s res://tools/solve.gd [-- --level=N]
## It is greedy: for each ball it tries a grid of aims and keeps the one
## that knocks off the most gold and no blue. A level it cannot clear is
## not thereby impossible. Each answer is then thrown again five times with
## the aim a little off, to say how forgiving it is.

const _TURNS := 17
const _POWERS := 8
const _JITTER := 0.03

var _started := false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_solve_all()
	return false


func _solve_all() -> void:
	var only := -1
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--level="):
			only = argument.trim_prefix("--level=").to_int()
	var content := ToppleBench.content()
	var world := ToppleBench.open(content)
	for index in content.levels.size():
		if only >= 0 and index != only:
			continue
		await _solve(world, content, index)
	quit(0)


func _solve(world: ToppleWorld, content: ToppleDefinitions, index: int) -> void:
	var level := content.levels[index]
	var throws: Array = []
	var won := false
	for ball in int(level["balls"]):
		var best := Vector2.ZERO
		var best_score := -1000000
		for turn_step in _TURNS:
			for power_step in _POWERS:
				var aim := Vector2(
					lerpf(-1.0, 1.0, turn_step / float(_TURNS - 1)),
					lerpf(0.1, 1.0, power_step / float(_POWERS - 1))
				)
				var played := await ToppleBench.play(world, content, index, throws + [aim])
				var score := _score(played)
				if score > best_score:
					best_score = score
					best = aim
		throws.append(best)
		var after := await ToppleBench.play(world, content, index, throws)
		if after.state == ToppleRound.State.WON:
			won = true
			break
		if after.is_over():
			break
	var sturdy := 0
	if won:
		var rng := SeededRng.new(index + 1)
		for attempt in 5:
			var off: Array = []
			for aim: Vector2 in throws:
				off.append(
					Vector2(
						clampf(aim.x + lerpf(-_JITTER, _JITTER, rng.next_float()), -1.0, 1.0),
						clampf(aim.y + lerpf(-_JITTER, _JITTER, rng.next_float()), 0.0, 1.0)
					)
				)
			var again := await ToppleBench.play(world, content, index, off)
			sturdy += 1 if again.state == ToppleRound.State.WON else 0
	var written := PackedStringArray()
	for aim: Vector2 in throws:
		written.append("[%.3f, %.3f]" % [aim.x, aim.y])
	print(
		(
			'%d %s: %s in %d of %d balls (par %d), holds %d of 5 | "solution": [%s]'
			% [
				index + 1,
				level["id"],
				"cleared" if won else "NOT cleared",
				throws.size(),
				level["balls"],
				level["par"],
				sturdy,
				", ".join(written),
			]
		)
	)


static func _score(played: ToppleRound) -> int:
	var gold := played.content.count(played.level, ToppleDefinitions.Role.GOLD) - played.gold_left
	var won := 50 if played.state == ToppleRound.State.WON else 0
	return gold * 100 - played.keeps_lost * 1000 + won + played.fallen_count()
