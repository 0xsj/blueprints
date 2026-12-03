extends TestCase
## The scene itself, played through its touches, its buttons and the
## signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]

var _scene: Node
var _hud: MergeHud
var _shell: AppShell
var _app: GameApp
var _view: MergeView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open(arguments: PackedStringArray = ARGUMENTS) -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", arguments)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Board")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


func _start() -> MergeGame:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _game()


func _game() -> MergeGame:
	return SceneHarness.peek(_scene, &"_game")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


func _put(at: Vector2i, chain: StringName, tier: int) -> void:
	var game := _game()
	game.cells[at.y * game.content.columns + at.x] = {"chain": chain, "tier": tier}
	_scene.call(&"_after")


## Where on the screen the middle of a square is.
func _screen(at: Vector2i) -> Vector2:
	return (_scene.get_node("Camera") as Camera3D).unproject_position(_view.spot(at))


func _touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


func _drag(at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = at
	_scene.call(&"_unhandled_input", event)


func _shows(text: String) -> bool:
	for node in _hud.find_children("*", "Label", true, false):
		if (node as Label).text == text and (node as Label).is_visible_in_tree():
			return true
	return false


func test_a_board_lies_behind_the_menu() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check(not _scene.call(&"spawn", &"garden"), "and no crate can be used")
	check_eq(_view.token_count(), 0)
	SceneHarness.close(_scene)


func test_a_new_game_shows_the_energy_the_orders_and_the_crates() -> void:
	_open()
	var game := _start()
	check(_hud.visible)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check(_shows("Level 1"))
	check(_shows("Energy: 40 of 40"))
	check(_shows("Coins: 0"))
	check(not _hud.crate_button(&"garden").disabled)
	check_eq(_hud.crate_button(&"garden").text, "Seed box")
	check(_hud.crate_button(&"bakery").disabled, "the second chain is not open yet")
	check_eq(_hud.crate_button(&"bakery").text, "Flour sack  ·  level 3")
	check(_hud.buy_button().disabled, "full energy and no coins")
	for index in game.orders.size():
		var first: Dictionary = game.orders[index]["wants"][0]
		var named := game.content.item_name(first["chain"], first["tier"])
		check(_hud.order_text(index).begins_with("%s (%d)" % [named, first["tier"]]))
		check(_hud.deliver_button(index).disabled, "nothing to hand over yet")
	check(_hud.deliver_button(3) == null)
	SceneHarness.close(_scene)


func test_a_crate_pressed_puts_a_token_on_the_board() -> void:
	_open()
	var game := _start()
	_hud.crate_button(&"garden").pressed.emit()
	check_eq(game.free_cells(), 34)
	check_eq(_view.token_count(), 1)
	check(_shows("Energy: 39 of 40"))
	check(_shows("One more in 0:30"))
	check(not _scene.call(&"spawn", &"bakery"), "a locked crate gives nothing")
	check_eq(_view.token_count(), 1)
	SceneHarness.close(_scene)


func test_dragging_a_thing_onto_its_like_merges_them() -> void:
	_open()
	var game := _start()
	_put(Vector2i(1, 1), &"garden", 1)
	_put(Vector2i(4, 3), &"garden", 1)
	_touch(_screen(Vector2i(1, 1)), true)
	_drag(_screen(Vector2i(2, 2)))
	check(_view.is_lifting(), "the token is picked up")
	_drag(_screen(Vector2i(4, 3)))
	_touch(_screen(Vector2i(4, 3)), false)
	check_eq(game.item_at(Vector2i(4, 3)), {"chain": &"garden", "tier": 2})
	check(game.item_at(Vector2i(1, 1)).is_empty())
	check_eq(_view.token_count(), 1)
	check(not _view.is_lifting())
	check(_hud.chosen_shown(), "what was made is chosen")
	check_eq(_hud.chosen_text(), "Sprout  ·  2 of 8")
	SceneHarness.close(_scene)


func test_dragging_onto_an_empty_square_moves_and_off_the_board_puts_back() -> void:
	_open()
	var game := _start()
	_put(Vector2i(0, 0), &"garden", 3)
	_touch(_screen(Vector2i(0, 0)), true)
	_drag(_screen(Vector2i(3, 2)))
	_touch(_screen(Vector2i(3, 2)), false)
	check_eq(game.item_at(Vector2i(3, 2))["tier"], 3)
	_touch(_screen(Vector2i(3, 2)), true)
	_drag(Vector2(30, 700))
	_touch(Vector2(30, 700), false)
	check_eq(game.item_at(Vector2i(3, 2))["tier"], 3, "it is where it was")
	check(_view.token_at(Vector2i(3, 2)).position.is_equal_approx(_view.spot(Vector2i(3, 2))))
	SceneHarness.close(_scene)


func test_a_tap_chooses_a_thing_and_it_can_be_sold() -> void:
	_open()
	var game := _start()
	_put(Vector2i(2, 2), &"garden", 4)
	check(not _hud.chosen_shown())
	_touch(_screen(Vector2i(2, 2)), true)
	_touch(_screen(Vector2i(2, 2)) + Vector2(3, 2), false)
	check(_hud.chosen_shown())
	check(_view.mark_shown())
	check_eq(_hud.chosen_text(), "Bush  ·  4 of 8")
	check_eq(_hud.sell_button().text, "Sell  ·  4")
	_hud.sell_pressed.emit()
	check(game.item_at(Vector2i(2, 2)).is_empty())
	check_eq(game.coins, 4)
	check(not _hud.chosen_shown() and not _view.mark_shown())
	check(_shows("Coins: 4"))
	_touch(_screen(Vector2i(5, 1)), true)
	_touch(_screen(Vector2i(5, 1)), false)
	check(not _hud.chosen_shown(), "an empty square chooses nothing")
	check(not _scene.call(&"sell"))
	SceneHarness.close(_scene)


func test_an_order_is_handed_over_when_the_board_has_it() -> void:
	_open()
	var game := _start()
	game.orders[0]["wants"] = [{"chain": &"garden", "tier": 2}]
	game.orders[0]["coins"] = 2
	game.orders[0]["xp"] = 2
	_put(Vector2i(3, 3), &"garden", 2)
	check(not _hud.deliver_button(0).disabled)
	var before: int = game.orders[0]["id"]
	_hud.deliver_button(0).pressed.emit()
	check_eq(game.delivered, 1)
	check(game.item_at(Vector2i(3, 3)).is_empty())
	check(_shows("Coins: 2"))
	check(game.orders[0]["id"] != before)
	check(_events.has(&"order_delivered"))
	check(not _scene.call(&"deliver", 0) or game.delivered == 2, "not twice for one thing")
	SceneHarness.close(_scene)


func test_gaining_a_level_opens_the_second_crate() -> void:
	_open()
	var game := _start()
	game._gain(1000)
	_scene.call(&"_after")
	check(game.level >= 3)
	check(_shows("Level %d" % game.level))
	check(not _hud.crate_button(&"bakery").disabled)
	check_eq(_hud.crate_button(&"bakery").text, "Flour sack")
	check(_events.has(&"level_up"))
	check_eq(_app.bests.best(&"level"), game.level)
	SceneHarness.close(_scene)


func test_energy_comes_back_as_time_goes_by_and_can_be_bought() -> void:
	_open()
	var game := _start()
	game.energy = 0
	_scene.call(&"_after")
	check(_hud.crate_button(&"garden").disabled, "no energy, no crate")
	_play(31.0)
	check_eq(game.energy, 1)
	check(_shows("Energy: 1 of 40"), "and the screen keeps up")
	check(not _hud.crate_button(&"garden").disabled)
	game.coins = 50
	_scene.call(&"_after")
	check(not _hud.buy_button().disabled)
	_hud.buy_energy_pressed.emit()
	check_eq(game.energy, 11)
	check_eq(game.coins, 10)
	check(_hud.buy_button().disabled, "not enough coins for another")
	SceneHarness.close(_scene)


func test_nothing_happens_on_the_menu_or_while_paused() -> void:
	_open()
	var game := _start()
	game.energy = 0
	_shell.call(&"_on_pause_pressed")
	_play(120.0)
	check_eq(game.energy, 0, "time stands still while paused")
	_shell.call(&"_on_menu_pressed")
	check(not _hud.visible)
	check(not _scene.call(&"spawn", &"garden"))
	SceneHarness.close(_scene)


func test_time_away_is_worked_out_from_two_clocks() -> void:
	_open()
	var main := _scene
	check_near(main.call(&"away_seconds", 1000.0, 1600.0), 600.0)
	check_near(main.call(&"away_seconds", 1600, 1000.0), 0.0, 1e-9, "a clock set back is no time")
	check_near(main.call(&"away_seconds", null, 1000.0), 0.0)
	check_near(main.call(&"away_seconds", "soon", 1000.0), 0.0)
	check_near(main.call(&"away_seconds", NAN, 1000.0), 0.0)
	check_near(main.call(&"away_seconds", 0.0, 1.0e12), MergeGame.MOST_AWAY, 1.0, "held to a week")
	SceneHarness.close(_scene)


func test_the_board_is_saved_and_continued_with_the_time_away_made_up() -> void:
	var saving: PackedStringArray = ["--seed=2026", "--language=en"]
	_open(saving)
	_app.erase_game(&"game")
	var game := _start()
	_hud.crate_button(&"garden").pressed.emit()
	_hud.crate_button(&"garden").pressed.emit()
	var cells := game.cells.duplicate(true)
	game.energy = 3
	_scene.call(&"_after")
	# As if it had been saved five minutes ago.
	var saved: Dictionary = _app.read_game(&"game").value()
	saved["saved_at"] = Time.get_unix_time_from_system() - 300.0
	_app.write_game(&"game", saved)
	SceneHarness.close(_scene)

	_open(saving)
	check(SceneHarness.peek(_shell, &"_can_continue"), "there is a board to continue")
	check_eq(_game().cells, cells, "it lies behind the menu as it was left")
	check_eq(_game().energy, 3 + 10, "with ten energy for five minutes away")
	_shell.start_playing()
	_shell.continue_requested.emit()
	check(_hud.visible)
	check_eq(_view.token_count(), 2)
	_shell.call(&"_on_pause_pressed")
	_shell.call(&"_on_menu_pressed")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq(_game().free_cells(), 35, "a new game is an empty board")
	_app.erase_game(&"game")
	_app.erase_game(&"bests")
	SceneHarness.close(_scene)


func test_tips_teach_the_crate_the_merge_and_the_order() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	var game := _start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"crate")
	_hud.crate_button(&"garden").pressed.emit()
	_play(0.1)
	check_eq(coach.showing(), &"order", "merging waits until two things are alike")
	_put(Vector2i(0, 0), &"garden", 1)
	_put(Vector2i(6, 4), &"garden", 1)
	_play(0.1)
	check_eq(coach.showing(), &"merge")
	_scene.call(&"move", Vector2i(0, 0), Vector2i(6, 4))
	_play(0.1)
	check_eq(coach.showing(), &"order")
	game.orders[0]["wants"] = [{"chain": &"garden", "tier": 2}]
	_scene.call(&"deliver", 0)
	check(_app.tips.pending().is_empty())
	SceneHarness.close(_scene)


func test_the_pilot_can_fill_a_board_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_played", 30)
	var game := _game()
	check(game.level >= 4)
	check(_view.token_count() >= 8, "there are things on the board to see")
	check_eq(_view.token_count(), 35 - game.free_cells())
	check(_hud.chosen_shown())
	_scene.call(&"debug_fresh")
	check_eq(_game().free_cells(), 35)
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


func test_a_debug_build_can_be_opened_straight_into_a_board() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_played:20"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check(_game().delivered > 3)
	SceneHarness.close(_scene)
