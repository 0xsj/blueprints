extends SceneTree
## Solves every level in the fewest moves and prints the answer, to write
## into data/push.json as the level's "solution", and a par to go with it.
##
## Run from the project directory with:
##   godot --headless --path . -s res://tools/solve.gd [-- --json]
## With --json it prints one object, level id to solution and par, for a
## script to read.

const _DATA_PATH := "res://data/push.json"


func _init() -> void:
	var loaded := PushDefinitions.load_file(_DATA_PATH)
	if loaded.is_failure():
		printerr("%s\n%s" % [loaded.message(), "\n".join(loaded.details().get("problems", []))])
		quit(1)
		return
	var content: PushDefinitions = loaded.value()
	var as_json := OS.get_cmdline_user_args().has("--json")
	var answers := {}
	for index in content.levels.size():
		var level := content.levels[index]
		var started := Time.get_ticks_msec()
		var solved := PushSolver.solve(level)
		var took := Time.get_ticks_msec() - started
		if solved.is_failure():
			print("%d %s: %s after %d boards" % [index + 1, level["id"], solved.code(), took])
			continue
		var moves: String = solved.value()["moves"]
		answers[String(level["id"])] = {"solution": moves, "par": par_for(moves.length())}
		if not as_json:
			print(
				(
					'%d %s: %d moves, par %d, %d boards in %d ms | "solution": "%s"'
					% [
						index + 1,
						level["id"],
						moves.length(),
						par_for(moves.length()),
						solved.value()["searched"],
						took,
						moves,
					]
				)
			)
	if as_json:
		print(JSON.stringify(answers))
	quit(0)


## The par suggested for a level whose best is this many moves: a fifth
## more, and at least two more.
static func par_for(best: int) -> int:
	return best + maxi(2, ceili(best / 5.0))
