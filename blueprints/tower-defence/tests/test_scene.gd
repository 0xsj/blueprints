extends TestCase
## The scene itself, played through its taps, its buttons and the signals
## its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]
const TPS := DefenceGame.TICKS_PER_SECOND

var _scene: Node
var _hud: DefenceHud
var _shell: AppShell
var _app: GameApp
var _view: DefenceView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open() -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Map")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


## Presses New game, and the first level on the list that opens.
func _start() -> DefenceGame:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.level_pressed.emit(0)
	return _game()


func _game() -> DefenceGame:
	return SceneHarness.peek(_scene, &"_game")


func _progress() -> LevelProgress:
	return SceneHarness.peek(_scene, &"_progress")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## A square a tower could go on, beside the path.
func _free() -> Vector2i:
	return _scene.call(&"_free_square")


func _label(index: int) -> String:
	return (_hud.find_children("*", "Label", true, false)[index] as Label).text


func test_a_map_lies_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check_eq(_view.map_size(), Vector2i(_game().level["width"], _game().level["height"]))
	check(not _scene.call(&"start_wave"), "no wave can be sent from the menu")
	_play(2.0)
	check_eq(_game().tick, 0)
	SceneHarness.close(_scene)


func test_a_new_game_opens_the_list_with_only_the_first_level_open() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.levels_open())
	check(not _shell.pause_button_shown, "the sheet covers the corner, so the shell's button goes")
	var content: DefenceDefinitions = SceneHarness.peek(_scene, &"_definitions")
	check(not _hud.level_button(0).disabled)
	for index in range(1, content.levels.size()):
		check(_hud.level_button(index).disabled, "level %d is locked" % (index + 1))
	_play(1.0)
	check_eq(_game().tick, 0, "nothing runs behind the sheet")
	_hud.pause_pressed.emit()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "the sheet's own button pauses")
	_shell.call(&"_on_resume_pressed")
	_hud.level_pressed.emit(0)
	check(not _hud.sheet_open())
	check(_shell.pause_button_shown)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check_eq(_label(0), "1  ·  %s" % _game().level["name"])
	check_eq(_label(1), "Gold: %d" % _game().level["gold"])
	check_eq(_label(2), "Lives: %d" % _game().level["lives"])
	check_eq(_label(3), "Wave 0 of %d" % _game().wave_count())
	SceneHarness.close(_scene)


func test_choosing_free_ground_offers_the_towers_and_one_can_be_built() -> void:
	_open()
	var game := _start()
	check(not _hud.build_shown() and not _view.selection_shown())
	var at := _free()
	_scene.call(&"choose", at)
	check(_hud.build_shown(), "the towers are on offer")
	check(_view.selection_shown())
	check(_view.reach_shown() > 1.0, "with a ring for how far one reaches")
	var arrow := _hud.build_button(&"arrow")
	check(arrow.text.contains("Arrow tower") and arrow.text.contains("50"), arrow.text)
	check(not arrow.disabled)
	var gold := game.gold
	arrow.pressed.emit()
	check_eq(game.tower_at(at)["kind"], &"arrow")
	check_eq(game.gold, gold - 50)
	check_eq(_view.tower_count(), 1, "and it is drawn")
	check(_hud.tower_shown() and not _hud.build_shown(), "the square now shows its tower")
	check_eq(_label(1), "Gold: %d" % game.gold)
	SceneHarness.close(_scene)


func test_what_cannot_be_afforded_is_greyed_and_not_built() -> void:
	_open()
	var game := _start()
	game.gold = 60
	_scene.call(&"_after_steps")
	_scene.call(&"choose", _free())
	check(not _hud.build_button(&"arrow").disabled)
	check(_hud.build_button(&"cannon").disabled, "90 gold is more than there is")
	check(not _scene.call(&"build", &"cannon"))
	check(game.tower_squares().is_empty())
	SceneHarness.close(_scene)


func test_choosing_the_path_or_a_rock_chooses_nothing() -> void:
	_open()
	var game := _start()
	_scene.call(&"choose", _free())
	check(_view.selection_shown())
	_scene.call(&"choose", game.level["path"][2])
	check(not _view.selection_shown() and not _hud.build_shown())
	check(not _scene.call(&"build", &"arrow"), "with nothing chosen nothing is built")
	_scene.call(&"choose", Vector2i(-3, 40))
	check(not _view.selection_shown(), "nor off the map")
	SceneHarness.close(_scene)


func test_a_tower_chosen_can_be_upgraded_and_sold() -> void:
	_open()
	var game := _start()
	var at := _free()
	_scene.call(&"choose", at)
	_scene.call(&"build", &"arrow")
	_scene.call(&"choose", Vector2i(0, 7))
	_scene.call(&"choose", at)
	check(_hud.tower_shown())
	check_eq(_hud.tower_title(), "Arrow tower  ·  level 1 of 3")
	check_eq(_hud.upgrade_button().text, "Upgrade  ·  40")
	check_eq(_hud.sell_button().text, "Sell  ·  35")
	check_near(_view.reach_shown(), game.tower_stats(at)["range"], 0.001)
	_hud.upgrade_pressed.emit()
	check_eq(game.tower_at(at)["level"], 1)
	check_eq(_hud.tower_title(), "Arrow tower  ·  level 2 of 3")
	game.gold = 0
	_scene.call(&"choose", at)
	check(_hud.upgrade_button().disabled, "no gold, no upgrade")
	game.gold = 500
	_hud.upgrade_pressed.emit()
	check_eq(_hud.upgrade_button().text, "Full")
	check(_hud.upgrade_button().disabled)
	_hud.sell_pressed.emit()
	check(game.tower_at(at).is_empty())
	check_eq(_view.tower_count(), 0)
	check(not _hud.tower_shown() and not _view.selection_shown(), "and nothing is chosen")
	SceneHarness.close(_scene)


func test_a_tap_on_the_map_chooses_the_square_under_it() -> void:
	_open()
	_start()
	var camera: Camera3D = _scene.get_node("Camera")
	var at := _free()
	var screen := camera.unproject_position(_view.spot(Vector2(at)))
	check_eq(_view.square_at(camera, screen), at, "a point on the screen finds its square")
	var press := InputEventScreenTouch.new()
	press.position = screen
	press.pressed = true
	_scene.call(&"_unhandled_input", press)
	var lift := InputEventScreenTouch.new()
	lift.position = screen + Vector2(3, 2)
	_scene.call(&"_unhandled_input", lift)
	check_eq(SceneHarness.peek(_scene, &"_selected"), at)
	check(_hud.build_shown())
	_scene.call(&"choose", Vector2i(-1, -1))
	_scene.call(&"_unhandled_input", press)
	lift.position = screen + Vector2(120, 0)
	_scene.call(&"_unhandled_input", lift)
	check(not _hud.build_shown(), "a drag is not a tap")
	SceneHarness.close(_scene)


func test_a_wave_is_sent_and_walks_the_path() -> void:
	_open()
	var game := _start()
	_play(1.0)
	check_eq(game.tick, TPS, "the clock runs while playing")
	check(game.enemies.is_empty(), "but nothing comes until a wave is sent")
	check(not _hud.start_button().disabled)
	_hud.start_pressed.emit()
	check_eq(game.waves_sent, 1)
	check(_hud.start_button().disabled, "one wave at a time")
	_play(3.0)
	check(game.enemies.size() >= 2)
	check_eq(_view.enemy_count(), game.enemies.size(), "every enemy is drawn")
	check_eq(_label(3), "Wave 1 of %d" % game.wave_count())
	SceneHarness.close(_scene)


func test_fast_plays_at_twice_the_speed() -> void:
	_open()
	var game := _start()
	_play(1.0)
	check_eq(game.tick, TPS)
	_hud.fast_pressed.emit()
	_play(1.0)
	check_eq(game.tick, TPS * 3)
	_hud.fast_pressed.emit()
	_play(1.0)
	check_eq(game.tick, TPS * 4, "and pressed again goes back")
	SceneHarness.close(_scene)


func test_a_level_nobody_defends_is_lost() -> void:
	_open()
	var game := _start()
	for wave in game.wave_count():
		_hud.start_pressed.emit()
		for second in 120:
			_play(1.0)
			if not game.wave_running() or game.is_over():
				break
		if game.is_over():
			break
	check(game.is_lost)
	_play(1.5)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "The keep fell")
	check_eq(_hud.end_stars(), 0)
	check(_hud.end_text().contains("It fell to wave"), _hud.end_text())
	check(not _hud.next_button().visible)
	check_eq(_progress().cleared(), 0)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	var tick := game.tick
	_play(2.0)
	check_eq(game.tick, tick, "nothing moves behind the sheet")
	_hud.again_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_game().tick, 0, "Try again is the level afresh")
	check_eq(_view.enemy_count(), 0)
	SceneHarness.close(_scene)


func test_holding_a_level_wins_stars_and_opens_the_next() -> void:
	_open()
	_scene.call(&"debug_won", 0)
	var game := _game()
	check(game.is_won)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Level held")
	check_eq(_hud.end_stars(), game.stars())
	var expected := "%d of %d lives left." % [game.lives, game.level["lives"]]
	check(_hud.end_text().contains(expected), _hud.end_text())
	check(_hud.next_button().visible)
	check_eq(_progress().stars(game.level["id"]), 3, "a level held keeps the most stars won on it")
	_hud.next_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_game().level_index, 1, "Next level goes to the second")
	check_eq(_view.tower_count(), 0, "with a clear map")
	SceneHarness.close(_scene)


func test_the_last_level_says_so_and_offers_no_next() -> void:
	_open()
	var content: DefenceDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_scene.call(&"debug_won", content.levels.size() - 1)
	check(_hud.end_text().contains("That was the last level."), _hud.end_text())
	check(not _hud.next_button().visible)
	SceneHarness.close(_scene)


func test_continue_goes_back_to_the_list_and_a_new_game_forgets_the_stars() -> void:
	_open()
	check(not SceneHarness.peek(_shell, &"_can_continue"), "nothing to continue at first")
	var game := _start()
	_scene.call(&"choose", _free())
	_scene.call(&"build", &"arrow")
	game.lives = 1000
	for wave in game.wave_count():
		_hud.start_pressed.emit()
		for second in 200:
			_play(1.0)
			if not game.wave_running():
				break
	check(game.is_won, "with lives enough, every wave passes")
	_play(1.5)
	check(_hud.end_open())
	_hud.levels_pressed.emit()
	check(_hud.levels_open() and not _hud.end_open())
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"), "with a level held there is")
	check_eq(_game().level_index, 1, "the next level lies behind the menu")
	_shell.start_playing()
	_shell.continue_requested.emit()
	check(not _hud.level_button(1).disabled)
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq(_progress().cleared(), 0, "a new game forgets them")
	check(_hud.level_button(1).disabled)
	SceneHarness.close(_scene)


func test_tips_walk_from_the_first_tower_to_the_first_wave() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	var game := _start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	check_eq(_app.tips.pending()[0], &"place")
	_scene.call(&"choose", _free())
	_play(0.1)
	check_eq(coach.showing(), &"build")
	_scene.call(&"build", &"arrow")
	_play(0.1)
	check_eq(coach.showing(), &"wave")
	_hud.start_pressed.emit()
	_play(0.1)
	check_eq(coach.showing(), &"", "nothing is pointed at while a wave is coming")
	check_eq(_app.tips.pending(), [&"tower"] as Array[StringName])
	_scene.call(&"choose", game.tower_squares()[0])
	check(_app.tips.pending().is_empty(), "choosing a tower is the last thing taught")
	SceneHarness.close(_scene)


func test_the_pilot_can_play_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_level", 1)
	var game := _game()
	check_eq(game.level_index, 1)
	check(game.tick >= TPS * 40)
	check(_view.tower_count() >= 3)
	check(_hud.tower_shown(), "a tower is chosen, to show its panel")
	var tick := game.tick
	_play(2.0)
	check(game.tick > tick, "and it goes on playing")
	_scene.call(&"debug_build", 0)
	check(_hud.build_shown())
	_scene.call(&"debug_lost")
	check_eq(_hud.end_title(), "The keep fell")
	_scene.call(&"debug_levels")
	check(_hud.levels_open())
	check(not _hud.level_button(3).disabled and _hud.level_button(4).disabled)
	SceneHarness.close(_scene)


func test_reduced_motion_stills_the_bursts_and_skips_the_wait() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	var game := _start()
	game.lives = 1
	_hud.start_pressed.emit()
	for second in 60:
		_play(1.0)
		if game.is_over():
			break
	_play(0.2)
	check(_hud.end_open(), "the sheet comes at once")
	SceneHarness.close(_scene)


func test_the_camera_shows_the_whole_map() -> void:
	_open()
	_start()
	var camera: Camera3D = _scene.get_node("Camera")
	var size := Vector2(_view.map_size())
	var screen := camera.get_viewport().get_visible_rect()
	for corner: Vector2 in [Vector2.ZERO, Vector2(size.x - 1, 0), size - Vector2.ONE]:
		var seen := camera.unproject_position(_view.spot(corner))
		check(screen.has_point(seen), "the square at %s is on the screen: %s" % [corner, seen])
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
	check_eq(feel.music, MusicKit.TENSE, "the game asks for its tune")
	check(_app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	SceneHarness.close(_scene)


func test_a_debug_build_can_be_opened_straight_into_a_level() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_build:3"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_game().level_index, 3)
	SceneHarness.close(_scene)
