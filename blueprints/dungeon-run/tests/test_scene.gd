extends TestCase
## The scene itself, played through the signals its HUD, camera and shell
## send, with no window and no real time.

const PARTY: Array = ["warden", "mender", "blade", "pyre"]
const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=7", "--language=en"]

var _scene: Node
var _hud: DungeonHud
var _shell: AppShell
var _app: GameApp
## Every event the game has reported, in order.
var _events: Array[StringName] = []
var _rig: OrbitCameraRig
var _view: DungeonView


func _open() -> void:
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_rig = _scene.get_node("CameraRig")
	_view = _scene.get_node("Dungeon")
	_scene.get_node("Feel").enabled = false


## New game from the menu, then Start on the screen where a run is chosen.
func _start_run(level: int = 1) -> DungeonRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.setup_open(), "a new game opens the choice of run")
	_hud.setup_done.emit(&"crypt", level, PARTY)
	check(not _hud.setup_open(), "starting closes it")
	return _run()


func _run() -> DungeonRun:
	return SceneHarness.peek(_scene, &"_run")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _view, _app], seconds)


func _tap_enemy(id: int) -> void:
	var body := _view.enemy_top(id) - Vector3(0.0, 1.4, 0.0)
	_rig.tapped.emit(_rig.camera.unproject_position(body))


## Does what the suggested leader would, through the HUD and the camera.
func _lead() -> void:
	var run := _run()
	for action in 6:
		var wanted := DungeonLeader.suggest(run, 2)
		match wanted.get("do", &""):
			&"pull":
				_tap_enemy(run.pack(wanted["pack"])["enemies"][0])
			&"focus":
				_tap_enemy(wanted["enemy"])
				if run.focus() != wanted["enemy"]:
					return
			&"ability":
				_hud.ability_pressed.emit(wanted["hero"])
			&"advance":
				_hud.advance_pressed.emit()
			_:
				return


func test_the_game_opens_on_its_menu_with_a_room_behind_it() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible, "the HUD waits for play")
	check(_run() != null, "a room is drawn behind the menu")
	check(_view.enemies_shown() > 0)
	check(_scene.get_tree().paused, "nothing moves behind the menu")
	SceneHarness.close(_scene)


func test_a_tap_pulls_a_pack_and_time_fights_it() -> void:
	_open()
	var run := _start_run()
	check_eq(run.level, 1)
	check_eq(run.party(), [&"warden", &"mender", &"blade", &"pyre"] as Array[StringName])
	_play(2.0)
	check_eq(run.tick, 4, "two ticks a second")
	_tap_enemy(0)
	check_eq(run.engaged(), [0, 1, 2] as Array[int], "the whole pack comes")
	_tap_enemy(1)
	check_eq(run.focus(), 1, "a tap on an enemy in the fight targets it")
	var before: int = run.enemy(1)["health"]
	_play(1.0)
	check(run.enemy(1)["health"] < before, "the party hits its target")
	_hud.ability_pressed.emit(0)
	check(run.hero(0)["cooldown"] > 0, "an ability is used from its card")
	SceneHarness.close(_scene)


func test_a_fight_shows_its_blows() -> void:
	_open()
	var losses: Array[int] = []
	var deaths := [0]
	_view.struck.connect(
		func(_at: Vector3, change: int, hero: bool) -> void:
			if not hero:
				losses.append(change)
	)
	_view.fell.connect(func(_at: Vector3, _boss: bool) -> void: deaths[0] += 1)
	var run := _start_run()
	_tap_enemy(0)
	_play(0.5)
	check(not losses.is_empty() and losses[0] < 0, "the target's loss is put over its head")
	var leaning := 0
	for frame in 4:
		_play(0.1)
		leaning = maxi(leaning, _view.striking())
	check(leaning > 0, "figures lean into their blows")
	for tick in 60:
		if not run.in_combat():
			break
		_play(0.5)
	check_eq(deaths[0], 3, "each enemy's fall is announced once")

	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	_tap_enemy(run.pack(1)["enemies"][0])
	check(run.in_combat())
	leaning = 0
	for frame in 10:
		_play(0.1)
		leaning = maxi(leaning, _view.striking())
	check_eq(leaning, 0, "with reduced motion nobody moves")
	check(losses.size() > 3, "but the numbers are still shown")
	SceneHarness.close(_scene)


func test_a_whole_run_is_played_to_its_results() -> void:
	_open()
	var run := _start_run()
	for tick in 1500:
		if run.phase != DungeonRun.Phase.PLAYING:
			break
		_lead()
		_play(0.5)
	check_eq(run.phase, DungeonRun.Phase.DONE, "the dungeon is cleared")
	check_eq(run.section, run.section_count() - 1, "the party walked to the last room")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	var progress: KeystoneProgress = SceneHarness.peek(_scene, &"_progress")
	check_eq(progress.key_level, 1 + run.result()["key_change"], "the result moved the key")
	check(run.result()["timed"], "the leader is in time at level 1")
	check_eq(progress.valor, run.result()["valor"])
	check_eq(_events.count(GameApp.GAME_STARTED), 1, "the start was reported once")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and so was the end")
	_shell.play_again_requested.emit()
	check(_hud.setup_open(), "Play again goes back to choosing a run")
	SceneHarness.close(_scene)


func test_giving_up_ends_the_run_and_costs_nothing_at_the_first_level() -> void:
	_open()
	var run := _start_run()
	_play(1.0)
	_hud.give_up_pressed.emit()
	check_eq(run.phase, DungeonRun.Phase.ABANDONED)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	var progress: KeystoneProgress = SceneHarness.peek(_scene, &"_progress")
	check_eq(progress.key_level, 1)
	var tick := run.tick
	_play(1.0)
	check_eq(run.tick, tick, "time has stopped")
	SceneHarness.close(_scene)


func test_a_champion_is_pointed_out_before_and_after_it_is_pulled() -> void:
	_open()
	var run := _start_run()
	var champion := DungeonRun.NONE
	for seed_value in 200:
		check(_scene.start_run(&"crypt", 1, PARTY, seed_value))
		run = _run()
		for id: int in run.pack(0)["enemies"]:
			if run.enemy(id)["champion"]:
				champion = id
		if champion != DungeonRun.NONE:
			break
	check(champion != DungeonRun.NONE, "some seed puts a champion in the first pack")
	_play(0.2)
	var waiting := _view.marks(_rig.camera).filter(
		func(mark: Dictionary) -> bool: return mark["champion"]
	)
	check(not waiting.is_empty(), "a champion is marked while its pack only waits")
	var others := _view.marks(_rig.camera).filter(
		func(mark: Dictionary) -> bool: return not mark["champion"] and not mark["hero"]
	)
	check_eq(others.size(), 0, "and nothing else that waits is")

	_tap_enemy(champion)
	check(run.in_combat(), "tapping it pulls its pack")
	var said: Dictionary = run.feed()[-1]
	check_eq(said["kind"], &"pull_champion")
	check(_hud.feed_line(said).contains("champion"), "and the feed says who came")
	_play(0.5)
	check(run.enemy(champion)["max_health"] > run.enemy(champion)["health"], "it can be hurt")
	SceneHarness.close(_scene)


func test_tips_are_told_in_turn_and_done_by_doing() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"", "no tip over the menu")
	var run := _start_run()
	_play(0.1)
	check_eq(coach.showing(), &"goal")
	coach.dismissed.emit(&"goal")
	_play(0.1)
	check_eq(coach.showing(), &"pull", "OK moves on to the next")
	_tap_enemy(0)
	check(_app.tips.done(&"pull"), "pulling does what the tip said")
	_play(0.1)
	check_eq(coach.showing(), &"ability", "in a fight the next tip applies")
	_hud.ability_pressed.emit(0)
	check(_app.tips.done(&"ability"))
	check(run.in_combat())

	_app.settings.set_value(GameApp.TIPS, false)
	_play(0.1)
	check_eq(coach.showing(), &"", "tips can be turned off")
	_app.settings.set_value(GameApp.TIPS, true)
	check_eq(_app.tips.pending().size(), 5, "and turned back on from the start")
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


func test_the_picker_has_its_own_pause_button_and_hides_the_shells() -> void:
	_open()
	var corner: Button = SceneHarness.peek(_shell, &"_pause_button")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.setup_open(), "a new game opens the choice of run")
	check(not corner.visible, "the button in the corner is put away under the picker")
	_hud.pause_pressed.emit()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "the picker's own button pauses")
	_shell.call(&"_on_resume_pressed")
	check_eq(_shell.flow.screen, ShellFlow.Screen.PLAYING)
	check(not corner.visible, "resuming leaves it away while the picker is open")
	_hud.close_setup()
	check(corner.visible, "and it comes back when the picker closes")
	_shell.pause_button_shown = false
	_shell.pause()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "a game can pause by itself")
	_shell.call(&"_on_resume_pressed")
	check(not corner.visible, "and keep the corner clear for as long as it likes")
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
	check_eq(feel.music, MusicKit.DARK, "the game asks for its tune")
	check(app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	check(app.settings.set_value(Feel.MUSIC_VOLUME, 0.25))
	check_near(feel.sounds.volume(SoundPlayer.MUSIC_BUS), 0.25, 1e-4, "which the music follows")
	SceneHarness.close(_scene)
