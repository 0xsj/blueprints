extends TestCase
## The scene itself, played through its touches, its buttons and the
## signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]
const TPS := RaceRun.TICKS_PER_SECOND

var _scene: Node
var _hud: RaceHud
var _shell: AppShell
var _app: GameApp
var _view: RaceView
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


## Presses New game, and the first track on the list that opens.
func _start() -> RaceRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.level_pressed.emit(0)
	return _run()


func _run() -> RaceRun:
	return SceneHarness.peek(_scene, &"_run")


func _progress() -> LevelProgress:
	return SceneHarness.peek(_scene, &"_progress")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Drives the race to its end with the player's car driving itself, and
## has this many rivals finish just before it does.
func _race_behind(run: RaceRun, rivals_ahead: int) -> void:
	run.drive_itself(true)
	var count := (run.track["line"] as PackedVector2Array).size()
	var marked := false
	for tenth in 3000:
		_play(0.1)
		var car := run.player()
		var nearly: bool = car["lap"] == run.laps() - 1 and int(car["nearest"]) > count * 0.7
		if nearly and not marked:
			marked = true
			for rival in rivals_ahead:
				if run.cars[rival]["finished"] < 0:
					run.cars[rival]["finished"] = run.tick
		if run.is_over:
			break


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


func _label(index: int) -> String:
	return (_hud.find_children("*", "Label", true, false)[index] as Label).text


func test_a_grid_stands_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check_eq(_view.car_count(), 4)
	check(_view.tree_count() > 10, "trees stand beside the track")
	_play(5.0)
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_a_new_game_opens_the_list_with_only_the_first_track_open() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.levels_open())
	check(not _shell.pause_button_shown, "the sheet covers the corner, so the shell's button goes")
	var content: RaceDefinitions = SceneHarness.peek(_scene, &"_definitions")
	check(not _hud.level_button(0).disabled)
	for index in range(1, content.tracks.size()):
		check(_hud.level_button(index).disabled, "track %d is locked" % (index + 1))
	_play(2.0)
	check_eq(_run().tick, 0, "nothing runs behind the sheet")
	_hud.level_pressed.emit(0)
	check(not _hud.sheet_open())
	check(_shell.pause_button_shown)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check_eq(_label(0), "1  ·  %s" % _run().track["name"])
	check_eq(_label(1), "Lap 1 of 3")
	check_eq(_label(2), "Place 4 of 4")
	check_eq(_label(3), "0:00.0")
	SceneHarness.close(_scene)


func test_the_race_counts_down_and_then_goes() -> void:
	_open()
	var run := _start()
	check_eq(_hud.count_text(), "3")
	_play(1.5)
	check_eq(_hud.count_text(), "2")
	check_near(run.player()["speed"], 0.0, 1e-9)
	_play(2.0)
	check_eq(_hud.count_text(), "Go!")
	check(run.player()["speed"] > 0.0)
	_play(1.0)
	check_eq(_hud.count_text(), "")
	check_eq(_label(3), RaceHud.clock_text(run.seconds()))
	var node := _view.car_node(&"player")
	check(
		node.position.is_equal_approx(RaceView.spot(run.player()["at"])), "the car drawn is there"
	)
	SceneHarness.close(_scene)


func test_a_thumb_on_one_side_steers_and_on_both_brakes() -> void:
	_open()
	var run := _start()
	_play(4.0)
	var heading: float = run.player()["heading"]
	_touch(0, Vector2(200, 500), true)
	_play(0.5)
	var turned := wrapf(float(run.player()["heading"]) - heading, -PI, PI)
	check(turned < -0.5, "the left side steers left: %.2f" % turned)
	_touch(0, Vector2(200, 500), false)
	_touch(0, Vector2(1100, 500), true)
	heading = run.player()["heading"]
	_play(0.5)
	check(wrapf(float(run.player()["heading"]) - heading, -PI, PI) > 0.5, "the right side right")
	_touch(1, Vector2(150, 500), true)
	heading = run.player()["heading"]
	var speed: float = run.player()["speed"]
	_play(0.3)
	check_near(run.player()["heading"], heading, 0.001, "both sides is straight on")
	check(run.player()["speed"] < speed - 3.0, "and the brake")
	_touch(0, Vector2(1100, 500), false)
	_touch(1, Vector2(150, 500), false)
	speed = run.player()["speed"]
	_play(0.5)
	check(run.player()["speed"] > speed, "let go, the car gathers speed again")
	SceneHarness.close(_scene)


func test_the_scene_can_be_driven_without_a_touch() -> void:
	_open()
	var run := _start()
	_play(4.0)
	var heading: float = run.player()["heading"]
	_scene.call(&"drive", 1.0, false)
	_play(0.5)
	check(wrapf(float(run.player()["heading"]) - heading, -PI, PI) > 0.5)
	_scene.call(&"drive", 0.0, true)
	_play(3.0)
	check_near(run.player()["speed"], 0.0)
	SceneHarness.close(_scene)


func test_the_camera_rides_behind_the_car() -> void:
	_open()
	var run := _start()
	run.drive_itself(true)
	_play(12.0)
	var camera: Camera3D = _scene.get_node("Camera")
	var car := RaceView.spot(run.player()["at"])
	var apart := Vector2(camera.position.x - car.x, camera.position.z - car.z).length()
	check_near(apart, 10.5, 0.5, "the same way off wherever the car has got to")
	check(camera.position.y > 4.0)
	var seen := camera.unproject_position(car)
	check(camera.get_viewport().get_visible_rect().has_point(seen), "and the car is on the screen")
	SceneHarness.close(_scene)


func test_a_race_won_wins_stars_and_opens_the_next_track() -> void:
	_open()
	_scene.call(&"debug_finish", 0)
	var run := _run()
	check(run.is_over)
	check(_hud.end_open())
	check_eq(run.place_of(run.player()), 1)
	check_eq(_hud.end_title(), "First place")
	check_eq(_hud.end_stars(), 3)
	check(_hud.end_text().contains("Time %s" % RaceHud.clock_text(run.seconds())), _hud.end_text())
	check(_hud.end_text().contains("Best lap "), _hud.end_text())
	check(_hud.next_button().visible)
	check_eq(_progress().stars(run.track["id"]), 3)
	_hud.next_pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_run().track_index, 1, "Next goes to the second track")
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_a_place_below_third_wins_nothing() -> void:
	_open()
	var run := _start()
	_race_behind(run, 3)
	check(run.is_over and run.player()["finished"] > 0)
	_play(1.5)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Fourth place")
	check_eq(_hud.end_stars(), 0)
	check(_hud.end_text().contains("The first three win stars."), _hud.end_text())
	check(not _hud.next_button().visible)
	check_eq(_progress().cleared(), 0)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	_hud.again_pressed.emit()
	check_eq(_run().tick, 0, "Try again is the race afresh")
	check_eq(_hud.count_text(), "3")
	SceneHarness.close(_scene)


func test_a_race_nobody_drives_is_called_off() -> void:
	_open()
	var run := _start()
	for second in 300:
		_play(1.0)
		if run.is_over:
			break
	check(run.is_over)
	check_eq(run.player()["finished"], -1)
	_play(1.5)
	check_eq(_hud.end_title(), "Not finished")
	check_eq(_hud.end_text(), "The others were home before you.")
	check_eq(_hud.end_stars(), 0)
	var tick := run.tick
	_play(2.0)
	check_eq(run.tick, tick, "nothing moves behind the sheet")
	SceneHarness.close(_scene)


func test_the_last_track_says_so_and_offers_no_next() -> void:
	_open()
	var content: RaceDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_scene.call(&"debug_finish", content.tracks.size() - 1)
	check(_hud.end_stars() > 0)
	check(_hud.end_text().contains("That was the last track."), _hud.end_text())
	check(not _hud.next_button().visible)
	SceneHarness.close(_scene)


func test_continue_goes_back_to_the_list_and_a_new_game_forgets_the_stars() -> void:
	_open()
	check(not SceneHarness.peek(_shell, &"_can_continue"), "nothing to continue at first")
	var run := _start()
	run.drive_itself(true)
	for second in 200:
		_play(1.0)
		if run.is_over:
			break
	_play(1.5)
	check(_hud.end_stars() > 0)
	_hud.levels_pressed.emit()
	check(_hud.levels_open() and not _hud.end_open())
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"), "with a race placed in there is")
	check_eq(_run().track_index, 1, "the next track stands behind the menu")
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


func test_tips_teach_steering_and_the_brake() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	_start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"steer")
	_touch(0, Vector2(200, 500), true)
	_play(1.0)
	check_eq(coach.showing(), &"steer", "holding a side on the grid teaches nothing yet")
	_play(3.0)
	check_eq(coach.showing(), &"brake", "once the race is on it does")
	_touch(1, Vector2(1100, 500), true)
	_play(0.2)
	check(_app.tips.pending().is_empty())
	SceneHarness.close(_scene)


func test_a_car_can_drive_itself_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_race", 2)
	var run := _run()
	check_eq(run.track_index, 2)
	check(run.seconds() > 15.0)
	var tick := run.tick
	_play(2.0)
	check(run.tick > tick, "and it goes on driving")
	check(run.player()["on_track"])
	_scene.call(&"debug_levels")
	check(_hud.levels_open())
	check(not _hud.level_button(2).disabled and _hud.level_button(3).disabled)
	_scene.call(&"debug_fresh")
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_reduced_motion_skips_the_wait_at_the_end() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	var run := _start()
	run.drive_itself(true)
	for second in 200:
		_play(1.0)
		if run.is_over:
			break
	_play(0.2)
	check(_hud.end_open(), "the sheet comes at once")
	SceneHarness.close(_scene)


func test_the_time_is_written_in_minutes_seconds_and_tenths() -> void:
	check_eq(RaceHud.clock_text(0.0), "0:00.0")
	check_eq(RaceHud.clock_text(65.34), "1:05.3")
	check_eq(RaceHud.clock_text(9.99), "0:09.9")
	check_eq(RaceHud.clock_text(-3.0), "0:00.0")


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


func test_a_debug_build_can_be_opened_straight_into_a_race() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_race:3"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_run().track_index, 3)
	SceneHarness.close(_scene)
