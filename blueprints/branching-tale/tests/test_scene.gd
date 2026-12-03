extends TestCase
## The scene itself, read through its buttons and the signals its shell
## sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]

var _scene: Node
var _hud: StoryHud
var _shell: AppShell
var _app: GameApp
var _view: StoryView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open(arguments: PackedStringArray = ARGUMENTS) -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", arguments)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Scene")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


func _start() -> StoryRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _run()


func _run() -> StoryRun:
	return SceneHarness.peek(_scene, &"_run")


func _progress() -> StoryProgress:
	return SceneHarness.peek(_scene, &"_progress")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Presses the choice open at each of these places in turn.
func _press(places: Array) -> void:
	for place: int in places:
		_hud.choice_button(place).pressed.emit()


func test_the_first_scene_lies_behind_the_menu() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check_eq(_view.scene_shown(), &"cottage")
	check(_view.piece_count() > 3, "the scene is built")
	check(not _scene.call(&"choose", 0), "and nothing can be chosen")
	SceneHarness.close(_scene)


func test_a_new_game_shows_the_first_passage_and_its_choices() -> void:
	_open()
	var run := _start()
	check(_hud.visible)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check_eq(_hud.words(), run.passage()["text"])
	check(_hud.words().begins_with("The glass has been falling"))
	check_eq(_hud.heading(), "")
	check_eq(_hud.choice_count(), 2)
	check_eq(_hud.choice_button(0).text, "Ask what needs doing.")
	check(_hud.choice_button(2) == null)
	check(not _hud.again_button().visible)
	check_eq(_hud.stats_text(), "Fuel: 0", "what is shown, and not what is kept from the reader")
	check_eq(_hud.found_text(), "Endings found: 0 of 6")
	check_eq(_view.people_count(), 2, "the reader and the keeper")
	SceneHarness.close(_scene)


func test_a_choice_pressed_goes_on_and_the_scene_changes_with_the_story() -> void:
	_open()
	var run := _start()
	_press([1])
	check_eq(run.at, &"shore")
	check_eq(_view.scene_shown(), &"shore")
	check(_hud.words().begins_with("The tide is going out"))
	check_eq(_hud.choice_button(0).text, "Turn him over and help him.")
	_press([1, 0])
	check_eq(run.at, &"shed")
	check_eq(_hud.stats_text(), "Fuel: 1")
	check_eq(_view.scene_shown(), &"cottage")
	check_eq(_view.people_count(), 1, "nobody else is in the shed")
	check_eq(_hud.choice_count(), 2, "the stranger's skiff is not offered to one who never helped")
	SceneHarness.close(_scene)


func test_a_choice_that_was_earned_is_offered() -> void:
	_open()
	var run := _start()
	_press([1, 0, 1])
	check_eq(run.at, &"shed")
	check_eq(_hud.choice_count(), 3)
	check_eq(_hud.choice_button(2).text, "Go back for the line from the stranger's skiff.")
	SceneHarness.close(_scene)


func test_an_ending_is_named_counted_and_offers_the_story_again() -> void:
	_open()
	var run := _start()
	_press([0, 0, 0, 1, 0])
	check_eq(run.at, &"wrong_light")
	check(run.is_over())
	check_eq(_hud.heading(), "The wrong light")
	check(_hud.words().begins_with("The flame leaps up"))
	check_eq(_hud.choice_count(), 0)
	check(_hud.again_button().visible)
	check_eq(_hud.found_text(), "Endings found: 1 of 6")
	check(_view.is_lit(), "the lamp in the tower is burning")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	check(not _scene.call(&"choose", 0))
	_hud.again_button().pressed.emit()
	check_eq(_run().at, &"dusk", "the story begins again")
	check_eq(_run().stat(&"fuel"), 0)
	check_eq(_hud.found_text(), "Endings found: 1 of 6", "and the ending found is kept")
	_press([0, 0, 0, 1, 0])
	check_eq(_progress().found_count(), 1, "the same ending twice is one ending")
	SceneHarness.close(_scene)


func test_every_passage_can_be_read_through_the_scene() -> void:
	_open()
	var story: StoryDefinitions = SceneHarness.peek(_scene, &"_definitions")
	var found: Dictionary = StoryExplorer.explore(story).value()
	for id in story.passage_ids:
		_start()
		for index: int in found["paths"][id]:
			check(_scene.call(&"choose", index), "%s: each step is taken" % id)
		check_eq(_run().at, id)
		check_eq(_hud.words(), story.passage(id)["text"])
		check_eq(_hud.choice_count(), _run().choices().size())
		check(StoryView.SCENES.has(_view.scene_shown()), "%s is set in a scene there is" % id)
		check_eq(_view.people_count(), 1 + (story.passage(id)["cast"] as Array).size())
		check_eq(_hud.heading(), story.passage(id)["ending"])
	check_eq(_progress().found_count(), story.ending_ids.size(), "and every ending was found")
	SceneHarness.close(_scene)


func test_the_mood_sets_the_light_and_lights_the_fire() -> void:
	_open()
	_scene.call(&"debug_passage", 12)
	check_eq(_run().at, &"headland")
	check(_view.is_lit())
	var lighting: LightingRig = _scene.get_node("Lighting")
	var stormy := lighting.background_color()
	_scene.call(&"debug_passage", 0)
	check(not _view.is_lit())
	check(lighting.background_color() != stormy, "the sky changes with the mood")
	SceneHarness.close(_scene)


func test_a_reading_is_saved_and_continued_and_endings_are_kept() -> void:
	var saving: PackedStringArray = ["--language=en"]
	_open(saving)
	_app.erase_game(&"reading")
	_app.erase_game(&"progress")
	_scene.call(&"_on_menu_entered")
	_start()
	_press([1, 0])
	check_eq(_run().at, &"stranger")
	SceneHarness.close(_scene)

	_open(saving)
	check(SceneHarness.peek(_shell, &"_can_continue"), "there is a reading to continue")
	check_eq(_run().at, &"stranger", "it lies behind the menu where it was left")
	check(_run().has_flag(&"helped"))
	_shell.start_playing()
	_shell.continue_requested.emit()
	check(_hud.words().begins_with("He coughs up seawater"))
	_press([1, 2, 0])
	check_eq(_run().at, &"away")
	check_eq(_hud.found_text(), "Endings found: 1 of 6")
	SceneHarness.close(_scene)

	_open(saving)
	check(not SceneHarness.peek(_shell, &"_can_continue"), "a reading that ended is not kept")
	check_eq(_progress().found_count(), 1, "but the ending it found is")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq(_hud.found_text(), "Endings found: 1 of 6", "a new game keeps the endings found")
	_app.erase_game(&"reading")
	_app.erase_game(&"progress")
	SceneHarness.close(_scene)


func test_the_tip_points_at_a_choice_until_one_is_made() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	_start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"choose")
	_press([0])
	check(_app.tips.pending().is_empty())
	SceneHarness.close(_scene)


func test_the_camera_drifts_unless_motion_is_reduced() -> void:
	_open()
	_start()
	var camera: Camera3D = _scene.get_node("Camera")
	var at := camera.position.x
	_play(2.0)
	check(absf(camera.position.x - at) > 0.05, "a slow drift from side to side")
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	_play(0.2)
	var still := camera.position.x
	_play(3.0)
	check_near(camera.position.x, still, 1e-6, "and none when asked for none")
	SceneHarness.close(_scene)


func test_a_passage_can_be_shown_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_passage", 13)
	check_eq(_run().at, &"vigil")
	check(_hud.visible)
	_scene.call(&"debug_passage", 999)
	check(_run().is_over(), "the last in the list is an ending")
	_scene.call(&"debug_fresh")
	check_eq(_run().at, &"dusk")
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


func test_a_debug_build_can_be_opened_straight_into_a_passage() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_passage:9"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_run().at, &"climb")
	SceneHarness.close(_scene)


func test_the_endings_found_are_listed_by_name_and_the_rest_are_not() -> void:
	_open()
	_start()
	_hud.found_button().pressed.emit()
	check(_hud.endings_open())
	check(not _shell.pause_button_shown, "the list covers the corner")
	var lines := _hud.ending_lines()
	check_eq(lines.size(), 6)
	check_eq(lines.count("Not found yet"), 6, "none is named before it is found")
	_hud.found_button().pressed.emit()
	check_eq(_hud.ending_lines().size(), 6, "pressed again it is the same list")
	_hud.close_endings()
	check(not _hud.endings_open() and _shell.pause_button_shown)
	_press([0, 0, 0, 1, 0])
	check_eq(_run().at, &"wrong_light")
	_hud.found_button().pressed.emit()
	lines = _hud.ending_lines()
	check_eq(lines.count("Not found yet"), 5)
	check_eq(lines[1], "The wrong light", "in the story's order, whenever it was found")
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	check(not _hud.endings_open(), "the menu puts the list away")
	SceneHarness.close(_scene)
