extends TestCase
## The scene itself, played through the signals its HUD, camera and shell
## send, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]

var _scene: Node
var _hud: PlacementHud
var _shell: AppShell
var _app: GameApp
## Every event the game has reported, in order.
var _events: Array[StringName] = []
var _rig: OrbitCameraRig


func _open() -> void:
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_rig = _scene.get_node("CameraRig")
	_scene.get_node("Feel").enabled = false


func _start_run() -> PlacementGame:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _game()


func _game() -> PlacementGame:
	return SceneHarness.peek(_scene, &"_game")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Taps the middle of a cell, at the height the camera takes the ground to be.
func _tap_cell(cell: Vector2i) -> void:
	var ground := Vector3(cell.x + 0.5, _rig.state.ground_height, cell.y + 0.5)
	_rig.tapped.emit(_rig.camera.unproject_position(ground))


## Chooses the building, taps the cell and presses Build.
func _build(building: StringName, cell: Vector2i) -> void:
	if SceneHarness.peek(_scene, &"_selected") != building:
		_hud.building_selected.emit(building)
	_tap_cell(cell)
	_hud.place_pressed.emit()


func test_choosing_tapping_and_building_places_a_building() -> void:
	_open()
	var game := _start_run()
	var best := game.best_placement()
	check(not best.is_empty(), "there is somewhere to build")
	_hud.building_selected.emit(best["id"])
	check_eq(SceneHarness.peek(_scene, &"_selected"), best["id"])
	_tap_cell(best["cell"])
	check(SceneHarness.peek(_scene, &"_has_preview"), "a tap on the island previews")
	check_eq(SceneHarness.peek(_scene, &"_preview_cell"), best["cell"], "on the cell tapped")
	check_eq(game.placed().size(), 0, "nothing is built until Build")
	_hud.place_pressed.emit()
	check_eq(game.placed().size(), 1)
	check_eq(game.score, best["total"])
	check(not SceneHarness.peek(_scene, &"_has_preview"), "the preview is cleared")
	_hud.cancel_pressed.emit()
	SceneHarness.close(_scene)


func test_a_whole_island_is_played_to_its_results() -> void:
	_open()
	var game := _start_run()
	var packs := 0
	for move in 400:
		if game.phase == PlacementGame.Phase.OVER:
			break
		if game.phase == PlacementGame.Phase.CHOOSING:
			check(_hud.overlay_open(), "a pack is offered on screen")
			_hud.pack_chosen.emit(0)
			packs += 1
			continue
		var best := game.best_placement()
		if best.is_empty():
			break
		var before := game.placed().size()
		_build(best["id"], best["cell"])
		if game.placed().size() != before + 1:
			check(false, "move %d did not place %s at %s" % [move, best["id"], best["cell"]])
			break
	check_eq(game.phase, PlacementGame.Phase.OVER, "the island is finished")
	check(packs > 0, "packs were chosen on the way")
	check(game.placed().size() > 10, "by placing many buildings")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	check_eq(_events.count(GameApp.GAME_STARTED), 1, "the start was reported once")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and so was the end")
	check_eq(_app.bests.best(&"score", -1), game.score, "the score is kept as the best")
	check(not _shell.results_text().contains("best"), "a first score is compared with nothing")
	check(not _events.has(GameApp.NEW_BEST))
	SceneHarness.close(_scene)


## Plays an island through with the best placement each time.
func _finish_island(game: PlacementGame) -> void:
	for move in 400:
		if game.phase == PlacementGame.Phase.OVER:
			return
		if game.phase == PlacementGame.Phase.CHOOSING:
			_hud.pack_chosen.emit(0)
			continue
		var best := game.best_placement()
		if best.is_empty():
			return
		_build(best["id"], best["cell"])


func test_the_results_say_how_a_score_compares_with_the_best() -> void:
	_open()
	_app.bests.submit(&"score", 1000000)
	var game := _start_run()
	_finish_island(game)
	check_eq(game.phase, PlacementGame.Phase.OVER)
	check(_shell.results_text().contains("Your best is 1000000"), _shell.results_text())
	check(not _events.has(GameApp.NEW_BEST))
	SceneHarness.close(_scene)

	_open()
	_app.bests.submit(&"score", 1)
	game = _start_run()
	_finish_island(game)
	check(_shell.results_text().contains("New best! It was 1"), _shell.results_text())
	check_eq(_app.bests.best(&"score"), game.score)
	check_eq(_events.count(GameApp.NEW_BEST), 1, "and the app reports it")
	SceneHarness.close(_scene)


func test_tips_walk_through_a_first_placement() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	var game := _start_run()
	_play(0.1)
	check_eq(coach.showing(), &"pick")
	var best := game.best_placement()
	_hud.building_selected.emit(best["id"])
	_play(0.1)
	check_eq(coach.showing(), &"spot")
	_tap_cell(best["cell"])
	_play(0.1)
	check_eq(coach.showing(), &"build")
	_hud.place_pressed.emit()
	_play(0.1)
	check(_app.tips.pending().is_empty(), "all three are done")
	check_eq(coach.showing(), &"")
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
	var app: GameApp = _scene.get_node("App")
	var window := _scene.get_window()
	check(app.settings.keys().has(TextSize.KEY), "the settings offer a text size")
	check_near(window.content_scale_factor, 1.0, 1e-6, "which starts at the standard")
	check(app.settings.set_value(TextSize.KEY, TextSize.LARGEST))
	check_near(window.content_scale_factor, TextSize.factor(TextSize.LARGEST), 1e-6)
	check(TextSize.lost(_scene).y > 90.0, "the interface is drawn larger, on less room")
	check(app.settings.set_value(TextSize.KEY, TextSize.STANDARD))
	check_near(window.content_scale_factor, 1.0, 1e-6, "and can be put back")
	SceneHarness.close(_scene)


func test_the_game_has_music_and_a_volume_for_it() -> void:
	_open()
	var app: GameApp = _scene.get_node("App")
	var feel: Feel = _scene.get_node("Feel")
	check_eq(feel.music, MusicKit.BRIGHT, "the game asks for its tune")
	check(app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	check(app.settings.set_value(Feel.MUSIC_VOLUME, 0.25))
	check_near(feel.sounds.volume(SoundPlayer.MUSIC_BUS), 0.25, 1e-4, "which the music follows")
	SceneHarness.close(_scene)
