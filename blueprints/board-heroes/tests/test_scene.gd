extends TestCase
## The scene itself, played through the signals its HUD and shell send, with
## no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=11", "--language=en"]

var _scene: Node
var _hud: BoardHud
var _shell: AppShell
var _app: GameApp
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open() -> void:
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false
	# Pieces and dice are put in place at once, so turns take no time to show.
	_app.settings.set_value(Feel.REDUCED_MOTION, true)


## New game from the menu, then a hero and Start in the picker.
func _start_game(opponents: int = 3) -> BoardGame:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.setup_open(), "a new game opens the hero picker")
	# What the picker's Start button does.
	_hud.hide_setup()
	_hud.setup_done.emit(&"merchant", opponents)
	return _game()


func _game() -> BoardGame:
	return SceneHarness.peek(_scene, &"_game")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Presses the button a careful player would, when it is the player's turn.
func _press_for_the_player() -> void:
	var game := _game()
	if game.phase == BoardGame.Phase.OVER or game.player(game.current)["bot"]:
		return
	match game.suggest():
		&"roll":
			_hud.roll_pressed.emit()
		&"power":
			_hud.power_pressed.emit()
		&"accept":
			_hud.accept_pressed.emit()
		&"decline":
			_hud.decline_pressed.emit()


func test_the_menu_shows_a_board_nobody_has_chosen() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(_game() != null, "a board is drawn behind the menu")
	check(SceneHarness.peek(_scene, &"_demo"), "which is not a game to continue")
	SceneHarness.close(_scene)


func test_the_player_rolls_and_the_others_take_their_turns() -> void:
	_open()
	var game := _start_game()
	check_eq(game.player_count(), 4)
	check_eq(game.current, 0, "the player goes first")
	check(not game.player(0)["bot"])
	_hud.roll_pressed.emit()
	check(game.last_roll.size() > 0, "Roll rolls")
	for step in 200:
		if game.current != 0:
			break
		_press_for_the_player()
		_play(0.1)
	check(game.current != 0, "the turn passes on")
	var turn := game.turn
	_play(6.0)
	check(game.turn > turn, "computer players play without being asked")
	SceneHarness.close(_scene)


func test_a_whole_game_is_played_to_its_results() -> void:
	_open()
	_app.bests.submit(&"winning_worth", 1)
	var game := _start_game()
	for frame in 30000:
		if _shell.flow.screen == ShellFlow.Screen.RESULTS:
			break
		_press_for_the_player()
		_play(0.1)
	check_eq(game.phase, BoardGame.Phase.OVER, "the game ends")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	check(game.winner() != BoardGame.NO_ONE, "somebody wins")
	if game.player(game.winner())["bot"]:
		check(not _shell.results_text().contains("best"), "a lost game beats nothing")
		check_eq(_app.bests.best(&"winning_worth"), 1)
	else:
		check(_shell.results_text().contains("New best! It was 1"), _shell.results_text())
	check_eq(_events.count(GameApp.GAME_STARTED), 1, "the start was reported once")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1, "and so was the end")
	_shell.play_again_requested.emit()
	check(_hud.setup_open(), "Play again goes back to the hero picker")
	SceneHarness.close(_scene)


func test_tips_point_at_the_turn_buttons() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_start_game(1)
	_play(0.1)
	check_eq(coach.showing(), &"roll")
	_hud.roll_pressed.emit()
	check(_app.tips.done(&"roll"), "rolling does what the tip said")
	var game := _game()
	for step in 3000:
		if game.current == 0 and game.phase == BoardGame.Phase.DECIDE:
			break
		if game.current == 0 and game.phase == BoardGame.Phase.ROLL:
			_hud.roll_pressed.emit()
		_play(0.1)
	_play(0.5)
	check_eq(coach.showing(), &"buy", "the first offer is pointed out")
	_hud.accept_pressed.emit()
	check(_app.tips.done(&"buy"))
	SceneHarness.close(_scene)


func test_what_happens_in_a_game_is_shown_on_the_board() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, false)
	var game := _start_game()
	var view: BoardView = _scene.get_node("Board")
	for frame in 6000:
		if game.round_number > 6 or game.phase == BoardGame.Phase.OVER:
			break
		_press_for_the_player()
		_play(0.1)
	check(view.shown(&"land") > 0, "pieces raise dust where they land")
	check(view.shown(&"claim") > 0, "property that is bought is shown being claimed")
	check(view.shown(&"coins") > 0, "money that changes hands is shown flying")
	SceneHarness.close(_scene)


func test_a_continued_game_does_not_replay_what_happened() -> void:
	_open()
	var game := _start_game()
	for frame in 400:
		if game.round_number > 3:
			break
		_press_for_the_player()
		_play(0.1)
	_app.settings.set_value(Feel.REDUCED_MOTION, false)
	_scene.call(&"_show_game")
	var view: BoardView = _scene.get_node("Board")
	for kind: StringName in [&"land", &"claim", &"coins", &"raise"]:
		check_eq(view.shown(kind), 0, "%s is not shown for a board laid out again" % kind)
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
	check(_hud.setup_open(), "a new game opens the hero picker")
	check(not corner.visible, "the button in the corner is put away under the picker")
	_hud.pause_pressed.emit()
	check_eq(_shell.flow.screen, ShellFlow.Screen.PAUSED, "the picker's own button pauses")
	_shell.call(&"_on_resume_pressed")
	check_eq(_shell.flow.screen, ShellFlow.Screen.PLAYING)
	check(not corner.visible, "resuming leaves it away while the picker is open")
	_hud.hide_setup()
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
	check_eq(feel.music, MusicKit.PLAYFUL, "the game asks for its tune")
	check(app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	check(app.settings.set_value(Feel.MUSIC_VOLUME, 0.25))
	check_near(feel.sounds.volume(SoundPlayer.MUSIC_BUS), 0.25, 1e-4, "which the music follows")
	SceneHarness.close(_scene)
