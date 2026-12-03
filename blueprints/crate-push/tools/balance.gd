extends RefCounted
## What `make balance` measures for this project: one level a game, the
## levels taken in turn, solved in the fewest moves by the solver. Nothing
## is left to chance, so every game of a level is the same; the table says
## how long the levels are and how much searching each takes. See
## addons/testing/run_balance.gd.

const TITLE := "Crate push, solved in the fewest moves"
const NOTES := (
	"Each game is one level, the levels taken in turn, solved by a search that tries every "
	+ "board that can be reached. The fewest moves say how long a level is and the boards "
	+ "searched how tangled it is; neither says how hard a person finds it."
)
const DATA_PATH := "res://data/push.json"


static func play(seed_value: int) -> Dictionary:
	var loaded := PushDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: PushDefinitions = loaded.value()
	var index := posmod(seed_value - 1, content.levels.size())
	var solved := PushSolver.solve(content.levels[index])
	if solved.is_failure():
		return {"solved": false}
	var board := PushBoard.create(content, index)
	PushSolver.play(board, solved.value()["moves"])
	return {
		"solved": board.is_solved(),
		"fewest moves": board.moves,
		"pushes among them": board.pushes,
		"par": int(board.level["par"]),
		"boards searched": int(solved.value()["searched"]),
	}
