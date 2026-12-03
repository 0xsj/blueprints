extends TestCase
## The scene itself, played through its swipes, its buttons and the
## signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]
const U := Vector2i.UP
const D := Vector2i.DOWN
const L := Vector2i.LEFT
const R := Vector2i.RIGHT

var _scene: Node
var _hud: PushHud
var _shell: AppShell
var _app: GameApp
var _view: PushView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open() -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Board")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


## Presses New game, and the first level on the list that opens.
func _start() -> PushBoard:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.level_pressed.emit(0)
	return _board()


func _board() -> PushBoard:
	return SceneHarness.peek(_scene, &"_board")


func _progress() -> LevelProgress:
	return SceneHarness.peek(_scene, &"_progress")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Steps through written moves by the scene's own step, and returns how
## many were taken.
func _walk(moves: String) -> int:
	var taken := 0
	for letter in moves:
		taken += 1 if _scene.call(&"step", PushDefinitions.STEPS[letter]) else 0
	return taken


func _solve() -> void:
	var solution: String = _board().level["solution"]
	check_eq(_walk(solution), solution.length(), "every step of the solution was taken")


func _touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


func _drag(at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = at
	_scene.call(&"_unhandled_input", event)


func test_a_level_lies_behind_the_menu() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check(_view.tile_count() > 10, "squares are drawn")
	check(not _scene.call(&"step", R), "and nobody can walk on them")
	check_eq(_board().moves, 0)
	SceneHarness.close(_scene)


func test_a_new_game_opens_the_list_with_only_the_first_level_open() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.levels_open())
	check(not _shell.pause_button_shown, "the sheet covers the corner, so the shell's button goes")
	var content: PushDefinitions = SceneHarness.peek(_scene, &"_definitions")
	check(not _hud.level_button(0).disabled)
	for index in range(1, content.levels.size()):
		check(_hud.level_button(index).disabled, "level %d is locked" % (index + 1))
	_hud.level_pressed.emit(3)
	check(_hud.levels_open(), "a locked level does not start")
	check(not _scene.call(&"step", R), "nothing moves behind the sheet")
	_hud.pause_pressed.emit()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "the sheet's own button pauses")
	_shell.call(&"_on_resume_pressed")
	_hud.level_pressed.emit(0)
	check(not _hud.sheet_open())
	check(_shell.pause_button_shown)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	SceneHarness.close(_scene)


func test_the_board_drawn_is_the_level_picked() -> void:
	_open()
	var board := _start()
	check(_hud.visible)
	check_eq(_view.board_size(), Vector2i(board.level["width"], board.level["height"]))
	var squares := Array(board.level["crates"])
	squares.sort()
	check_eq(_view.crate_squares(), squares, "a crate stands where the level has one")
	check(_view.player_node().position.is_equal_approx(_view.spot(board.player())))
	var labels := _hud.find_children("*", "Label", true, false)
	check_eq((labels[0] as Label).text, "1  ·  %s" % board.level["name"])
	check_eq((labels[1] as Label).text, "Moves: 0")
	check_eq((labels[2] as Label).text, "Three stars: %d" % board.level["par"])
	check(_hud.undo_button().disabled, "nothing to undo yet")
	SceneHarness.close(_scene)


func test_swipes_arrows_and_keys_all_step() -> void:
	_open()
	var board := _start()
	var from := board.player()
	_touch(Vector2(600, 400), true)
	_drag(Vector2(610, 402))
	check_eq(board.player(), from, "not far enough to count")
	_drag(Vector2(600, 460))
	check_eq(board.player(), from + D, "a swipe down steps down")
	_drag(Vector2(600, 560))
	check_eq(board.moves, 1, "one step for each touch")
	_touch(Vector2(600, 560), false)
	_hud.arrow_button(U).pressed.emit()
	check_eq(board.player(), from, "an arrow button steps too")
	var key := InputEventAction.new()
	key.action = &"ui_left"
	key.pressed = true
	_scene.call(&"_unhandled_input", key)
	check_eq(board.player(), from + L, "and so does an arrow key")
	check_eq(board.moves, 3)
	check_eq((_hud.find_children("*", "Label", true, false)[1] as Label).text, "Moves: 3")
	check(_hud.arrow_button(Vector2i.ZERO) == null)
	SceneHarness.close(_scene)


func test_a_step_into_a_wall_is_refused_and_not_counted() -> void:
	_open()
	var board := _start()
	var taken := 0
	for attempt in 12:
		taken += 1 if _scene.call(&"step", U) else 0
	check(taken < 12, "the wall was reached")
	check_eq(board.moves, taken)
	SceneHarness.close(_scene)


func test_a_push_moves_the_crate_on_the_screen_and_undo_brings_it_back() -> void:
	_open()
	var board := _start()
	var before := _view.crate_squares()
	check_eq(_walk("R"), 1, "the first level begins with a push to the right")
	check_eq(board.pushes, 1)
	check(_view.crate_squares() != before, "the crate drawn has moved")
	check(not _hud.undo_button().disabled)
	_hud.undo_pressed.emit()
	check_eq(board.moves, 0)
	check_eq(_view.crate_squares(), before, "and is back where it was")
	check(_view.player_node().position.is_equal_approx(_view.spot(board.player())))
	check(not _scene.call(&"undo"), "there is nothing more to take back")
	SceneHarness.close(_scene)


func test_solving_a_level_wins_stars_and_opens_the_next() -> void:
	_open()
	var board := _start()
	_solve()
	check(board.is_solved())
	check(not _hud.end_open(), "the board is looked at for a moment first")
	check(not _scene.call(&"step", L), "and nothing more moves")
	_play(1.0)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Level solved")
	check_eq(_hud.end_stars(), 3)
	check(_hud.end_text().contains("Solved in 2 moves."), _hud.end_text())
	check(not _hud.end_text().contains("Three stars"), "nothing to add when three were won")
	check(_hud.next_button().visible)
	check_eq(_progress().stars(board.level["id"]), 3)
	check(_progress().is_open(1))
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	_play(2.0)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and it is said once")
	_hud.next_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_board().level_index, 1, "Next level goes to the second")
	check_eq(_view.board_size().y, int(_board().level["height"]), "and its board is drawn")
	SceneHarness.close(_scene)


func test_more_moves_than_par_win_fewer_stars_and_say_what_three_take() -> void:
	_open()
	var board := _start()
	check_eq(_walk("DUDUDU"), 6, "six steps that go nowhere")
	_solve()
	_play(1.0)
	check_eq(board.moves, 8)
	check_eq(_hud.end_stars(), 1)
	check(_hud.end_text().contains("Solved in 8 moves."), _hud.end_text())
	check(_hud.end_text().contains("Three stars takes 4 moves or fewer."), _hud.end_text())
	_hud.again_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_board().moves, 0, "Try again is the same level afresh")
	check_eq(_board().level_index, 0)
	_solve()
	_play(1.0)
	check_eq(_progress().stars(board.level["id"]), 3, "and a better go is kept")
	SceneHarness.close(_scene)


func test_every_level_can_be_played_to_its_end_through_the_scene() -> void:
	_open()
	_scene.call(&"debug_fresh")
	var content: PushDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for index in content.levels.size():
		_scene.call(&"start_level", index)
		_solve()
		_play(1.0)
		check_eq(_hud.end_stars(), 3, "level %d" % (index + 1))
		check_eq(_hud.next_button().visible, index < content.levels.size() - 1)
		check_eq(_view.crate_squares().size(), _board().crates().size(), "crates drawn as they are")
		var filled := 0
		for at: int in _board().level["holes"]:
			filled += 1 if _board().is_filled(PushDefinitions.place(_board().level, at)) else 0
		check_eq(_view.sunk_count(), filled, "and the ones in holes too")
	check(_hud.end_text().contains("That was the last level."), _hud.end_text())
	SceneHarness.close(_scene)


func test_the_small_buttons_start_again_and_open_the_list() -> void:
	_open()
	_start()
	_walk("R")
	_hud.again_pressed.emit()
	check_eq(_board().moves, 0, "Start again is a fresh go at the level")
	_hud.levels_pressed.emit()
	check(_hud.levels_open())
	SceneHarness.close(_scene)


func test_continue_goes_back_to_the_list_and_a_new_game_forgets_the_stars() -> void:
	_open()
	check(not SceneHarness.peek(_shell, &"_can_continue"), "nothing to continue at first")
	var board := _start()
	_solve()
	_play(1.0)
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"), "with a level solved there is")
	check(not _hud.sheet_open() and not _hud.visible)
	check_eq(_board().level_index, 1, "the next level lies behind the menu")
	_shell.start_playing()
	_shell.continue_requested.emit()
	check(_hud.levels_open())
	check(not _hud.level_button(1).disabled)
	check_eq(_progress().stars(board.level["id"]), 3)
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq(_progress().cleared(), 0, "a new game forgets them")
	check(_hud.level_button(1).disabled)
	SceneHarness.close(_scene)


func test_tips_teach_moving_pushing_and_undo() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.level_pressed.emit(0)
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"move")
	_walk("D")
	_play(0.1)
	check_eq(coach.showing(), &"push")
	_walk("UR")
	_play(0.1)
	check_eq(coach.showing(), &"undo")
	_hud.undo_pressed.emit()
	_play(0.1)
	check_eq(coach.showing(), &"", "ice and holes wait for a level that has them")
	check_eq(_app.tips.pending(), [&"ice", &"hole"] as Array[StringName])
	SceneHarness.close(_scene)


func test_ice_and_holes_are_taught_where_they_first_appear() -> void:
	_open()
	_scene.call(&"debug_fresh")
	var content: PushDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for index in content.levels.size():
		_scene.call(&"start_level", index)
		_solve()
		_play(1.0)
	check(
		_app.tips.pending().is_empty(), "every tip was done on the way: %s" % [_app.tips.pending()]
	)
	SceneHarness.close(_scene)


func test_the_sheets_can_be_shown_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_won", 5)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Level solved")
	_scene.call(&"debug_levels")
	check(_hud.levels_open())
	check(not _hud.level_button(5).disabled and _hud.level_button(7).disabled)
	_scene.call(&"debug_level", 11)
	check_eq(_board().level_index, 11)
	check(_board().moves > 5 and not _board().is_solved(), "part of the way through")
	check_eq(_view.crate_squares().size(), _board().crates().size())
	SceneHarness.close(_scene)


func test_reduced_motion_puts_things_in_place_and_skips_the_wait() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	var board := _start()
	_walk("R")
	check(_view.player_node().position.is_equal_approx(_view.spot(board.player())))
	_walk("R")
	_play(0.1)
	check(_hud.end_open(), "the sheet comes at once")
	SceneHarness.close(_scene)


func test_the_camera_stands_back_for_a_bigger_board() -> void:
	_open()
	_scene.call(&"debug_fresh")
	var camera: Camera3D = _scene.get_node("Camera")
	var near := camera.position.length()
	var content: PushDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_scene.call(&"start_level", content.levels.size() - 1)
	check(camera.position.length() > near, "the last board is bigger than the first")
	SceneHarness.close(_scene)


func test_the_menus_buttons_click() -> void:
	_open()
	var heard: Array[StringName] = []
	(_scene.get_node("Feel") as Feel).cued.connect(
		func(sound_name: StringName) -> void: heard.append(sound_name)
	)
	var pressed := 0
	for node in _shell.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.is_visible_in_tree() and not button.disabled and button.text == "Settings":
			button.pressed.emit()
			pressed += 1
	check_eq(pressed, 1, "the menu has a Settings button to press")
	check_eq(heard.count(SoundKit.TAP), 1, "and pressing it is heard: %s" % [heard])
	SceneHarness.close(_scene)


func test_the_player_can_ask_for_larger_text() -> void:
	_open()
	var window := _scene.get_window()
	check(_app.settings.keys().has(TextSize.KEY), "the settings offer a text size")
	check(_app.settings.set_value(TextSize.KEY, TextSize.LARGEST))
	check_near(window.content_scale_factor, TextSize.factor(TextSize.LARGEST), 1e-6)
	check(_app.settings.set_value(TextSize.KEY, TextSize.STANDARD))
	check_near(window.content_scale_factor, 1.0, 1e-6, "and can be put back")
	SceneHarness.close(_scene)


func test_the_game_has_music_and_a_volume_for_it() -> void:
	_open()
	var feel: Feel = _scene.get_node("Feel")
	check_eq(feel.music, MusicKit.CALM, "the game asks for its tune")
	check(_app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	SceneHarness.close(_scene)


func test_a_debug_build_can_be_opened_straight_into_a_level() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_level:6"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_board().level_index, 6)
	SceneHarness.close(_scene)
