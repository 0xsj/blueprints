extends TestCase

const Small := preload("res://tests/test_push_definitions.gd")
const DATA_PATH := "res://data/push.json"
const D := Vector2i.DOWN
const R := Vector2i.RIGHT


func test_the_fewest_moves_are_found() -> void:
	var board: PushBoard = Small.board(["######", "#pc.x#", "######"])
	var solved := PushSolver.solve(board.level)
	check(solved.is_ok())
	check_eq(solved.value()["moves"], "RR")
	check(solved.value()["searched"] >= 2)
	board = Small.board(["#####", "#p..#", "#.c.#", "#.x.#", "#####"])
	check_eq((PushSolver.solve(board.level).value()["moves"] as String).length(), 2, "RD")


func test_a_level_already_solved_takes_no_moves() -> void:
	var board: PushBoard = Small.board(["####", "#pC#", "####"])
	check_eq(PushSolver.solve(board.level).value()["moves"], "")


func test_a_level_that_cannot_be_solved_is_said_to_be() -> void:
	var board: PushBoard = Small.board(["######", "#pc.##", "###x.#", "######"])
	check_eq(PushSolver.solve(board.level).code(), &"unsolvable")
	var cornered: PushBoard = Small.board(["#####", "#c.x#", "#.p.#", "#####"])
	check_eq(PushSolver.solve(cornered.level).code(), &"unsolvable", "a crate in a corner")


func test_the_search_gives_up_past_its_limit() -> void:
	var board: PushBoard = Small.board(
		["########", "#p.....#", "#.c.c..#", "#......#", "#.x..x.#", "########"]
	)
	check_eq(PushSolver.solve(board.level, PackedInt32Array(), 50).code(), &"too_many")


func test_it_solves_from_wherever_the_board_has_got_to() -> void:
	var board: PushBoard = Small.board(["#######", "#pc..x#", "#.....#", "#######"])
	board.move(R)
	board.move(D)
	var solved := PushSolver.solve(board.level, board.state)
	check_eq(
		PushSolver.play(board, solved.value()["moves"]), 3, "back up behind it, and two pushes"
	)
	check(board.is_solved())


func test_written_moves_stop_at_the_first_one_refused() -> void:
	var board: PushBoard = Small.board(["######", "#pc.x#", "######"])
	check_eq(PushSolver.play(board, "RUR"), 1)
	check_eq(board.moves, 1)
	check_eq(PushSolver.play(board, "?R"), 0)


## The whole game: every level's written solution solves it, nothing
## solves it in fewer moves, and its par allows that many and a few more.
func test_every_levels_solution_is_the_shortest_and_within_par() -> void:
	var content: PushDefinitions = PushDefinitions.load_file(DATA_PATH).value()
	for index in content.levels.size():
		var level := content.levels[index]
		var written: String = level["solution"]
		var board := PushBoard.create(content, index)
		check_eq(PushSolver.play(board, written), written.length(), "%s: every step" % level["id"])
		check(board.is_solved(), "%s is solved by its solution" % level["id"])
		check_eq(board.stars(), 3, "%s: and that wins three stars" % level["id"])
		var solved := PushSolver.solve(level)
		check(solved.is_ok(), "%s can be solved" % level["id"])
		if solved.is_ok():
			var best: int = (solved.value()["moves"] as String).length()
			check_eq(written.length(), best, "%s: no shorter way" % level["id"])
			check(int(level["par"]) > best, "%s: par leaves room" % level["id"])
