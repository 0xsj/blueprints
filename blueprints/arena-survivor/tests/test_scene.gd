extends TestCase
## The scene itself, played through its touches, its buttons and the
## signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]
const TPS := SurvivorRun.TICKS_PER_SECOND

var _scene: Node
var _hud: SurvivorHud
var _shell: AppShell
var _app: GameApp
var _view: SurvivorView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open() -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Arena")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


func _start() -> SurvivorRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _run()


func _run() -> SurvivorRun:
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


func _label(index: int) -> String:
	return (_hud.find_children("*", "Label", true, false)[index] as Label).text


func test_the_arena_lies_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	_play(2.0)
	check_eq(_run().tick, 0, "the run waits for the player")
	check_eq(_view.enemy_count(), 0)
	SceneHarness.close(_scene)


func test_the_run_runs_and_the_screen_follows() -> void:
	_open()
	var run := _start()
	check(_hud.visible)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	_play(4.0)
	check_eq(run.tick, TPS * 4, "a tick for every thirtieth of a second")
	check(run.enemies.size() + run.kills >= 2, "enemies have come")
	check_eq(_view.enemy_count(), run.enemies.size(), "and each is drawn")
	check_eq(_view.bolt_count(), run.bolts.size())
	check_eq(_label(0), "Level 1")
	check_eq(_label(2), "2:56", "the time left")
	check_eq(_label(3), "Stopped: %d" % run.kills)
	SceneHarness.close(_scene)


func test_a_thumb_on_the_screen_moves_the_player() -> void:
	_open()
	var run := _start()
	_touch(Vector2(300, 500), true)
	_play(0.5)
	check_eq(run.position, Vector2.ZERO, "a touch alone moves nobody")
	_drag(Vector2(400, 500))
	_play(1.0)
	check(run.position.x > 4.0, "a full push to the right: %s" % run.position)
	check_near(run.position.y, 0.0, 0.001)
	check(_view.player_position().x > 3.0, "and the player drawn has followed")
	var camera: Camera3D = _scene.get_node("Camera")
	check(camera.position.x > 2.0, "and so has the camera")
	_drag(Vector2(300, 455))
	var before := run.position
	_play(1.0)
	check_near(run.position.x, before.x, 0.001)
	check_near(before.y - run.position.y, 2.5, 0.2, "half a push up the screen")
	_touch(Vector2(300, 455), false)
	before = run.position
	_play(1.0)
	check_eq(run.position, before, "and letting go stops them")
	SceneHarness.close(_scene)


func test_the_scene_can_be_steered_without_a_touch() -> void:
	_open()
	var run := _start()
	_scene.call(&"steer", Vector2.LEFT)
	_play(1.0)
	check(run.position.x < -4.0)
	SceneHarness.close(_scene)


func test_a_level_gained_stops_the_run_for_a_choice() -> void:
	_open()
	var run := _start()
	run.gems.append({"at": Vector2.ZERO, "xp": run.xp_needed()})
	_play(0.2)
	check(run.awaiting_choice())
	check(_hud.choices_open(), "the sheet is up")
	check(not _shell.pause_button_shown, "and covers the corner, so the pause button goes")
	check_eq(_label(0), "Level 2")
	var tick := run.tick
	_play(2.0)
	check_eq(run.tick, tick, "nothing moves behind it")
	var first := run.offers[0]
	var button := _hud.choice_button(0)
	var words := button.find_children("*", "Label", true, false)
	check((words[0] as Label).text.begins_with(first["name"]), (words[0] as Label).text)
	check_eq((words[1] as Label).text, first["description"])
	check(_hud.choice_button(3) == null)
	button.pressed.emit()
	check(not run.awaiting_choice())
	check(not _hud.choices_open())
	check(_shell.pause_button_shown)
	if first["kind"] == &"weapon":
		check_eq(run.weapon_level(first["id"]), first["level"])
	else:
		check_eq(run.passive_level(first["id"]), first["level"])
	_play(1.0)
	check(run.tick > tick, "and the run goes on")
	check(not _scene.call(&"choose", 0), "with nothing on offer nothing is taken")
	SceneHarness.close(_scene)


func test_two_levels_at_once_are_spent_by_two_presses() -> void:
	_open()
	var run := _start()
	run.gems.append({"at": Vector2.ZERO, "xp": run.xp_needed() + run.content.xp_for(2)})
	_play(0.2)
	check_eq(run.level, 3)
	_hud.choice_button(0).pressed.emit()
	check(run.awaiting_choice(), "a second choice follows the first")
	check(_hud.choices_open())
	check_eq(
		_hud.choice_button(0).get_parent().get_child_count(), run.offers.size(), "built afresh"
	)
	_hud.choice_button(0).pressed.emit()
	check(not run.awaiting_choice() and not _hud.choices_open())
	SceneHarness.close(_scene)


func test_a_weapon_on_offer_says_the_level_it_would_reach() -> void:
	_open()
	var run := _start()
	run.offers = [
		{"kind": &"weapon", "id": &"blades", "level": 1, "name": "Blades", "description": "x"}
	]
	_hud.open_choices(run)
	var words := _hud.choice_button(0).find_children("*", "Label", true, false)
	check_eq((words[0] as Label).text, "Blades  ·  level 1 of 5")
	run._owed = 1
	_scene.call(&"choose", 0)
	_play(0.2)
	check_eq(_view.blade_count(), 2, "and once taken its blades are drawn")
	SceneHarness.close(_scene)


func test_standing_still_ends_in_the_results() -> void:
	_open()
	var run := _start()
	for second in 120:
		_play(1.0)
		if run.awaiting_choice():
			_scene.call(&"choose", 0)
		if run.is_over():
			break
	check(run.is_lost, "the swarm got to them")
	check_eq(_shell.flow.screen, ShellFlow.Screen.PLAYING, "the arena is looked at for a moment")
	_play(1.2)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	var text := _shell.results_text()
	check(text.contains("You lasted 0:"), text)
	check(text.contains("of 3:00."), text)
	check(text.contains("Level %d, with %d stopped." % [run.level, run.kills]), text)
	check(text.contains("Arena 2026"), text)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	_play(2.0)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and it is said once")
	SceneHarness.close(_scene)


func test_playing_again_starts_a_new_run() -> void:
	_open()
	_scene.call(&"debug_finish", 0)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	_shell.play_again_requested.emit()
	_shell.start_playing()
	check_eq(_run().tick, 0)
	check_near(_run().health, _run().max_health)
	check_eq(_view.enemy_count(), 0, "with a clear arena")
	_play(1.0)
	check_eq(_run().tick, TPS)
	SceneHarness.close(_scene)


func test_a_run_cannot_be_continued_from_the_menu() -> void:
	_open()
	_start()
	_play(2.0)
	_shell.call(&"_on_pause_pressed")
	_shell.call(&"_on_menu_pressed")
	check(not SceneHarness.peek(_shell, &"_can_continue"))
	check_eq(_run().tick, 0, "a fresh arena lies behind the menu")
	SceneHarness.close(_scene)


func test_pausing_stops_the_run() -> void:
	_open()
	var run := _start()
	_play(1.0)
	_shell.call(&"_on_pause_pressed")
	var tick := run.tick
	_play(2.0)
	check_eq(run.tick, tick)
	_shell.call(&"_on_resume_pressed")
	_play(1.0)
	check(run.tick > tick)
	SceneHarness.close(_scene)


func test_the_results_say_how_a_run_compares_with_the_best() -> void:
	_open()
	_scene.call(&"debug_finish", 1)
	check(_run().is_won)
	check(_shell.results_text().contains("You lasted the whole 3:00."), _shell.results_text())
	check_eq(_app.bests.best(&"seconds"), 180)
	check(_app.bests.best(&"kills") > 50)
	_shell.play_again_requested.emit()
	_scene.call(&"debug_finish", 0)
	check(_shell.results_text().contains("180"), "the best is named: %s" % _shell.results_text())
	SceneHarness.close(_scene)


func test_tips_teach_moving_and_the_gems() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	var run := _start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"move")
	_scene.call(&"steer", Vector2.RIGHT)
	_play(1.0)
	check(not _app.tips.pending().has(&"move"), "done by going somewhere")
	_scene.call(&"steer", Vector2.ZERO)
	run.gems.append({"at": run.position + Vector2(6.0, 0.0), "xp": 1})
	_play(0.1)
	check_eq(coach.showing(), &"gems", "shown once there is a gem to see")
	_scene.call(&"steer", Vector2.RIGHT)
	_play(1.5)
	check(_app.tips.pending().is_empty(), "and done by picking one up")
	SceneHarness.close(_scene)


func test_the_pilot_can_play_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_run", 60)
	var run := _run()
	check(run.tick >= TPS * 55, "a minute in, less the levels it stopped to spend")
	check(run.kills > 10)
	check_eq(_view.enemy_count(), run.enemies.size())
	check_eq(_view.gem_count(), run.gems.size())
	var tick := run.tick
	_play(2.0)
	check(run.tick > tick, "and it goes on playing")
	_scene.call(&"debug_choice")
	check(_hud.choices_open())
	_scene.call(&"debug_fresh")
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_reduced_motion_stills_the_view_and_skips_the_wait() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	var run := _start()
	_scene.call(&"steer", Vector2.RIGHT)
	_play(1.0)
	check(_view.player_position().is_equal_approx(_view.spot(run.position)), "no easing")
	run.health = 0.5
	for second in 60:
		_play(1.0)
		if run.is_over():
			break
	_play(0.2)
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
	check_eq(feel.music, MusicKit.DARK, "the game asks for its tune")
	check(_app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	SceneHarness.close(_scene)


func test_a_debug_build_can_be_opened_straight_into_a_run() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_run:30"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check(_run().tick > TPS * 20)
	SceneHarness.close(_scene)
