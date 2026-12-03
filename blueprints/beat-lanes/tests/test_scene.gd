extends TestCase
## The scene itself, played through its touches, its buttons and the
## signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]

var _scene: Node
var _hud: RhythmHud
var _shell: AppShell
var _app: GameApp
var _view: RhythmView
## Every event the game has reported, in order, and every sound cued.
var _events: Array[StringName] = []
var _cues: Array[StringName] = []


func _open() -> void:
	_events.clear()
	_cues.clear()
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Lanes")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	var feel: Feel = _scene.get_node("Feel")
	feel.enabled = false
	feel.cued.connect(func(sound: StringName) -> void: _cues.append(sound))


## Presses New game, and the first song on the list that opens.
func _start() -> RhythmRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.level_button(0).pressed.emit()
	return _run()


func _run() -> RhythmRun:
	return SceneHarness.peek(_scene, &"_run")


func _progress() -> LevelProgress:
	return SceneHarness.peek(_scene, &"_progress")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app, _hud, _view], seconds)


## Plays on until the song has got to this many seconds in.
func _to(seconds: float) -> void:
	_play(seconds - _run().time)


## Has a player that lets this share of the notes go by play the song out.
func _play_out(lets_go: float) -> void:
	_scene.set(&"_pilot", RhythmPilot.new(2, 0.0, lets_go))
	_play(float(_run().song["seconds"]) - _run().time + 0.1)


func _touch(at: Vector2, pressed: bool = true, finger: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


## Starts the song of held notes, as a capture does, every song open.
func _start_holds() -> RhythmRun:
	var content: RhythmDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_scene.call(&"debug_fresh")
	_scene.call(&"start_level", content.song_index(&"holds"))
	return _run()


func _label(index: int) -> String:
	return (_hud.find_children("*", "Label", true, false)[index] as Label).text


func test_the_lanes_lie_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check_eq(_view.lane_count(), 4)
	_play(5.0)
	check_near(_run().time, 0.0)
	SceneHarness.close(_scene)


func test_a_new_game_opens_the_list_with_only_the_first_song_open() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.levels_open())
	check(not _shell.pause_button_shown, "the sheet covers the corner, so the shell's button goes")
	var content: RhythmDefinitions = SceneHarness.peek(_scene, &"_definitions")
	check(not _hud.level_button(0).disabled)
	for index in range(1, content.songs.size()):
		check(_hud.level_button(index).disabled, "song %d is locked" % (index + 1))
	_play(2.0)
	check_near(_run().time, 0.0, 1e-9, "nothing runs behind the sheet")
	_touch(Vector2(640, 600))
	check_eq(_run().strays, 0, "and a tap there is no tap on a lane")
	_hud.level_button(0).pressed.emit()
	check(not _hud.sheet_open())
	check(_shell.pause_button_shown)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check_eq(_label(0), "1  ·  First steps")
	check_eq(_label(1), "Score: 0")
	check_eq(_label(2), "Run: 0  ·  x1")
	check_eq(_hud.word(), "Ready")
	SceneHarness.close(_scene)


func test_the_song_runs_and_its_notes_come_down_the_lanes() -> void:
	_open()
	var run := _start()
	check_eq(_view.note_count(), 0, "a bar of nothing first")
	_play(1.0)
	check_near(run.time, 1.0, 0.02)
	check_eq(_view.note_count(), 1, "the first is in sight")
	check_eq(_hud.word(), "", "Ready has gone")
	_play(2.0)
	check_eq(_view.note_count(), 2)
	SceneHarness.close(_scene)


func test_a_touch_in_line_with_a_pad_taps_its_lane() -> void:
	_open()
	var run := _start()
	var main := _scene
	for lane in 4:
		var pad: Vector2 = main.call(&"pad_spot", lane)
		check_eq(main.call(&"lane_at", pad), lane, "on pad %d" % lane)
		check_eq(main.call(&"lane_at", Vector2(pad.x, 300.0)), lane, "and above it")
		check_eq(main.call(&"lane_at", Vector2(pad.x, 715.0)), lane, "and below it")
	check_eq(main.call(&"lane_at", Vector2(2.0, 400.0)), 0, "off the left is the first lane")
	check_eq(main.call(&"lane_at", Vector2(1278.0, 400.0)), 3)
	var notes: Array = run.song["notes"]
	_to(notes[0]["time"])
	_touch(main.call(&"pad_spot", notes[0]["lane"]))
	check_eq(run.perfects, 1)
	check_eq(_hud.word(), "Perfect")
	check(_view.is_lit(notes[0]["lane"]), "the pad lights")
	check_eq(_cues, [&"lane_0"] as Array[StringName], "and the note is heard")
	check_eq(_label(1), "Score: 100")
	check_eq(_label(2), "Run: 1  ·  x1")
	_play(0.6)
	check_eq(_hud.word(), "", "the word goes")
	check(not _view.is_lit(notes[0]["lane"]))
	SceneHarness.close(_scene)


func test_a_key_taps_a_lane_too() -> void:
	_open()
	var run := _start()
	_to(run.song["notes"][0]["time"])
	var event := InputEventKey.new()
	event.keycode = KEY_D
	event.pressed = true
	_scene.call(&"_unhandled_input", event)
	check_eq(run.perfects, 1)
	event.keycode = KEY_L
	_scene.call(&"_unhandled_input", event)
	check_eq(run.strays, 0, "a key for a lane there is not does nothing")
	SceneHarness.close(_scene)


func test_a_near_tap_is_good_a_stray_is_heard_and_a_note_let_go_is_missed() -> void:
	_open()
	var run := _start()
	var notes: Array = run.song["notes"]
	_to(float(notes[0]["time"]) + 0.08)
	_scene.call(&"tap", notes[0]["lane"])
	check_eq(run.goods, 1)
	check_eq(_hud.word(), "Good")
	_scene.call(&"tap", 3)
	check_eq(run.strays, 1)
	check_eq(_cues.back(), SoundKit.ERROR)
	check_eq(_label(2), "Run: 0  ·  x1", "a stray breaks the run")
	_to(float(notes[1]["time"]) + 0.3)
	check_eq(run.misses, 1)
	check_eq(_hud.word(), "Missed")
	SceneHarness.close(_scene)


func test_a_finger_kept_down_holds_a_long_note_to_its_end() -> void:
	_open()
	var run := _start_holds()
	var note: Dictionary = run.song["notes"][0]
	check(note["length"] > 0.5)
	_play(1.0)
	check_eq(_view.long_count(), 1, "the long note is drawn long")
	var pad: Vector2 = _scene.call(&"pad_spot", note["lane"])
	_to(note["time"])
	_touch(pad)
	check(run.is_held(note["lane"]))
	_play(0.5)
	check(_view.long_count() >= 1, "what is left of it is still drawn")
	_to(float(note["time"]) + float(note["length"]) + 0.05)
	check_eq(run.holds_kept, 1)
	check_eq(_hud.word(), "Held")
	check_eq(_cues.back(), SoundKit.SELECT)
	_touch(pad, false)
	check_eq(run.holds_dropped, 0, "lifting afterwards costs nothing")
	SceneHarness.close(_scene)


func test_lifting_the_finger_early_lets_the_note_go() -> void:
	_open()
	var run := _start_holds()
	var note: Dictionary = run.song["notes"][0]
	var pad: Vector2 = _scene.call(&"pad_spot", note["lane"])
	_to(note["time"])
	_touch(pad)
	_play(0.4)
	# The finger has slid to another lane; it is the lane it went down on.
	_touch(_scene.call(&"pad_spot", 2), false)
	check_eq(run.holds_dropped, 1)
	check_eq(_hud.word(), "Let go")
	check_eq(_label(2), "Run: 0  ·  x1")
	SceneHarness.close(_scene)


func test_a_second_finger_on_the_lane_keeps_it_held() -> void:
	_open()
	var run := _start_holds()
	var note: Dictionary = run.song["notes"][0]
	var pad: Vector2 = _scene.call(&"pad_spot", note["lane"])
	_to(note["time"])
	_touch(pad, true, 0)
	_play(0.2)
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.pressed = false
	_scene.call(&"_unhandled_input", key)
	check(run.is_held(0), "a key that was never down lets nothing go")
	SceneHarness.close(_scene)


func test_the_sheet_counts_the_held_notes() -> void:
	_open()
	var run := _start_holds()
	_play_out(0.0)
	_play(1.0)
	var held := int(run.song["holds"])
	check(_hud.end_text().contains("Held to the end: %d of %d" % [held, held]), _hud.end_text())
	check(not _hud.end_text().contains("ms"), "taps on time are not remarked on")
	SceneHarness.close(_scene)


func test_taps_that_run_late_are_told_and_the_setting_allows_for_them() -> void:
	_open()
	check(_app.settings.keys().has(&"tap_lateness"), "the settings offer it")
	var run := _start()
	_scene.set(&"_pilot", RhythmPilot.new(2, 0.0, 0.0, 0.08))
	_play(float(run.song["seconds"]) + 1.0)
	check_eq(_hud.end_stars(), 1, "every note good and none perfect")
	check(
		_hud.end_text().contains("Taps came 80 ms late: see Tap timing in Settings."),
		_hud.end_text()
	)
	check(not _hud.end_text().contains("Held to the end"), "a song with nothing to hold")
	check(not _hud.end_text().contains("Longest run"), "which gives way to what matters more")
	# The same hands with the setting moved to suit them.
	_app.settings.set_value(&"tap_lateness", 0.075)
	_hud.again_pressed.emit()
	run = _run()
	for note: Dictionary in run.song["notes"]:
		# Finer than the tenths of a second this harness steps in.
		run.advance_to(float(note["time"]) + 0.08)
		_scene.call(&"tap", note["lane"])
	_play(float(run.song["seconds"]) - run.time + 1.0)
	check_eq(run.perfects, run.note_count(), "every one is perfect now")
	check_eq(_hud.end_stars(), 3)
	check(not _hud.end_text().contains(" ms "), _hud.end_text())
	SceneHarness.close(_scene)


func test_taps_that_run_early_are_told_too() -> void:
	_open()
	var run := _start()
	_scene.set(&"_pilot", RhythmPilot.new(2, 0.0, 0.0, -0.07))
	_play(float(run.song["seconds"]) + 1.0)
	check(
		_hud.end_text().contains("Taps came 70 ms early: see Tap timing in Settings."),
		_hud.end_text()
	)
	SceneHarness.close(_scene)


func test_the_sheets_speak_of_songs() -> void:
	_open()
	_start()
	_play_out(0.0)
	_play(1.0)
	check_eq(_hud.next_button().text, "Next song")
	var words: Array[String] = []
	TranslationCheck.words(_scene, words)
	check(words.has("Songs") and not words.has("Levels"), str(words))
	SceneHarness.close(_scene)


func test_a_song_played_well_wins_three_stars_and_opens_the_next() -> void:
	_open()
	var run := _start()
	_play_out(0.0)
	check(run.is_over)
	check(not _hud.end_open(), "the lanes are looked at a moment first")
	_play(1.0)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Spot on")
	check_eq(_hud.end_stars(), 3)
	check(_hud.end_text().contains("In time: 100%%  ·  Score: %d" % run.score), _hud.end_text())
	check(_hud.end_text().contains("Perfect 36  ·  Good 0  ·  Missed 0"), _hud.end_text())
	check(_hud.end_text().contains("Longest run: 36"), _hud.end_text())
	check(_hud.next_button().visible)
	check_eq(_progress().stars(&"steps"), 3)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	check_eq(_cues.back(), SoundKit.FINISH)
	_hud.next_button().pressed.emit()
	check(not _hud.sheet_open())
	check_eq(_run().song_index, 1, "Next goes to the second song")
	check_near(_run().time, 0.0)
	SceneHarness.close(_scene)


func test_a_song_nobody_plays_wins_nothing() -> void:
	_open()
	var run := _start()
	_play(float(run.song["seconds"]) + 1.0)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Out of time")
	check_eq(_hud.end_stars(), 0)
	check(_hud.end_text().contains("Half the notes in time wins a star."), _hud.end_text())
	check(not _hud.next_button().visible)
	check_eq(_progress().cleared(), 0)
	_hud.again_pressed.emit()
	check_near(_run().time, 0.0, 1e-9, "Try again is the song afresh")
	check_eq(_run().misses, 0)
	SceneHarness.close(_scene)


func test_the_stars_between_go_by_how_much_was_in_time() -> void:
	_open()
	_start()
	_play_out(0.2)
	_play(1.0)
	check_eq(_hud.end_stars(), 2)
	check_eq(_hud.end_title(), "Well played")
	_hud.again_pressed.emit()
	_play_out(0.4)
	_play(1.0)
	check_eq(_hud.end_stars(), 1)
	check_eq(_hud.end_title(), "Got through it")
	check_eq(_progress().stars(&"steps"), 2, "the better go is the one kept")
	SceneHarness.close(_scene)


func test_the_last_song_says_so_and_offers_no_next() -> void:
	_open()
	var content: RhythmDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_scene.call(&"debug_finish", content.songs.size() - 1)
	check(_hud.end_stars() > 0)
	check(_hud.end_text().contains("That was the last song."), _hud.end_text())
	check(not _hud.next_button().visible)
	SceneHarness.close(_scene)


func test_a_pause_stops_the_song() -> void:
	_open()
	var run := _start()
	_play(1.0)
	_shell.pause()
	var time := run.time
	_play(2.0)
	check_near(run.time, time, 1e-9, "nothing moves while paused")
	SceneHarness.close(_scene)


func test_continue_goes_back_to_the_list_and_a_new_game_forgets_the_stars() -> void:
	_open()
	check(not SceneHarness.peek(_shell, &"_can_continue"), "nothing to continue at first")
	_start()
	_play_out(0.0)
	_play(1.0)
	_hud.levels_pressed.emit()
	check(_hud.levels_open() and not _hud.end_open())
	_hud.pause_pressed.emit()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"), "with a song won there is")
	check_eq(_run().song_index, 1, "the next song lies behind the menu")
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


func test_a_tip_teaches_the_tap_until_a_note_is_struck() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	var run := _start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"tap")
	_scene.call(&"tap", 0)
	_play(0.1)
	check_eq(coach.showing(), &"tap", "a tap on nothing teaches nothing")
	_to(run.song["notes"][0]["time"])
	_scene.call(&"tap", run.song["notes"][0]["lane"])
	_play(0.2)
	check(_app.tips.pending().is_empty())
	SceneHarness.close(_scene)


func test_a_song_can_play_itself_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_play", 2)
	var run := _run()
	check_eq(run.song_index, 2)
	check(run.progress() > 0.45 and run.score > 0)
	var time := run.time
	_play(2.0)
	check(run.time > time + 1.9, "and it goes on playing")
	_scene.call(&"debug_levels")
	check(_hud.levels_open())
	check(not _hud.level_button(2).disabled)
	_scene.call(&"debug_fresh")
	check(_run().time > 1.0 and _view.note_count() >= 1)
	SceneHarness.close(_scene)


func test_reduced_motion_skips_the_wait_and_the_bursts() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	_start()
	_play_out(0.0)
	_play(0.05)
	check(_hud.end_open(), "the sheet comes at once")
	SceneHarness.close(_scene)


func test_the_music_stays_off_while_it_is_switched_off() -> void:
	_open()
	_start()
	var player: AudioStreamPlayer = SceneHarness.peek(_scene, &"_player")
	check(not player.playing, "no song sounds in a run with no sound, or with music off")
	check(SceneHarness.peek(_scene, &"_streams").is_empty(), "and none was made")
	SceneHarness.close(_scene)


func test_the_music_can_be_asked_for_by_name_and_the_song_follows_it() -> void:
	_open()
	_scene.call(&"debug_music", 0)
	var player: AudioStreamPlayer = SceneHarness.peek(_scene, &"_player")
	check(not player.playing, "its music is made on another thread, and is not there yet")
	_play(2.0)
	check_near(_run().time, 0.0, 1e-9, "and the song waits for it")
	for frame in 600:
		if player.playing:
			break
		await _scene.get_tree().process_frame
	check(player.playing, "then the song sounds, to whatever is listening")
	check_eq(SceneHarness.peek(_scene, &"_streams").size(), 1)
	_play(3.0)
	check(_run().time < 1.0, "three seconds of frames in no time at all move the song nowhere")
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	check(not player.playing, "and it stops with the song")
	SceneHarness.close(_scene)


func test_the_settings_say_what_each_slider_is_set_to() -> void:
	_open()
	_shell.call(&"_on_settings_pressed")
	check_eq(_shell.slider_caption(&"tap_lateness"), "Tap timing: 0 ms")
	_app.settings.set_value(&"tap_lateness", 0.045)
	var slider: HSlider = null
	for found: HSlider in _shell.find_children("*", "HSlider", true, false):
		if is_equal_approx(found.max_value, 0.15):
			slider = found
	check(slider != null, "the slider is there")
	slider.value = 0.06
	check_eq(_shell.slider_caption(&"tap_lateness"), "Tap timing: +60 ms", "and follows it")
	check_near(_app.settings.value(&"tap_lateness"), 0.06)
	check(
		_shell.slider_caption(Feel.SFX_VOLUME).ends_with("%"),
		_shell.slider_caption(Feel.SFX_VOLUME)
	)
	SceneHarness.close(_scene)
