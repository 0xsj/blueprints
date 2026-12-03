extends TestCase
## The scene itself, played through its swipes, its touches and the signals
## its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]

var _scene: Node
var _hud: RunnerHud
var _shell: AppShell
var _app: GameApp
var _view: RunnerView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open() -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Track")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


## Presses New game, and Run on the sheet that opens.
func _start_run() -> RunnerRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.run_pressed.emit()
	return _run()


func _run() -> RunnerRun:
	return SceneHarness.peek(_scene, &"_run")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app, _view], seconds)


func _touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


func _drag(at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = at
	_scene.call(&"_unhandled_input", event)


func test_a_track_is_drawn_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check(_view.row_count() > 5, "rows of track are drawn")
	check(_view.piece_count() > 3, "with things standing on them")
	_play(1.0)
	check_near(_run().distance, 0.0, 1e-9, "the run waits for the player")
	check(not _scene.call(&"act", SwipeReader.LEFT), "and takes no swipes")
	SceneHarness.close(_scene)


func test_swipes_steer_jump_and_slide() -> void:
	_open()
	var run := _start_run()
	check(_hud.visible)
	check_eq(run.lane, 1)
	check(_scene.call(&"act", SwipeReader.LEFT))
	check_eq(run.lane, 0)
	check(not _scene.call(&"act", SwipeReader.LEFT), "there is no lane beyond the edge")
	check(_scene.call(&"act", SwipeReader.RIGHT))
	check_eq(run.lane, 1)
	check(_scene.call(&"act", SwipeReader.UP))
	check(run.is_airborne())
	check(_scene.call(&"act", SwipeReader.DOWN))
	check(run.is_sliding() and not run.is_airborne())
	SceneHarness.close(_scene)


func test_a_finger_dragged_across_the_screen_is_a_swipe() -> void:
	_open()
	var run := _start_run()
	_touch(Vector2(600, 400), true)
	_drag(Vector2(610, 400))
	check_eq(run.lane, 1, "not far enough to count")
	_drag(Vector2(700, 405))
	check_eq(run.lane, 2)
	_drag(Vector2(800, 405))
	check_eq(run.lane, 2, "one swipe for each touch")
	_touch(Vector2(800, 405), false)
	_touch(Vector2(600, 400), true)
	_touch(Vector2(600, 320), false)
	check(run.is_airborne(), "a quick flick up is a jump")
	SceneHarness.close(_scene)


func test_the_runner_runs_and_the_screen_follows() -> void:
	_open()
	var run := _start_run()
	_play(2.0)
	check(run.distance > 15.0, "two seconds of running: %s m" % run.distance)
	check_eq(run.tick, 120, "a tick for every sixtieth of a second")
	check(_view.row_count() > 5)
	var score := (_hud.find_children("*", "Label", true, false)[0] as Label).text
	check_eq(score, str(run.score()), "the score on screen is the run's")
	SceneHarness.close(_scene)


func test_a_run_nobody_steers_ends_in_the_results() -> void:
	_open()
	var run := _start_run()
	_play(40.0)
	check(run.is_over, "something was in the way")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	var metres := int(run.distance)
	check(_shell.results_text().contains("Score %d" % run.score()), _shell.results_text())
	check(_shell.results_text().contains("You ran %d m" % metres), _shell.results_text())
	check_eq(_events.count(GameApp.GAME_STARTED), 1, "the start was reported once")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and so was the end")
	check_eq(_app.bests.best(&"score", -1), run.score(), "the score is kept as the best")
	check_eq(_app.bests.best(&"distance", -1), metres, "and so is the distance")
	check(not _shell.results_text().contains("best"), "a first score is compared with nothing")
	var stopped := run.tick
	_play(1.0)
	check_eq(_run().tick, stopped, "nothing goes on behind the results")
	SceneHarness.close(_scene)


func test_the_wreck_is_looked_at_for_a_moment_before_the_results() -> void:
	_open()
	var run := _start_run()
	for frame in 60 * 40:
		_play(1.0 / 60.0)
		if run.is_over:
			break
	check(run.is_over)
	check_eq(_shell.flow.screen, ShellFlow.Screen.PLAYING, "not covered at once")
	_play(1.0)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	SceneHarness.close(_scene)


func test_playing_again_starts_a_new_run() -> void:
	_open()
	var first := _start_run()
	_play(40.0)
	check(first.is_over)
	_shell.play_again_requested.emit()
	_shell.start_playing()
	check(_hud.ready_open(), "playing again begins at the sheet between runs")
	_hud.run_pressed.emit()
	var second := _run()
	check(second != first, "a new run")
	check_eq(second.tick, 0)
	check(not second.is_over)
	_play(1.0)
	check(_run().distance > 5.0, "which runs")
	check_eq(_events.count(GameApp.GAME_STARTED), 2)
	SceneHarness.close(_scene)


func test_a_run_cannot_be_continued_from_the_menu() -> void:
	_open()
	var run := _start_run()
	_play(1.0)
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(_run() != run, "a fresh track is behind the menu")
	check_eq(_run().tick, 0)
	var offered := false
	for node in _shell.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		offered = offered or (button.is_visible_in_tree() and button.text == "Continue")
	check(not offered, "the menu offers no Continue")
	SceneHarness.close(_scene)


func test_pausing_stops_the_run() -> void:
	_open()
	var run := _start_run()
	_play(1.0)
	_shell.pause()
	var paused_at := run.tick
	_play(2.0)
	check_eq(run.tick, paused_at)
	SceneHarness.close(_scene)


func test_the_results_say_how_a_score_compares_with_the_best() -> void:
	_open()
	_app.bests.submit(&"score", 1000000)
	_start_run()
	_play(40.0)
	check(_shell.results_text().contains("Your best is 1000000"), _shell.results_text())
	check(not _events.has(GameApp.NEW_BEST))
	SceneHarness.close(_scene)

	_open()
	_app.bests.submit(&"score", 1)
	var run := _start_run()
	_play(40.0)
	check(_shell.results_text().contains("New best! It was 1"), _shell.results_text())
	check_eq(_app.bests.best(&"score"), run.score())
	check(_events.has(GameApp.NEW_BEST), "and the app reports it")
	SceneHarness.close(_scene)


func test_tips_walk_through_the_three_swipes() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_start_run()
	_play(0.1)
	check_eq(coach.showing(), &"steer")
	_scene.call(&"act", SwipeReader.RIGHT)
	_play(0.1)
	check_eq(coach.showing(), &"jump")
	_scene.call(&"act", SwipeReader.UP)
	_play(0.1)
	check_eq(coach.showing(), &"slide")
	_scene.call(&"act", SwipeReader.DOWN)
	_play(0.1)
	check(_app.tips.pending().is_empty(), "all three are done")
	check_eq(coach.showing(), &"")
	SceneHarness.close(_scene)


func test_a_swipe_made_early_is_not_taught_later() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_start_run()
	_play(0.1)
	_scene.call(&"act", SwipeReader.UP)
	_play(0.1)
	check_eq(coach.showing(), &"steer", "the first tip is still the one showing")
	_scene.call(&"act", SwipeReader.LEFT)
	_play(0.1)
	check_eq(coach.showing(), &"slide", "and the jump is not explained to one who has jumped")
	SceneHarness.close(_scene)


func test_the_pilot_can_play_for_a_capture_and_pickups_show_their_bars() -> void:
	_open()
	_scene.call(&"debug_run", 300)
	var run := _run()
	check(not run.is_over)
	check(run.distance > 40.0)
	check_eq(_hud.pickup_shown(&"shield"), -1.0, "no bar without a shield")
	var held := false
	for second in 120:
		_play(1.0)
		if run.shield_seconds() > 0.0 or run.magnet_seconds() > 0.0:
			held = true
			break
	check(held and not run.is_over, "the pilot went on playing and picked something up")
	var which := &"shield" if run.shield_seconds() > 0.0 else &"magnet"
	check(_hud.pickup_shown(which) > 0.5, "its bar is showing, nearly full")
	SceneHarness.close(_scene)


func test_the_results_can_be_shown_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_finish")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	check(_run().is_over)
	SceneHarness.close(_scene)


func test_reduced_motion_stills_the_view() -> void:
	_open()
	check(not _view.still)
	check(_app.settings.set_value(Feel.REDUCED_MOTION, true))
	check(_view.still)
	var run := _start_run()
	for frame in 60 * 40:
		_play(1.0 / 60.0)
		if run.is_over:
			break
	_play(1.0 / 60.0)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS, "and the results come at once")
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
	check_eq(feel.music, MusicKit.BRIGHT, "the game asks for its tune")
	check(_app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	SceneHarness.close(_scene)


func test_a_debug_build_can_be_opened_straight_into_a_run() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_run:120"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_run().tick, 120)
	SceneHarness.close(_scene)


func test_a_run_waits_on_the_sheet_until_run_is_pressed() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.ready_open())
	check(not _shell.pause_button_shown, "the sheet covers the corner, so the shell's button goes")
	_play(1.0)
	check_eq(_run().tick, 0, "nothing runs behind the sheet")
	check(not _scene.call(&"act", SwipeReader.LEFT), "and no swipe is taken")
	check_eq(_events.count(GameApp.GAME_STARTED), 0)
	_hud.pause_pressed.emit()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "the sheet's own button pauses")
	_shell.call(&"_on_resume_pressed")
	_hud.run_pressed.emit()
	check(not _hud.ready_open())
	check(_shell.pause_button_shown)
	_play(1.0)
	check(_run().tick > 0)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	SceneHarness.close(_scene)


func test_coins_are_banked_and_buy_upgrades() -> void:
	_open()
	var progress: RunnerProgress = SceneHarness.peek(_scene, &"_progress")
	check_eq(progress.bank, 0)
	_scene.call(&"debug_run", 60 * 20)
	var earned := _run().coins
	check(earned > 0, "the pilot picked up coins")
	_scene.call(&"_finish")
	check_eq(progress.bank, earned, "the run's coins went to the bank")
	check(_shell.results_text().contains("%d coins in the bank." % earned), _shell.results_text())

	progress.deposit(100)
	_shell.play_again_requested.emit()
	_shell.start_playing()
	var first := progress.definitions.upgrade_ids[0]
	var dear := progress.definitions.upgrade_ids[2]
	check(not _hud.buy_button(first).disabled, "what can be afforded can be bought")
	var bank := progress.bank
	_hud.buy_button(first).pressed.emit()
	check_eq(progress.level(first), 1)
	check(_hud.buy_button(first).is_inside_tree(), "the sheet is built again around the press")
	check_eq(progress.bank, bank - 40)
	check(_events.has(&"upgrade_bought"))
	check(_hud.ready_open(), "the sheet stays up, showing the new level")
	while progress.buy(dear).is_ok():
		pass
	_hud.open_ready(progress)
	check(_hud.buy_button(dear).disabled, "what cannot be afforded, or is full, is greyed")
	_hud.run_pressed.emit()
	check(_run().shield_length() > progress.definitions.shield_seconds, "and the run has it")
	SceneHarness.close(_scene)
