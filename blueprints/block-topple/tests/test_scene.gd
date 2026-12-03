extends TestCase
## The scene itself, played through its drags, its buttons and the signals
## its shell sends. Most of it needs no physics: what the physics would
## report is reported by hand. The last tests throw real balls and wait.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]

var _scene: Node
var _hud: ToppleHud
var _shell: AppShell
var _app: GameApp
var _world: ToppleWorld
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open() -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_world = _scene.get_node("World")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


## Presses New game, and the first level on the list that opens.
func _start() -> ToppleRound:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.level_pressed.emit(0)
	return _round()


func _round() -> ToppleRound:
	return SceneHarness.peek(_scene, &"_round")


func _progress() -> LevelProgress:
	return SceneHarness.peek(_scene, &"_progress")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


func _touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


func _drag(at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = at
	_scene.call(&"_unhandled_input", event)


## Throws a ball and reports by hand what the physics would: these blocks
## fell, and everything came to rest.
func _throw_and_fell(pieces: Array) -> void:
	check(_scene.call(&"throw_ball", 0.0, 0.5), "the throw was taken")
	for piece: int in pieces:
		_world.piece_fell.emit(piece)
	_world.came_to_rest.emit()


## The places of a level's blocks that have this role.
func _with_role(role: ToppleDefinitions.Role) -> Array:
	var found: Array = []
	var pieces: Array = _round().level["pieces"]
	for index in pieces.size():
		if pieces[index]["role"] == role:
			found.append(index)
	return found


func test_a_level_stands_behind_the_menu() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check(_world.piece_count() > 2, "blocks stand on the table")
	check(not _scene.call(&"throw_ball", 0.0, 0.5), "and no ball can be thrown at them")
	check_eq(_round().balls_thrown(), 0)
	SceneHarness.close(_scene)


func test_a_new_game_opens_the_list_with_only_the_first_level_open() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.levels_open())
	check(not _shell.pause_button_shown, "the sheet covers the corner, so the shell's button goes")
	var content: ToppleDefinitions = SceneHarness.peek(_scene, &"_definitions")
	check(not _hud.level_button(0).disabled)
	for index in range(1, content.levels.size()):
		check(_hud.level_button(index).disabled, "level %d is locked" % (index + 1))
	check(_hud.level_button(content.levels.size()) == null)
	_hud.level_pressed.emit(3)
	check(_hud.levels_open(), "a locked level does not start")
	check(not _scene.call(&"throw_ball", 0.0, 0.5), "nothing is thrown behind the sheet")
	_hud.pause_pressed.emit()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "the sheet's own button pauses")
	_shell.call(&"_on_resume_pressed")
	_hud.level_pressed.emit(0)
	check(not _hud.sheet_open())
	check(_shell.pause_button_shown)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	SceneHarness.close(_scene)


func test_the_level_on_the_table_is_the_one_picked() -> void:
	_open()
	var played := _start()
	check(_hud.visible)
	check_eq(played.level_index, 0)
	check_eq(_world.piece_count(), (played.level["pieces"] as Array).size())
	var first: Vector3 = played.level["pieces"][0]["at"]
	check(_world.piece(0).position.is_equal_approx(first), "each block where the level says")
	var labels := _hud.find_children("*", "Label", true, false)
	check_eq((labels[0] as Label).text, "1  ·  %s" % played.level["name"])
	check_eq((labels[1] as Label).text, "Balls: %d" % played.balls_left)
	check_eq((labels[2] as Label).text, "Gold left: %d" % played.gold_left)
	SceneHarness.close(_scene)


func test_a_drag_down_aims_and_letting_go_throws() -> void:
	_open()
	var played := _start()
	_touch(Vector2(640, 300), true)
	check(not _world.aim_shown())
	_drag(Vector2(640, 310))
	check(not _world.aim_shown(), "too short a pull to count")
	_drag(Vector2(600, 430))
	check(_world.aim_shown(), "dots show where the ball would go")
	check(_world.ball() == null)
	_touch(Vector2(600, 430), false)
	check_eq(played.balls_thrown(), 1)
	check(_world.ball() != null, "a ball is in the air")
	check(_world.ball().linear_velocity.x > 0.0, "pulled left, it goes right")
	check(_world.is_moving())
	check(not _world.aim_shown())
	var last: Dictionary = played.events.recent().back()
	check_near(last["power"], 130.0 / (720.0 * 0.36), 0.001)
	_touch(Vector2(640, 300), true)
	_touch(Vector2(640, 500), false)
	check_eq(played.balls_thrown(), 1, "no second ball while the first is played out")
	SceneHarness.close(_scene)


func test_a_touch_let_go_where_it_began_throws_nothing() -> void:
	_open()
	var played := _start()
	_touch(Vector2(640, 300), true)
	_drag(Vector2(640, 420))
	_drag(Vector2(640, 305))
	check(not _world.aim_shown(), "pulled back and then let out again")
	_touch(Vector2(640, 305), false)
	check_eq(played.balls_thrown(), 0)
	_drag(Vector2(640, 600))
	check(not _world.aim_shown(), "a drag with no touch before it aims nothing")
	SceneHarness.close(_scene)


func test_knocking_off_the_gold_clears_the_level_and_opens_the_next() -> void:
	_open()
	var played := _start()
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	check_eq(played.state, ToppleRound.State.WON)
	check(not _hud.end_open(), "the table is looked at for a moment first")
	_play(1.0)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Level cleared")
	check(_hud.end_text().contains("Cleared with 1 ball."), _hud.end_text())
	check(_hud.next_button().visible)
	check_eq(_progress().stars(played.level["id"]), 3)
	check(_progress().is_open(1))
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	_play(2.0)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and it is said once")
	_hud.next_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_round().level_index, 1, "Next level goes to the second")
	check_eq(_round().balls_thrown(), 0)
	SceneHarness.close(_scene)


func test_more_balls_than_par_win_fewer_stars_and_say_what_three_take() -> void:
	_open()
	var played := _start()
	_throw_and_fell([])
	check_eq(played.state, ToppleRound.State.AIMING, "a miss leaves another throw")
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	_play(1.0)
	check_eq(_progress().stars(played.level["id"]), 2)
	check(_hud.end_text().contains("Cleared with 2 balls."), _hud.end_text())
	check(_hud.end_text().contains("Three stars takes 1 ball."), _hud.end_text())
	_hud.again_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_round().level_index, 0, "Try again is the same level")
	check_eq(_round().balls_thrown(), 0)
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	_play(1.0)
	check_eq(_progress().stars(played.level["id"]), 3, "and a better go is kept")
	SceneHarness.close(_scene)


func test_running_out_of_balls_loses_the_level() -> void:
	_open()
	var played := _start()
	for ball in int(played.level["balls"]):
		_throw_and_fell([])
	check_eq(played.state, ToppleRound.State.LOST)
	_play(1.0)
	check_eq(_hud.end_title(), "Out of balls")
	check(_hud.end_text().contains("1 gold left"), _hud.end_text())
	check(not _hud.next_button().visible)
	check_eq(_progress().cleared(), 0)
	_hud.levels_pressed.emit()
	check(_hud.levels_open() and not _hud.end_open(), "Levels goes back to the list")
	check(_hud.level_button(1).disabled)
	SceneHarness.close(_scene)


func test_a_blue_block_falling_loses_the_level() -> void:
	_open()
	_scene.call(&"debug_level", 0)
	var content: ToppleDefinitions = SceneHarness.peek(_scene, &"_definitions")
	var with_blue := -1
	for index in content.levels.size():
		if content.count(content.levels[index], ToppleDefinitions.Role.KEEP) > 0 and with_blue < 0:
			with_blue = index
	check(with_blue > 0, "a level after the first has a blue block")
	_scene.call(&"start_level", with_blue)
	_throw_and_fell(
		_with_role(ToppleDefinitions.Role.GOLD) + _with_role(ToppleDefinitions.Role.KEEP)
	)
	_play(1.0)
	check_eq(_hud.end_title(), "A blue block fell")
	check_eq(_hud.end_text(), "Blue blocks have to stay on the table.")
	SceneHarness.close(_scene)


func test_the_last_level_says_so_and_offers_no_next() -> void:
	_open()
	_scene.call(&"debug_level", 0)
	var content: ToppleDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_scene.call(&"start_level", content.levels.size() - 1)
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	_play(1.0)
	check(_hud.end_text().contains("That was the last level."), _hud.end_text())
	check(not _hud.next_button().visible)
	SceneHarness.close(_scene)


func test_the_small_buttons_start_again_and_open_the_list() -> void:
	_open()
	var played := _start()
	_throw_and_fell([])
	check_eq(played.balls_thrown(), 1)
	_hud.again_pressed.emit()
	check_eq(_round().balls_thrown(), 0, "Start again is a fresh go at the level")
	check(_world.ball() == null)
	_hud.levels_pressed.emit()
	check(_hud.levels_open())
	SceneHarness.close(_scene)


func test_continue_goes_back_to_the_list_and_a_new_game_forgets_the_stars() -> void:
	_open()
	check(not SceneHarness.peek(_shell, &"_can_continue"), "nothing to continue at first")
	var played := _start()
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	_play(1.0)
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"), "with a level cleared there is")
	check(not _hud.sheet_open() and not _hud.visible)
	check_eq(_round().level_index, 1, "the next level stands behind the menu")
	_shell.start_playing()
	_shell.continue_requested.emit()
	check(_hud.levels_open())
	check(not _hud.level_button(1).disabled)
	check_eq(_progress().stars(played.level["id"]), 3)
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq(_progress().cleared(), 0, "a new game forgets them")
	check(_hud.level_button(1).disabled)
	SceneHarness.close(_scene)


func test_tips_teach_the_throw_and_the_gold() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	_start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"throw")
	_throw_and_fell([])
	_play(0.1)
	check_eq(coach.showing(), &"gold")
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	check(not _app.tips.pending().has(&"gold"))
	check(_app.tips.pending().has(&"keep"), "the blue blocks wait for a level that has one")
	_play(0.1)
	check_eq(coach.showing(), &"", "and nothing is pointed at once the level is over")
	SceneHarness.close(_scene)


func test_the_sheets_can_be_shown_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_won")
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Level cleared")
	_scene.call(&"debug_levels")
	check(_hud.levels_open())
	check(not _hud.level_button(5).disabled and _hud.level_button(7).disabled)
	_scene.call(&"debug_level", 4)
	check_eq(_round().level_index, 4)
	check(_world.aim_shown())
	_scene.call(&"debug_throw", 2)
	check(_world.ball() != null)
	SceneHarness.close(_scene)


func test_reduced_motion_stills_the_bursts_and_skips_the_wait() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_world.still)
	_start()
	_throw_and_fell(_with_role(ToppleDefinitions.Role.GOLD))
	_play(0.1)
	check(_hud.end_open(), "the sheet comes at once")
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
	check_eq(feel.music, MusicKit.PLAYFUL, "the game asks for its tune")
	check(_app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	SceneHarness.close(_scene)


func test_a_debug_build_can_be_opened_straight_into_a_level() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_level:6"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_round().level_index, 6)
	SceneHarness.close(_scene)


func test_a_wide_phone_sees_as_much_of_the_table() -> void:
	_open()
	var camera: Camera3D = _scene.get_node("Camera")
	check_near(camera.fov, 42.0, 0.01, "the screen the camera was aimed for")
	SceneHarness.close(_scene)


func test_a_real_ball_knocks_the_gold_off_the_first_level() -> void:
	_open()
	var played := _start()
	var throw: Vector2 = played.level["solution"][0]
	check(_scene.call(&"throw_ball", throw.x, throw.y))
	for wait in 60:
		if not _world.is_moving():
			break
		await SceneHarness.simulate(0.25, ToppleBench.SPEED)
	check(not _world.is_moving(), "everything came to rest")
	check_eq(played.state, ToppleRound.State.WON, "and the scene heard the gold fall")
	check(_world.ball() == null, "the ball is taken away")
	_play(1.0)
	check(_hud.end_open())
	SceneHarness.close(_scene)
