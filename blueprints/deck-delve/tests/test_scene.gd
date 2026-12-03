extends TestCase
## The scene itself, played through its buttons and the signals its shell
## sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]

var _scene: Node
var _hud: DeckHud
var _shell: AppShell
var _app: GameApp
var _view: DeckView
## Every event the game has reported, in order.
var _events: Array[StringName] = []


func _open(arguments: PackedStringArray = ARGUMENTS) -> void:
	_events.clear()
	_scene = SceneHarness.open("res://main.tscn", arguments)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Stage")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_scene.get_node("Feel").enabled = false


func _start() -> DeckRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _run()


func _run() -> DeckRun:
	return SceneHarness.peek(_scene, &"_run")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Fells every enemy of the fight in progress but leaves one a hit from
## falling, and plays the first card that hurts to finish it.
func _win_fight() -> void:
	var battle := _run().battle
	for index in battle.enemies.size():
		battle.enemies[index]["health"] = 0 if index > 0 else 1
		battle.enemies[index]["block"] = 0
	battle.target = 0
	battle.energy = 9
	for index in battle.hand.size():
		var card := battle.content.card(battle.hand[index])
		if (card["effects"] as Array).any(func(e: Dictionary) -> bool: return e["do"] == &"damage"):
			_hud.card_pressed.emit(index)
			return
	battle.hand.append(&"strike")
	_scene.call(&"_after")
	_hud.card_pressed.emit(battle.hand.size() - 1)


## Whether a label with exactly this text is on the screen.
func _shows(text: String) -> bool:
	for node in _hud.find_children("*", "Label", true, false):
		if (node as Label).text == text and (node as Label).is_visible_in_tree():
			return true
	return false


func _label(index: int) -> String:
	return (_hud.find_children("*", "Label", true, false)[index] as Label).text


func test_a_fight_stands_behind_the_menu() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check(_view.enemy_count() >= 1, "enemies stand on the floor")
	check(not _scene.call(&"play_card", 0), "and no card can be played at them")
	check(not _scene.call(&"end_turn"))
	SceneHarness.close(_scene)


func test_a_new_game_deals_a_hand_and_shows_the_enemies() -> void:
	_open()
	var run := _start()
	check(_hud.visible)
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check_eq(_label(0), "Stage 1 of 9  ·  Fight")
	check_eq(_label(1), "70 / 70")
	check_eq(_hud.hand_count(), 5)
	check_eq(_hud.hand_card(0).title(), run.content.card(run.battle.hand[0])["name"])
	check(_hud.hand_card(5) == null)
	check_eq(_view.enemy_count(), run.battle.enemies.size())
	check(_view.aim_shown(), "a ring is under the enemy aimed at")
	var lines := _hud.enemy_lines(0)
	var first := run.battle.enemies[0]
	check_eq(lines[0], run.content.enemy(first["kind"])["name"])
	check_eq(lines[1], "%d / %d" % [first["health"], first["full"]])
	check_eq(lines[2], _hud.intent_text(run.battle.intent(0)), "and what it will do")
	check(lines[2].begins_with("Attacks") or lines[2].begins_with("Blocks"), lines[2])
	SceneHarness.close(_scene)


func test_a_card_pressed_is_played_and_what_cannot_be_paid_for_is_greyed() -> void:
	_open()
	var run := _start()
	var battle := run.battle
	battle.hand = [&"strike", &"heavy_blow", &"guard", &"strike"] as Array[StringName]
	battle.enemies[0]["health"] = 50
	_scene.call(&"_after")
	check_eq(_hud.hand_count(), 4)
	_hud.hand_card(0).pressed.emit()
	check_eq(battle.enemies[0]["health"], 44)
	check_eq(battle.energy, 2)
	check_eq(_hud.hand_count(), 3, "the hand drawn is one card shorter")
	check(_label(1).begins_with("70"))
	_hud.card_pressed.emit(1)
	check_eq(battle.block, 5)
	check(_shows("Block 5"), "the block shows")
	check(_hud.hand_card(0).disabled, "one energy left will not pay for a heavy blow")
	check(not _hud.hand_card(1).disabled)
	check(not _scene.call(&"play_card", 0))
	check_eq(battle.hand.size(), 2)
	SceneHarness.close(_scene)


func test_pressing_an_enemy_aims_at_it() -> void:
	_open()
	var run := _start()
	run.battle.enemies.append(run.battle.enemies[0].duplicate(true))
	_view.show_battle(run.battle)
	_scene.call(&"_after")
	check(_hud.enemy_panel(1) != null)
	_hud.enemy_pressed.emit(1)
	check_eq(run.battle.target, 1)
	run.battle.hand = [&"strike"] as Array[StringName]
	var before: int = run.battle.enemies[1]["health"]
	_scene.call(&"play_card", 0)
	check_eq(run.battle.enemies[1]["health"], before - 6)
	check(not _scene.call(&"aim", 7), "nobody there")
	SceneHarness.close(_scene)


func test_ending_the_turn_lets_the_enemies_act() -> void:
	_open()
	var run := _start()
	var battle := run.battle
	var coming := battle.incoming()
	check(not _hud.end_turn_button().disabled)
	_hud.end_turn_pressed.emit()
	check_eq(battle.turn, 2)
	check_eq(battle.health, 70 - coming)
	check_eq(_label(1), "%d / 70" % battle.health)
	check_eq(_hud.hand_count(), 5, "and a new hand is dealt")
	SceneHarness.close(_scene)


func test_a_fight_won_offers_cards_and_taking_one_goes_on() -> void:
	_open()
	var run := _start()
	_win_fight()
	check(run.battle.is_won)
	check(not _hud.reward_open(), "the floor is looked at for a moment first")
	check(not _scene.call(&"end_turn"), "and nothing more is played")
	_play(1.0)
	check_eq(run.state, DeckRun.State.REWARD)
	check(_hud.reward_open())
	check(not _shell.pause_button_shown, "the sheet has a pause button of its own")
	check_eq(_view.standing_count(), 0)
	check_eq(_hud.reward_card(1).title(), run.content.card(run.offers[1])["name"])
	var wanted := run.offers[1]
	_hud.reward_card(1).pressed.emit()
	check_eq(run.deck.back(), wanted)
	check_eq(run.stage, 1)
	check(not _hud.sheet_open())
	check(_shell.pause_button_shown)
	check_eq(_label(0), "Stage 2 of 9  ·  Fight")
	check_eq(run.state, DeckRun.State.BATTLE)
	check_eq(_view.standing_count(), run.battle.enemies.size(), "the next enemies stand ready")
	check_eq(_hud.hand_count(), 5)
	SceneHarness.close(_scene)


func test_the_cards_on_offer_can_be_passed_over() -> void:
	_open()
	var run := _start()
	_win_fight()
	_play(1.0)
	_hud.reward_pressed.emit(-1)
	check_eq(run.deck.size(), 10)
	check_eq(run.stage, 1)
	SceneHarness.close(_scene)


func test_a_rest_gives_health_back_or_forgets_a_card() -> void:
	_open()
	_scene.call(&"debug_rest")
	var run := _run()
	check_eq(run.state, DeckRun.State.REST)
	check(_hud.rest_open())
	check(_view.rest_shown(), "there is a fire to sit by")
	check_eq(_hud.hand_count(), 0)
	check_eq(_label(0), "Stage 3 of 9  ·  Rest")
	check_eq(_hud.rest_button().text, "Rest  ·  %d health back" % run.rest_amount())
	var health := run.health
	var back := run.rest_amount()
	_hud.rest_pressed.emit()
	check_eq(run.health, health + back)
	check_eq(run.stage, 3)
	check(not _hud.sheet_open())
	check(not _view.rest_shown())

	_scene.call(&"debug_rest")
	run = _run()
	_hud.forget_pressed.emit()
	check(_hud.deck_open() and not _hud.rest_open())
	var size := run.deck.size()
	var gone := run.deck[2]
	check_eq(_hud.deck_card(2).title(), run.content.card(gone)["name"])
	_hud.deck_card(2).pressed.emit()
	check_eq(run.deck.size(), size - 1)
	check_eq(run.stage, 3)
	check(not _hud.sheet_open())
	SceneHarness.close(_scene)


func test_the_deck_can_be_looked_at_and_closing_it_goes_back() -> void:
	_open()
	var run := _start()
	_hud.deck_pressed.emit()
	check(_hud.deck_open())
	check(_hud.deck_card(run.deck.size() - 1) != null and _hud.deck_card(run.deck.size()) == null)
	check(not _scene.call(&"play_card", 0), "no card is played behind it")
	var size := run.deck.size()
	_hud.deck_card(0).pressed.emit()
	check_eq(run.deck.size(), size, "looking is not forgetting")
	_hud.close_sheets()
	check(_scene.call(&"play_card", 0))
	_scene.call(&"debug_rest")
	_hud.forget_pressed.emit()
	_hud.close_sheets()
	_hud.sheet_shown.emit(false)
	check(_hud.rest_open(), "closed without forgetting, the rest is still to be used")
	SceneHarness.close(_scene)


func test_falling_in_a_fight_ends_in_the_results() -> void:
	_open()
	var run := _start()
	run.battle.health = 1
	_hud.end_turn_pressed.emit()
	if not run.battle.is_lost:
		_hud.end_turn_pressed.emit()
	check(run.battle.is_lost)
	_play(1.0)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	var text := _shell.results_text()
	check(text.contains("You fell at stage 1 of 9."), text)
	check(text.contains("0 fights won with a deck of 10 cards."), text)
	check(text.contains("Delve 2026"), text)
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	SceneHarness.close(_scene)


func test_the_pilot_can_play_a_run_to_its_end_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_finish")
	check(_run().is_over())
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	check(_app.bests.best(&"stage") >= 5)
	_shell.play_again_requested.emit()
	_shell.start_playing()
	check_eq(_run().stage, 0, "Play again is a new delve")
	check_eq(_hud.hand_count(), 5)
	_scene.call(&"debug_stage", 4)
	check_eq(_run().stage, 4)
	check_eq(_run().battle.turn, 2)
	_scene.call(&"debug_reward")
	check(_hud.reward_open())
	_scene.call(&"debug_deck")
	check(_hud.deck_open())
	_scene.call(&"debug_fresh")
	check_eq(_run().battle.turn, 1)
	SceneHarness.close(_scene)


func test_a_run_is_saved_at_each_stage_and_continued_from_there() -> void:
	var saving: PackedStringArray = ["--seed=2026", "--language=en"]
	_open(saving)
	_app.erase_game(&"run")
	_scene.call(&"_on_menu_entered")
	var run := _start()
	_win_fight()
	_play(1.0)
	_hud.reward_pressed.emit(0)
	var deck := run.deck.duplicate()
	var health := run.health
	var hand := run.battle.hand.duplicate()
	_hud.card_pressed.emit(0)
	SceneHarness.close(_scene)

	_open(saving)
	check(SceneHarness.peek(_shell, &"_can_continue"), "there is a run to continue")
	_shell.start_playing()
	_shell.continue_requested.emit()
	run = _run()
	check_eq(run.stage, 1)
	check_eq(run.deck, deck)
	check_eq(run.health, health)
	check_eq(run.battle.hand, hand, "the fight it was in begins afresh, with the same hand")
	run.battle.health = 1
	for turn in 3:
		if not run.battle.is_lost:
			_hud.end_turn_pressed.emit()
	_play(1.0)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS)
	_shell.call(&"_on_menu_pressed")
	check(not SceneHarness.peek(_shell, &"_can_continue"), "a run ended is not kept")
	_app.erase_game(&"run")
	_app.erase_game(&"bests")
	SceneHarness.close(_scene)


func test_tips_teach_the_card_the_enemy_and_the_turn() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	_start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"card")
	_hud.card_pressed.emit(0)
	_play(0.1)
	check_eq(coach.showing(), &"intent")
	_hud.enemy_pressed.emit(0)
	_play(0.1)
	check_eq(coach.showing(), &"turn")
	_hud.end_turn_pressed.emit()
	check(_app.tips.pending().is_empty())
	SceneHarness.close(_scene)


func test_reduced_motion_skips_the_wait_after_a_fight() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	_start()
	_win_fight()
	_play(0.1)
	check(_hud.reward_open(), "the cards are offered at once")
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


func test_a_debug_build_can_be_opened_straight_into_a_stage() -> void:
	_scene = SceneHarness.open(
		"res://main.tscn", ARGUMENTS + PackedStringArray(["--show=debug_stage:3"])
	)
	_app = _scene.get_node("App")
	check(_app.show_requested(_scene))
	check_eq(_run().stage, 3)
	SceneHarness.close(_scene)
