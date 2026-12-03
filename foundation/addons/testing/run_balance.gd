extends SceneTree
## Plays many automatic games of a project and prints what came of them, so
## that a change to its numbers can be judged by more than one game.
##
## Run from a project directory with:
##   godot --headless --path . -s res://addons/testing/run_balance.gd
## Options, all after a bare "--":
##   --runs=N         how many games to play (default 20, at most 500)
##   --first-seed=N   the seed of the first; each game after takes the next
##   --out=PATH       also write the table to this file
## The project says how a game is played in res://tools/balance.gd: a title
## in TITLE and a static play(seed) that returns what to measure, as names
## to numbers or true and false. The contract is
## contracts/behavior/testing.md.

const PLAYER := "res://tools/balance.gd"
const DEFAULT_RUNS := 20
const MOST_RUNS := 500

var _started := false


## A game may wait, for physics to move on, so the frames keep coming until
## every game is played.
func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_play_all()
	return false


func _play_all() -> void:
	var runs := DEFAULT_RUNS
	var first_seed := 1
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--runs="):
			runs = clampi(argument.trim_prefix("--runs=").to_int(), 1, MOST_RUNS)
		elif argument.begins_with("--first-seed="):
			first_seed = argument.trim_prefix("--first-seed=").to_int()
		elif argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if not ResourceLoader.exists(PLAYER, "Script"):
		_fail("%s is missing, so there is nothing to play." % PLAYER)
		return
	var player := load(PLAYER) as GDScript
	if player == null or not player.has_method(&"play"):
		_fail("%s needs a static play(seed) that returns a dictionary." % PLAYER)
		return
	var samples: Array = []
	for index in runs:
		@warning_ignore("redundant_await")
		var sample: Variant = await player.call(&"play", first_seed + index)
		if not sample is Dictionary or (sample as Dictionary).is_empty():
			_fail("The game with seed %d gave nothing to measure." % (first_seed + index))
			return
		samples.append(sample)
	var constants := player.get_script_constant_map()
	var title: String = constants.get("TITLE", "Automatic games")
	var heading := "%s: %d games, seeds %d to %d" % [title, runs, first_seed, first_seed + runs - 1]
	var text := BalanceStats.table(heading, BalanceStats.summarise(samples))
	if constants.has("NOTES"):
		text += "\n%s\n" % constants["NOTES"]
	print(text)
	if not out.is_empty():
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file == null:
			_fail("Could not write %s." % out)
			return
		file.store_string(text)
		file.close()
	quit(0)


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
