extends TestCase
## The scene itself, played through the signals its HUD, camera and shell
## send, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]

var _scene: Node
var _hud: CrisisHud
var _shell: AppShell
var _app: GameApp
## Every event the game has reported, in order.
var _events: Array[StringName] = []
var _rig: OrbitCameraRig
var _view: CrisisMapView


func _open() -> void:
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_rig = _scene.get_node("CameraRig")
	_view = _scene.get_node("Map")
	_scene.get_node("Feel").enabled = false


func _start_season(by_road: bool = false) -> CrisisGame:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_hud.call(&"_choose_season", by_road)
	return _game()


func _game() -> CrisisGame:
	return SceneHarness.peek(_scene, &"_game")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


func _tap_region(index: int) -> void:
	_rig.tapped.emit(_rig.camera.unproject_position(_view.region_top(index)))


## The burning region with the most heat, or HexMap.NONE.
func _hottest() -> int:
	var game := _game()
	var hottest := HexMap.NONE
	for index in game.map.size():
		var region := game.region(index)
		if not region["burning"]:
			continue
		if hottest == HexMap.NONE or region["heat"] > game.region(hottest)["heat"]:
			hottest = index
	return hottest


func test_time_runs_at_the_speed_chosen() -> void:
	_open()
	var game := _start_season()
	_play(1.0)
	check_eq(game.tick, 2, "two ticks a second")
	_hud.speed_chosen.emit(4.0)
	_play(1.0)
	check_eq(game.tick, 10, "four times as fast")
	_hud.speed_chosen.emit(0.0)
	_play(1.0)
	check_eq(game.tick, 10, "and paused")
	SceneHarness.close(_scene)


func test_a_tap_selects_a_region_and_a_crew_is_sent() -> void:
	_open()
	var game := _start_season()
	_hud.speed_chosen.emit(4.0)
	for step in 600:
		if _hottest() != HexMap.NONE:
			break
		_play(0.1)
	var burning := _hottest()
	check(burning != HexMap.NONE, "a fire starts")
	_tap_region(burning)
	check_eq(SceneHarness.peek(_scene, &"_selected"), burning, "the tap lands on the region")
	var free := game.free_crews()
	_hud.action_pressed.emit(CrisisHud.ASSIGN)
	check_eq(game.free_crews(), free - 1, "Send crew sends one")
	check_eq(game.region(burning)["crews"], 1)
	_hud.region_closed.emit()
	check_eq(SceneHarness.peek(_scene, &"_selected"), HexMap.NONE)
	SceneHarness.close(_scene)


func test_a_whole_season_is_played_to_its_results() -> void:
	_open()
	_app.bests.submit(&"value_saved", 1)
	var game := _start_season()
	_hud.speed_chosen.emit(4.0)
	var sent := 0
	for step in 6000:
		if game.phase != CrisisGame.Phase.PLAYING:
			break
		var burning := _hottest()
		if burning != HexMap.NONE and game.free_crews() > 0:
			_tap_region(burning)
			if SceneHarness.peek(_scene, &"_selected") == burning:
				_hud.action_pressed.emit(CrisisHud.ASSIGN)
				sent += 1
		_play(0.5)
	check(game.phase != CrisisGame.Phase.PLAYING, "the season ends")
	check(sent > 0, "crews were sent by tapping")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	check_eq(_events.count(GameApp.GAME_STARTED), 1, "the start was reported once")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and so was the end")
	if game.phase == CrisisGame.Phase.WON:
		check(_shell.results_text().contains("New best! It was 1"), _shell.results_text())
		check_eq(_app.bests.best(&"value_saved"), game.score())
	else:
		check(not _shell.results_text().contains("best"), "a lost season beats nothing")
		check_eq(_app.bests.best(&"value_saved"), 1)
	SceneHarness.close(_scene)


func test_tips_follow_the_first_fire() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	var game := _start_season()
	_play(0.1)
	check_eq(coach.showing(), &"", "nothing to say until something burns")
	for step in 3000:
		if _hottest() != HexMap.NONE:
			break
		_play(0.1)
	_play(0.1)
	check_eq(coach.showing(), &"fire")
	_tap_region(_hottest())
	check(_app.tips.done(&"fire"), "tapping the fire does what the tip said")
	_play(0.1)
	check_eq(coach.showing(), &"crew")
	_hud.action_pressed.emit(CrisisHud.ASSIGN)
	check(_app.tips.done(&"crew"))
	check(game.free_crews() < game.total_crews())
	SceneHarness.close(_scene)


func test_what_happens_on_the_map_is_shown_happening() -> void:
	_open()
	var game := _start_season()
	_hud.speed_chosen.emit(4.0)
	for step in 600:
		if _hottest() != HexMap.NONE:
			break
		_play(0.1)
	var burning := _hottest()
	check(_view.shown(&"alarm") >= 1, "the first fire raises the alarm")
	check(_view.shown(&"sparks") >= 1 and _view.shown(&"flare") >= 1)
	_hud.speed_chosen.emit(0.0)
	_tap_region(burning)
	_hud.action_pressed.emit(CrisisHud.ASSIGN)
	check_eq(_view.shown(&"crew"), 1, "a crew sent is seen arriving")
	var drops := _view.shown(&"splash")
	_hud.action_pressed.emit(CrisisHud.DROP)
	check_eq(_view.shown(&"splash"), drops + 1, "a water drop is seen falling")
	_hud.action_pressed.emit(CrisisHud.DROP)
	check_eq(_view.shown(&"splash"), drops + 1, "one that is refused is not")
	var cut := HexMap.NONE
	for index in game.map.size():
		_tap_region(index)
		if SceneHarness.peek(_scene, &"_selected") != index:
			continue
		var budget := game.budget
		_hud.action_pressed.emit(CrisisHud.FIREBREAK)
		if game.budget < budget:
			cut = index
			break
	check(cut != HexMap.NONE, "a firebreak can be cut somewhere")
	check_eq(_view.shown(&"dust"), 1, "and is seen being dug")
	SceneHarness.close(_scene)


func test_a_lost_town_is_marked_where_it_stood() -> void:
	_open()
	var game := _start_season()
	_hud.speed_chosen.emit(4.0)
	for step in 6000:
		if game.towns_lost() > 0 or game.phase != CrisisGame.Phase.PLAYING:
			break
		_play(0.1)
	check(game.towns_lost() > 0, "left alone, a town is lost")
	check(_view.shown(&"ash") >= 1, "what burns out goes up in ash")
	var said := false
	for child in _hud.get_children():
		if child is Label and (child as Label).text == "Town lost":
			said = true
	check(said, "and the loss is named over the town")
	SceneHarness.close(_scene)


func test_a_new_season_waits_to_be_told_how_its_crews_travel() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.season_choice_open(), "the choice is put to the player")
	var buttons: Array = SceneHarness.peek(_hud, &"_choice_buttons")
	check_eq(buttons.size(), 2)
	check((buttons[0] as Button).text.begins_with("By air"))
	check((buttons[1] as Button).text.begins_with("By road"))
	_play(3.0)
	check_eq(_game().tick, 0, "nothing burns while the player is choosing")
	check_eq(_events.count(GameApp.GAME_STARTED), 0, "and no game has started yet")
	_tap_region(0)
	check_eq(SceneHarness.peek(_scene, &"_selected"), HexMap.NONE, "the map is not to be tapped")
	(buttons[0] as Button).pressed.emit()
	check(not _hud.season_choice_open(), "choosing closes it")
	check(not _game().dispatch, "by air is the season as it always was")
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	_play(1.0)
	check_eq(_game().tick, 2, "and time runs from the choice, not from before it")
	SceneHarness.close(_scene)


func test_leaving_for_the_menu_takes_the_choice_away() -> void:
	_open()
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.season_choice_open())
	_shell.menu_entered.emit()
	check(not _hud.season_choice_open(), "it does not wait over the menu")
	SceneHarness.close(_scene)


func test_by_road_a_crew_is_seen_driving_and_arrives_later() -> void:
	_open()
	var game := _start_season(true)
	check(game.dispatch, "by road is a dispatch season")
	check(game.map.has(game.station), "with a station")
	_tap_region(game.station)
	var status: Label = SceneHarness.peek(_hud, &"_region_status")
	check(status.text.contains("crew station"), "which the map names when tapped: %s" % status.text)
	_hud.speed_chosen.emit(4.0)
	var fire := HexMap.NONE
	for step in 600:
		fire = _hottest()
		if fire != HexMap.NONE and game.travel_ticks(fire) > 0:
			break
		_play(0.1)
	check(fire != HexMap.NONE, "a fire starts away from the station")
	_hud.speed_chosen.emit(0.0)
	_tap_region(fire)
	check(
		status.text.contains("a crew takes %d to get here" % game.travel_ticks(fire)), status.text
	)
	_hud.action_pressed.emit(CrisisHud.ASSIGN)
	check_eq(game.region(fire)["crews"], 0, "the crew is not there yet")
	check_eq(game.crews_on_the_road(), 1)
	check_eq(_view.travellers(), 1, "it is drawn on the road")
	check(status.text.contains("1 crew coming, here in"), status.text)
	var crews: Label = SceneHarness.peek(_hud, &"_crews")
	check(crews.text.contains("1 on the road"), crews.text)
	_hud.speed_chosen.emit(1.0)
	var arrived := false
	for step in 400:
		_play(0.1)
		if game.region(fire)["crews"] > 0 or not game.region(fire)["burning"]:
			arrived = true
			break
	check(arrived, "it gets there, or the fire is out first")
	if game.region(fire)["crews"] > 0:
		check_eq(_view.travellers(), 0, "and is then drawn at the fire, not on the road")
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
	check_eq(feel.music, MusicKit.TENSE, "the game asks for its tune")
	check(app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	check(app.settings.set_value(Feel.MUSIC_VOLUME, 0.25))
	check_near(feel.sounds.volume(SoundPlayer.MUSIC_BUS), 0.25, 1e-4, "which the music follows")
	SceneHarness.close(_scene)


func test_the_settings_give_up_their_heading_when_the_screen_is_short() -> void:
	_open()
	var app: GameApp = _scene.get_node("App")
	var heading: Label = SceneHarness.peek(_shell, &"_settings_heading")
	var scroll: ScrollContainer = SceneHarness.peek(_shell, &"_settings_scroll")
	_shell.call(&"_on_settings_pressed")
	FitCheck.settle(_scene)
	_shell.call(&"_fit_settings")
	check(heading.visible, "at the standard size the settings have their heading")
	var before := scroll.custom_minimum_size.y * 1.0
	check(app.settings.set_value(TextSize.KEY, TextSize.LARGEST))
	_shell.call(&"_fit_settings")
	check(not heading.visible, "at the largest it makes way for the settings themselves")
	var room := _scene.get_viewport().get_visible_rect().size.y
	check(scroll.custom_minimum_size.y > room * 0.5, "which get over half the screen")
	check(app.settings.set_value(TextSize.KEY, TextSize.STANDARD))
	_shell.call(&"_fit_settings")
	check(heading.visible, "and it comes back")
	check_near(scroll.custom_minimum_size.y, before, 0.5)
	SceneHarness.close(_scene)
