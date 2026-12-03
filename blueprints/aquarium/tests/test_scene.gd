extends TestCase
## The scene itself, played through the signals its HUD, camera and shell
## send, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--seed=2026", "--language=en"]
const NONE := AquariumGame.NONE

var _scene: Node
var _hud: AquariumHud
var _shell: AppShell
var _app: GameApp
## Every event the game has reported, in order.
var _events: Array[StringName] = []
var _rig: OrbitCameraRig
var _view: AquariumView


## A store for the test: it holds each offer until told how it went. The
## game is given it as any store would be, through the app's offers.
class Shop:
	extends OfferProvider
	var waiting: Array[Callable] = []
	## What this player has here, and what the shop knows they bought.
	var has := {}
	var bought_before: Array[StringName] = []

	func owns(id: StringName) -> bool:
		return has.has(id)

	func restore(done: Callable) -> void:
		for id in bought_before:
			has[id] = true
		done.call()

	## Answers the oldest payment still open, as paid for or not.
	func settle(id: StringName, paid: bool) -> void:
		if paid:
			has[id] = true
		waiting.pop_front().call(paid)

	func can_take(_offer: Dictionary) -> bool:
		return true

	func label(offer: Dictionary) -> String:
		return "Watch" if offer["kind"] == Offers.Kind.REWARD else "0.99"

	func take(_offer: Dictionary, done: Callable) -> void:
		waiting.append(done)


func _open() -> void:
	_scene = SceneHarness.open("res://main.tscn", ARGUMENTS)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	_rig = _scene.get_node("CameraRig")
	_view = _scene.get_node("Tanks")
	_scene.get_node("Feel").enabled = false


func _start() -> AquariumGame:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _game()


func _game() -> AquariumGame:
	return SceneHarness.peek(_scene, &"_game")


func _selected() -> int:
	return SceneHarness.peek(_scene, &"_selected")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app], seconds)


## Taps the middle of a tank, or of the empty spot where one would stand.
func _tap_slot(index: int) -> void:
	var middle := _view.slot_top(index) - Vector3(0.0, 0.9, 0.0)
	_rig.tapped.emit(_rig.camera.unproject_position(middle))


## Does what the suggested keeper would, through the HUD and the camera.
func _keep() -> void:
	var game := _game()
	for action in 4:
		var wanted := game.suggest()
		var tank: int = wanted.get("tank", NONE)
		if tank != NONE and _selected() != tank:
			_tap_slot(tank)
		match wanted.get("do", &""):
			&"feed":
				_hud.feed_pressed.emit()
			&"clean":
				_hud.clean_pressed.emit()
			&"buy_creature":
				_hud.creature_chosen.emit(wanted["species"])
			&"buy_tank":
				_tap_slot(game.tank_count())
				_hud.tank_chosen.emit(wanted["kind"])
			&"replace_tank":
				_hud.tank_chosen.emit(wanted["kind"])
			&"buy_upgrade":
				_hud.upgrade_pressed.emit(wanted["upgrade"])
			_:
				return


func test_a_new_aquarium_opens_on_its_first_tank() -> void:
	_open()
	check(SceneHarness.peek(_scene, &"_demo"), "the menu shows an aquarium nobody started")
	var game := _start()
	check(not SceneHarness.peek(_scene, &"_demo"))
	check_eq(game.creature_count(), 0)
	check_eq(_selected(), 0, "its first tank is open")
	_hud.creature_chosen.emit(game.definitions.species_ids[0])
	check_eq(game.creature_count(), 1, "a creature is bought from the list")
	check_eq(_view.shown_in(0), 1, "and swims in the tank")
	_hud.slot_closed.emit()
	check_eq(_selected(), NONE)
	_tap_slot(0)
	check_eq(_selected(), 0, "a tap on a tank opens it")
	_tap_slot(1)
	check_eq(_selected(), 1, "and a tap on an empty spot offers a tank")
	SceneHarness.close(_scene)


func test_time_passes_a_tick_a_second_while_playing() -> void:
	_open()
	var game := _start()
	_play(5.5)
	check_eq(game.tick, 5)
	SceneHarness.close(_scene)


func test_ten_minutes_of_keeping_grow_the_aquarium() -> void:
	_open()
	var game := _start()
	for second in 600:
		_keep()
		_play(1.0)
	check(game.tick >= 598, "ten minutes passed: tick %d" % game.tick)
	check(game.creature_count() >= 8, "creatures were bought: %d" % game.creature_count())
	check(game.tank_count() >= 2, "and a second tank")
	var done := 0
	for goal in game.goals():
		if goal["done"]:
			done += 1
	check(done >= 5, "%d goals were met" % done)
	var left := game.feed().filter(func(e: Dictionary) -> bool: return e["kind"] == &"left")
	check(left.is_empty(), "nobody was neglected")
	check_eq(_events.count(GameApp.GAME_STARTED), 1, "the start was reported once")
	check(_events.count(&"goal_met") >= 3, "and goals as they were met")
	check(_view.shown(&"splash") >= 8, "arrivals were shown splashing in")
	check(_view.shown(&"tank") >= 1, "the second tank was shown dropping in")
	check(_view.shown(&"cheer") >= 3, "goals were cheered in the tanks")
	check(_view.shown(&"coin") >= 20, "and takings rose from the tanks as coins")
	check(_view.shown(&"coin") <= 150, "though not at every tick")
	for index in game.tank_count():
		var living: Array = game.tank(index)["creatures"]
		check_eq(_view.shown_in(index), living.size(), "tank %d shows who lives there" % index)
	SceneHarness.close(_scene)


func test_time_away_is_made_up_on_coming_back() -> void:
	_open()
	var game := _start()
	_hud.creature_chosen.emit(game.definitions.species_ids[0])
	_play(2.0)
	_shell.paused.emit()
	var left_at: float = SceneHarness.peek(_scene, &"_away_since")
	check(left_at > 0.0, "leaving notes the time")
	_scene.set(&"_away_since", left_at - 300.0)
	_shell.resumed.emit()
	check(game.tick >= 300, "five minutes were made up: tick %d" % game.tick)
	check_eq(_hud.open_sheet_name(), AquariumHud.AWAY, "and the player is told")
	_hud.close_sheet()

	_shell.paused.emit()
	_shell.resumed.emit()
	check_eq(_hud.open_sheet_name(), &"", "a moment away is made up without a word")
	SceneHarness.close(_scene)


func test_tips_start_with_the_first_creature() -> void:
	_open()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	var game := _start()
	_play(0.1)
	check_eq(coach.showing(), &"add", "the first tank is already open, so Add is pointed out")
	_hud.slot_closed.emit()
	_play(0.1)
	check_eq(coach.showing(), &"tank", "with no tank open, the tank is")
	_tap_slot(0)
	check(_app.tips.done(&"tank"), "tapping it does what the tip said")
	_hud.creature_chosen.emit(game.definitions.species_ids[0])
	check(_app.tips.done(&"add"), "and so does buying")
	SceneHarness.close(_scene)


## Leaves with one creature in a tank and comes back five minutes later.
func _come_back(game: AquariumGame) -> void:
	_hud.creature_chosen.emit(game.definitions.species_ids[0])
	_play(2.0)
	_shell.paused.emit()
	var left_at: float = SceneHarness.peek(_scene, &"_away_since")
	_scene.set(&"_away_since", left_at - 300.0)
	_shell.resumed.emit()


func test_nothing_is_for_sale_in_a_game_without_a_store() -> void:
	_open()
	# A copy of this game generated with a store has one; take it away.
	_app.offers.provider = null
	var game := _start()
	check(_app.offers.ids().has(&"away_double") and _app.offers.ids().has(&"coin_sack"))
	check_eq(_hud.sack_text, "", "no sack among the upgrades")
	check_eq(_hud.sign_text, "", "nor a gold sign")
	check_eq(_shell.settings_action(GameApp.RESTORE), "", "and no Restore purchases button")
	_come_back(game)
	check_eq(_hud.open_sheet_name(), AquariumHud.AWAY)
	check_eq(_hud.away_bonus(), "", "and nothing more for the time away")
	var coins := game.coins
	_hud.away_bonus_pressed.emit()
	_hud.sack_pressed.emit()
	check_eq(game.coins, coins, "asking anyway gives nothing")
	SceneHarness.close(_scene)


func test_time_away_is_doubled_only_by_an_advert_watched_to_the_end() -> void:
	_open()
	var shop := Shop.new()
	_app.offers.provider = shop
	var game := _start()
	_come_back(game)
	var earned: int = SceneHarness.peek(_scene, &"_away_earned")
	check(earned > 0, "visitors paid while away: %d" % earned)
	check_eq(_hud.away_bonus(), "Double it  ·  Watch")
	var coins := game.coins
	_hud.away_bonus_pressed.emit()
	check_eq(game.coins, coins, "nothing is given while the advert plays")
	shop.waiting[0].call(false)
	check_eq(game.coins, coins, "nor for one closed early")
	check_eq(_hud.open_sheet_name(), AquariumHud.AWAY, "the offer is still there")
	_hud.away_bonus_pressed.emit()
	shop.waiting[1].call(true)
	check_eq(game.coins, coins + earned, "watched to the end, the takings are doubled")
	check_eq(game.earned, earned, "but they are not takings, and meet no goal")
	check_eq(_hud.open_sheet_name(), &"", "and the sheet is put away")
	check(_events.has(GameApp.OFFER_TAKEN), "the app reports it")
	_hud.away_bonus_pressed.emit()
	if shop.waiting.size() > 2:
		shop.waiting[2].call(true)
	check_eq(game.coins, coins + earned, "the same takings are not doubled twice")
	SceneHarness.close(_scene)


func test_a_sack_of_coins_is_given_only_when_paid_for() -> void:
	_open()
	var shop := Shop.new()
	_app.offers.provider = shop
	var game := _start()
	check_eq(_hud.sack_text, "A sack of 500 coins")
	check_eq(_hud.sack_label, "0.99")
	var coins := game.coins
	_hud.sack_pressed.emit()
	check_eq(_hud.sack_text, "", "it cannot be bought twice at once")
	shop.waiting[0].call(false)
	check_eq(game.coins, coins, "a cancelled payment gives nothing")
	check_eq(_hud.sack_text, "A sack of 500 coins", "and it is for sale again")
	_hud.sack_pressed.emit()
	shop.waiting[1].call(true)
	check_eq(game.coins, coins + 500)
	_hud.sack_pressed.emit()
	shop.waiting[2].call(true)
	check_eq(game.coins, coins + 1000, "a sack can be bought again")
	SceneHarness.close(_scene)


func test_coming_back_does_not_replay_what_happened_while_away() -> void:
	_open()
	var game := _start()
	_hud.creature_chosen.emit(game.definitions.species_ids[0])
	_play(2.0)
	check_eq(_view.shown(&"splash"), 1, "the arrival was shown")
	var shown := {}
	for kind: StringName in [&"splash", &"badge", &"sick", &"gone", &"coin", &"grown"]:
		shown[kind] = _view.shown(kind)
	_shell.paused.emit()
	var left_at: float = SceneHarness.peek(_scene, &"_away_since")
	_scene.set(&"_away_since", left_at - 3000.0)
	_shell.resumed.emit()
	check(game.tick > 1000, "time away was made up")
	for kind: StringName in shown:
		check_eq(_view.shown(kind), shown[kind], "%s is not shown for time away" % kind)
	SceneHarness.close(_scene)


func test_a_gold_sign_is_bought_once_and_kept() -> void:
	_open()
	var shop := Shop.new()
	_app.offers.provider = shop
	var game := _start()
	check_eq(_hud.sign_label, "0.99")
	check(not _hud.sign_owned and not _hud.sign_text.is_empty(), "the sign is for sale")
	_hud.sign_pressed.emit()
	shop.settle(&"gold_sign", false)
	check(not game.has_perk(&"gold_sign"), "a cancelled payment hangs nothing")
	_hud.sign_pressed.emit()
	shop.settle(&"gold_sign", true)
	check(game.has_perk(&"gold_sign"), "paid for, it goes up")
	check_near(game.stat(&"income"), 1.25, 1e-6, "and visitors pay a quarter more")
	check(_hud.sign_owned, "the upgrades say it is the player's")
	_hud.sign_pressed.emit()
	check(shop.waiting.is_empty(), "and it cannot be bought again")

	# A new aquarium has the sign from the start, since it is the player's
	# and not the aquarium's.
	_scene.call(&"start_aquarium", 5)
	check(_game().has_perk(&"gold_sign"), "a new aquarium has it too")
	SceneHarness.close(_scene)


func test_restore_purchases_finds_the_sign_again() -> void:
	_open()
	var shop := Shop.new()
	shop.bought_before = [&"gold_sign"]
	_app.offers.provider = shop
	var game := _start()
	check(not game.has_perk(&"gold_sign"), "a fresh install has forgotten the sign")
	check_eq(_shell.settings_action(GameApp.RESTORE), GameApp.RESTORE_PURCHASES)
	_shell.settings_action_pressed.emit(GameApp.RESTORE)
	check(game.has_perk(&"gold_sign"), "restoring puts it back up")
	check(_hud.sign_owned)
	check_eq(_shell.settings_action(GameApp.RESTORE), GameApp.RESTORED, "the button says so")
	check(_events.has(GameApp.PURCHASES_RESTORED), "and the app reports it")
	_app.clear_restore_note()
	_shell.settings_action_pressed.emit(GameApp.RESTORE)
	check_eq(_shell.settings_action(GameApp.RESTORE), GameApp.NOTHING_TO_RESTORE)
	SceneHarness.close(_scene)


func test_a_sign_nobody_owns_comes_down() -> void:
	_open()
	var shop := Shop.new()
	_app.offers.provider = shop
	var game := _start()
	_hud.sign_pressed.emit()
	shop.settle(&"gold_sign", true)
	check(game.has_perk(&"gold_sign"))
	# A refund, or the same save opened by a build with no store.
	shop.has.clear()
	_app.offers.refresh()
	check(not game.has_perk(&"gold_sign"), "what is not owned is not kept")
	check_near(game.stat(&"income"), 1.0, 1e-6)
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
	check_eq(feel.music, MusicKit.CALM, "the game asks for its tune")
	check(app.settings.keys().has(Feel.MUSIC_VOLUME), "and the settings offer its volume")
	check(app.settings.set_value(Feel.MUSIC_VOLUME, 0.25))
	check_near(feel.sounds.volume(SoundPlayer.MUSIC_BUS), 0.25, 1e-4, "which the music follows")
	SceneHarness.close(_scene)


func test_the_music_steps_back_while_the_game_is_paused() -> void:
	_open()
	var feel: Feel = _scene.get_node("Feel")
	_shell.start_playing()
	check(not feel.sounds.music_soft(), "in play the music is at its full level")
	_shell.call(&"_on_pause_pressed")
	check(feel.sounds.music_soft(), "paused, it steps back")
	_shell.call(&"_on_resume_pressed")
	check(not feel.sounds.music_soft(), "and comes forward when play goes on")
	_shell.call(&"_on_pause_pressed")
	_shell.call(&"_on_menu_pressed")
	check(not feel.sounds.music_soft(), "or when the player leaves for the menu")
	SceneHarness.close(_scene)
