extends TestCase

const Small := preload("res://tests/test_push_definitions.gd")
const U := Vector2i.UP
const D := Vector2i.DOWN
const L := Vector2i.LEFT
const R := Vector2i.RIGHT


func _kinds(board: PushBoard) -> Array:
	return board.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_board_begins_as_the_level_is_written() -> void:
	var board: PushBoard = Small.board(["######", "#p.cx#", "#..C.#", "######"])
	check_eq(board.player(), Vector2i(1, 1))
	check_eq(board.crates(), [Vector2i(3, 1), Vector2i(3, 2)] as Array[Vector2i])
	check_eq(board.moves, 0)
	check_eq(board.crates_home(), 1)
	check(not board.is_solved())
	check_eq(board.tile(Vector2i(4, 1)), PushDefinitions.Tile.TARGET)
	check_eq(board.tile(Vector2i(0, 0)), PushDefinitions.Tile.WALL)
	check_eq(board.tile(Vector2i(-1, 0)), PushDefinitions.Tile.VOID, "off the board is nothing")
	check_eq(board.tile(Vector2i(0, 9)), PushDefinitions.Tile.VOID)


func test_the_player_walks_and_walls_stop_them() -> void:
	var board: PushBoard = Small.board(["#####", "#p..#", "#.cx#", "#####"])
	check(board.move(R).is_ok())
	check_eq(board.player(), Vector2i(2, 1))
	check_eq(board.moves, 1)
	check_eq(board.pushes, 0)
	check_eq(board.move(U).code(), &"blocked")
	check_eq(board.moves, 1, "a step refused is not counted")
	check_eq(board.move(Vector2i(1, 1)).code(), &"bad_direction")
	check_eq(board.move(Vector2i.ZERO).code(), &"bad_direction")
	check_eq(board.move(Vector2i(2, 0)).code(), &"bad_direction")


func test_a_crate_is_pushed_one_square() -> void:
	var board: PushBoard = Small.board(["######", "#pc.x#", "######"])
	var told: Dictionary = board.move(R).value()
	check(told["pushed"] and not told["fell"] and not told["slid"])
	check_eq(board.player(), Vector2i(2, 1))
	check_eq(board.crates(), [Vector2i(3, 1)] as Array[Vector2i])
	check_eq(board.pushes, 1)
	check_eq(_kinds(board), [&"moved", &"pushed"])
	var pushed: Dictionary = board.events.recent().back()
	check_eq(pushed["from"], Vector2i(2, 1))
	check_eq(pushed["to"], Vector2i(3, 1))


func test_a_crate_against_a_wall_or_another_crate_does_not_move() -> void:
	var board: PushBoard = Small.board(["######", "#pcc.#", "#x.x.#", "#.c..#", "######"])
	check_eq(board.move(R).code(), &"blocked", "two crates in a row")
	board.move(D)
	board.move(D)
	check_eq(board.player(), Vector2i(1, 3))
	board.move(R)
	board.move(R)
	check_eq(board.crates().back(), Vector2i(4, 3))
	check_eq(board.move(R).code(), &"blocked", "a crate against a wall")
	check_eq(board.player(), Vector2i(3, 3))


func test_every_crate_on_a_target_solves_the_level() -> void:
	var board: PushBoard = Small.board(["######", "#pc.x#", "######"], 2)
	board.move(R)
	check(not board.is_solved())
	board.move(R)
	check(board.is_solved())
	check_eq(board.stars(), 3)
	check_eq(_kinds(board).back(), &"solved")
	check_eq(board.events.recent().back()["moves"], 2)
	check_eq(board.move(L).code(), &"over")
	check_eq(board.undo().code(), &"over")
	check(not board.can_undo())


func test_a_spare_crate_need_not_be_on_a_target() -> void:
	var board: PushBoard = Small.board(["######", "#pcx.#", "#..c.#", "######"])
	board.move(R)
	check(board.is_solved(), "one target, and it is covered")


func test_stars_fall_as_moves_pass_par() -> void:
	for case: Array in [[2, 3], [4, 3], [6, 2], [8, 1], [20, 1]]:
		var board: PushBoard = Small.board(["######", "#pc.x#", "#....#", "######"], 4)
		# Steps down and back that go nowhere, then the two that solve it.
		for wasted in (case[0] - 2) / 2:
			board.move(D)
			board.move(U)
		board.move(R)
		board.move(R)
		check(board.is_solved() and board.moves == case[0], "%d moves solve it" % case[0])
		check_eq(board.stars(), case[1], "%d moves against a par of 4" % board.moves)
	var unsolved: PushBoard = Small.board(["######", "#pc.x#", "######"])
	check_eq(unsolved.stars(), 0)


func test_undo_takes_back_a_move_and_its_count() -> void:
	var board: PushBoard = Small.board(["######", "#pc.x#", "######"])
	check_eq(board.undo().code(), &"nothing_to_undo")
	check(not board.can_undo())
	board.move(R)
	check(board.can_undo())
	check(board.undo().is_ok())
	check_eq(board.player(), Vector2i(1, 1))
	check_eq(board.crates(), [Vector2i(2, 1)] as Array[Vector2i])
	check_eq(board.moves, 0)
	check_eq(board.pushes, 0)
	check_eq(_kinds(board).back(), &"undone")
	check(not board.can_undo())


func test_a_crate_pushed_onto_ice_slides_until_something_stops_it() -> void:
	var board: PushBoard = Small.board(["########", "#pc~~~x#", "########"])
	var told: Dictionary = board.move(R).value()
	check_eq(board.crates(), [Vector2i(6, 1)] as Array[Vector2i], "across the ice to the floor")
	check_eq(told["crate_to"], 14)
	check(board.is_solved())
	board = Small.board(["########", "#pc~~c.#", "#x....x#", "########"])
	board.move(R)
	check_eq(board.crates()[0], Vector2i(4, 1), "stopped by the crate beyond")
	board = Small.board(["#######", "#pc~~~#", "#x....#", "#######"])
	board.move(R)
	check_eq(board.crates()[0], Vector2i(5, 1), "stopped by the wall, still on the ice")


func test_the_player_slides_on_ice_too() -> void:
	var board: PushBoard = Small.board(["########", "#p~~~.c#", "#.....x#", "########"])
	var told: Dictionary = board.move(R).value()
	check(told["slid"])
	check_eq(board.player(), Vector2i(5, 1), "off the far side of the ice")
	check_eq(board.moves, 1, "a slide is one move")
	board = Small.board(["#######", "#p~~c~#", "#....x#", "#######"])
	board.move(R)
	check_eq(board.player(), Vector2i(3, 1), "a crate stops a slide and is not pushed by it")
	check_eq(board.crates()[0], Vector2i(4, 1))
	board.move(R)
	check_eq(board.crates()[0], Vector2i(5, 1), "the next step pushes it")
	check_eq(board.player(), Vector2i(4, 1))


func test_a_hole_stops_the_player_and_swallows_a_crate() -> void:
	var board: PushBoard = Small.board(["#######", "#.pco.#", "#.c.x.#", "#######"])
	check(not board.is_filled(Vector2i(4, 1)))
	var told: Dictionary = board.move(R).value()
	check(told["fell"])
	check(board.is_filled(Vector2i(4, 1)))
	check_eq(board.crates(), [Vector2i(2, 2)] as Array[Vector2i], "the crate is gone")
	check_eq(board.tile(Vector2i(4, 1)), PushDefinitions.Tile.HOLE, "the square is still a hole")
	check(board.events.recent().back()["fell"])
	check(board.move(R).is_ok(), "and can now be walked on")
	check_eq(board.player(), Vector2i(4, 1))
	board.undo()
	board.undo()
	check(not board.is_filled(Vector2i(4, 1)), "undo brings the crate back out")
	check_eq(board.crates().size(), 2)
	board = Small.board(["######", "#po.c#", "#...x#", "######"])
	check_eq(board.move(R).code(), &"blocked", "nobody walks into an open hole")
	check(not board.is_filled(Vector2i(9, 9)), "a square that is no hole is not filled")


func test_a_crate_sliding_over_ice_drops_into_a_hole_at_the_end() -> void:
	var board: PushBoard = Small.board(["########", "#pc~~o.#", "#.c..x.#", "########"])
	board.move(R)
	check(board.is_filled(Vector2i(5, 1)))
	check_eq(board.crates().size(), 1)


func test_two_boards_alike_have_the_same_key_and_others_do_not() -> void:
	var board: PushBoard = Small.board(["######", "#p.c.#", "#.c.x#", "#o.xo#", "######"])
	var other: PushBoard = Small.board(["######", "#p.c.#", "#.c.x#", "#o.xo#", "######"])
	check_eq(PushBoard.key(board.state), PushBoard.key(other.state))
	var keys := {PushBoard.key(board.state): true}
	for step: Vector2i in [D, R, R, U, L, D, D]:
		if board.move(step).is_ok():
			check(not keys.has(PushBoard.key(board.state)), "a new board has a new key")
			keys[PushBoard.key(board.state)] = true
	check(keys.size() > 4)
