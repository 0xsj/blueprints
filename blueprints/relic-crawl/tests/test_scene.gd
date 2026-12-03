extends TestCase
## The scene itself, played through its touches, its pads, its buttons and
## the signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]
const TPS := CrawlRun.TICKS_PER_SECOND

var _scene: Node
var _hud: CrawlHud
var _shell: AppShell
var _app: GameApp
var _view: CrawlView
## Every event the game has reported, in order, and every sound cued.
var _events: Array[StringName] = []
var _cues: Array[StringName] = []


func _open(arguments: PackedStringArray = ARGUMENTS) -> void:
	_events.clear()
	_cues.clear()
	_scene = SceneHarness.open("res://main.tscn", arguments)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Dungeon")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	var feel: Feel = _scene.get_node("Feel")
	feel.enabled = false
	feel.cued.connect(func(sound: StringName) -> void: _cues.append(sound))


func _start() -> CrawlRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _run()


func _run() -> CrawlRun:
	return SceneHarness.peek(_scene, &"_run")


func _hero() -> CrawlHero:
	return SceneHarness.peek(_scene, &"_hero")


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _app, _hud, _view], seconds)


func _touch(finger: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	_scene.call(&"_unhandled_input", event)


func _drag(finger: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	_scene.call(&"_unhandled_input", event)


func _pad(id: StringName) -> Vector2:
	return _hud.pad_of(id).centre()


## Puts an enemy that does nothing beside the hero, awake.
func _dummy(run: CrawlRun, offset: Vector2, life: float = 1000.0) -> Dictionary:
	run.call(&"_add", &"rat", run.at + offset, 0, false)
	var enemy: Dictionary = run.enemies.back()
	enemy["state"] = &"resting"
	enemy["ticks"] = 100000
	enemy["life"] = life
	enemy["full"] = maxf(life, 1.0)
	return enemy


func _label(index: int) -> String:
	return (_hud.find_children("*", "Label", true, false)[index] as Label).text


func _thing(damage: int) -> Dictionary:
	return {
		"base": &"blade",
		"slot": &"weapon",
		"rarity": &"fine",
		"level": 1,
		"stats": {&"damage": damage},
	}


func test_the_first_floor_lies_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check(_view.slab_count() >= 9, "rooms and the passages between them")
	check(_view.enemy_count() > 10)
	check(not SceneHarness.peek(_shell, &"_can_continue"), "nothing to continue at first")
	_play(3.0)
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_a_new_game_puts_a_new_hero_on_the_first_floor() -> void:
	_open()
	var run := _start()
	check(_hud.visible and not _hud.sheet_open())
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	check_eq(_label(0), "Floor 1  ·  The cellars")
	check_eq(_label(1), "120 / 120")
	check_eq(_label(2), "Level 1  ·  Gold: 0")
	for id: StringName in [&"attack", &"skill_0", &"skill_1", &"potion", &"bag"]:
		check(_hud.pad_of(id) != null, "there is a pad for %s" % id)
	check_eq(_hud.pad_of(&"skill_0").text(), "Whirl")
	check_eq(_hud.pad_of(&"potion").text(), "Potion: 3")
	check_eq(_hud.pad_of(&"bag").text(), "Bag: 0")
	_play(1.0)
	check_eq(run.tick, TPS, "and time runs")
	check(not _hud.boss_shown())
	SceneHarness.close(_scene)


func test_one_thumb_walks_while_another_strikes() -> void:
	_open()
	var run := _start()
	var from := run.at
	_touch(0, Vector2(200, 500), true)
	check(_hud.stick.is_held())
	_drag(0, Vector2(290, 500))
	_play(0.5)
	check(run.at.x > from.x + 2.5, "a thumb on the left walks the hero")
	var enemy := _dummy(run, Vector2(1.5, 0))
	# The second finger, on the pad, while the first is still on the stick.
	_touch(1, _pad(&"attack"), true)
	check(_hud.pad_of(&"attack").held)
	_play(0.2)
	check(enemy["life"] < 1000.0, "and a second thumb strikes at the same time")
	check(_hud.stick.is_held(), "the stick is still held")
	var life: float = enemy["life"]
	_play(1.0)
	check(enemy["life"] < life, "held, it goes on striking")
	_touch(1, _pad(&"attack"), false)
	check(not _hud.pad_of(&"attack").held)
	_play(0.5)
	life = enemy["life"]
	_play(1.0)
	check_near(enemy["life"], life, 1e-6, "lifted, it stops")
	_touch(0, Vector2(290, 500), false)
	var stood := run.at
	_play(0.5)
	check_eq(run.at, stood, "and the stick let go, the hero stands")
	SceneHarness.close(_scene)


func test_a_touch_on_the_right_that_is_on_no_pad_does_nothing() -> void:
	_open()
	var run := _start()
	var from := run.at
	_touch(0, Vector2(800, 200), true)
	_drag(0, Vector2(900, 200))
	_play(0.5)
	check(not _hud.stick.is_held())
	check_eq(run.at, from)
	check(_hud.is_stick_side(Vector2(100, 600)) and not _hud.is_stick_side(Vector2(900, 600)))
	check_eq(_hud.pad_at(_pad(&"potion")), &"potion")
	check_eq(_hud.pad_at(Vector2(640, 360)), &"")
	SceneHarness.close(_scene)


func test_the_skill_pads_show_their_wait_and_refuse_until_ready() -> void:
	_open()
	var run := _start()
	var enemy := _dummy(run, Vector2(2.0, 0))
	_touch(0, _pad(&"skill_0"), true)
	_touch(0, _pad(&"skill_0"), false)
	check(enemy["life"] < 1000.0, "the whirl lands")
	check_near(_hud.pad_of(&"skill_0").share, 1.0)
	check(not _cues.has(SoundKit.ERROR))
	_touch(0, _pad(&"skill_0"), true)
	_touch(0, _pad(&"skill_0"), false)
	check_eq(_cues.back(), SoundKit.ERROR, "pressed again too soon, it is refused")
	_play(2.5)
	check_near(_hud.pad_of(&"skill_0").share, 0.5, 0.05)
	var from := run.at
	_scene.call(&"steer", Vector2(1, 0))
	_play(0.1)
	_scene.call(&"steer", Vector2.ZERO)
	_touch(0, _pad(&"skill_1"), true)
	check(run.at.x > from.x + 5.0, "the dash goes the way the hero faces")
	SceneHarness.close(_scene)


func test_the_potion_pad_heals_and_counts_down() -> void:
	_open()
	var run := _start()
	_touch(0, _pad(&"potion"), true)
	_touch(0, _pad(&"potion"), false)
	check_eq(_cues.back(), SoundKit.ERROR, "nothing to heal")
	check_eq(run.potions, 3)
	run.life = 10.0
	_touch(0, _pad(&"potion"), true)
	_touch(0, _pad(&"potion"), false)
	check(run.life > 60.0)
	check_eq(_hud.pad_of(&"potion").text(), "Potion: 2")
	check_eq(_label(1), "%d / 120" % ceili(run.life))
	SceneHarness.close(_scene)


func test_a_mouse_plays_until_a_finger_has_been_seen() -> void:
	_open()
	var run := _start()
	var enemy := _dummy(run, Vector2(1.5, 0))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = _pad(&"attack")
	click.pressed = true
	_scene.call(&"_unhandled_input", click)
	_play(0.1)
	check(enemy["life"] < 1000.0, "a click on the pad strikes")
	click.pressed = false
	_scene.call(&"_unhandled_input", click)
	_touch(0, Vector2(640, 100), true)
	_touch(0, Vector2(640, 100), false)
	_play(1.0)
	var life: float = enemy["life"]
	click.pressed = true
	_scene.call(&"_unhandled_input", click)
	_play(0.5)
	check_near(enemy["life"], life, 1e-6, "after a touch, the pretend mouse is ignored")
	SceneHarness.close(_scene)


func test_the_keys_play_too() -> void:
	_open()
	var run := _start()
	var enemy := _dummy(run, Vector2(1.5, 0))
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	_scene.call(&"_unhandled_input", key)
	_play(0.1)
	check(enemy["life"] < 1000.0)
	key.pressed = false
	_scene.call(&"_unhandled_input", key)
	key.keycode = KEY_K
	key.pressed = true
	_scene.call(&"_unhandled_input", key)
	check(run.skill_wait(0) > 0.0)
	key.keycode = KEY_B
	_scene.call(&"_unhandled_input", key)
	check(_hud.bag_open())
	SceneHarness.close(_scene)


func test_what_happens_is_drawn_and_heard() -> void:
	_open()
	var run := _start()
	var enemy := _dummy(run, Vector2(1.5, 0), 5.0)
	var before := _view.enemy_count()
	_play(0.1)
	check_eq(_view.enemy_count(), before + 1)
	_scene.call(&"press", &"attack", true)
	_scene.call(&"press", &"attack", false)
	_play(0.2)
	check(_cues.has(SoundKit.TAP) and _cues.has(SoundKit.SELECT), "a blow and a kill are heard")
	check_eq(_view.enemy_count(), before, "and the dead are cleared away")
	check_eq(enemy["life"] <= 0.0, true)
	# A striker winding up shows where its blow will land.
	run.call(&"_add", &"brute", run.at + Vector2(2.0, 0), 0, false)
	run.enemies.back()["state"] = &"chasing"
	_play(0.2)
	check_eq(_view.warning_count(), 1, "a ring on the ground under the blow that is coming")
	_play(1.2)
	check(_cues.has(SoundKit.ERROR), "and the blow that lands is heard")
	check(run.life < 120.0)
	SceneHarness.close(_scene)


func test_the_bag_stops_the_game_and_what_is_worn_changes_the_hero() -> void:
	_open()
	var run := _start()
	_hero().take(_thing(9))
	_hero().take(_thing(2))
	_play(0.1)
	check_eq(_hud.pad_of(&"bag").text(), "Bag: 2")
	_touch(0, _pad(&"bag"), true)
	_touch(0, _pad(&"bag"), false)
	check(_hud.bag_open())
	check(not _shell.pause_button_shown, "the bag covers the corner")
	var tick := run.tick
	_play(2.0)
	check_eq(run.tick, tick, "nothing moves while the bag is open")
	check(_hud.worn_text().contains("Weapon: nothing"), _hud.worn_text())
	var damage := _hero().stat(&"damage")
	_hud.equip_button(0).pressed.emit()
	check_near(_hero().stat(&"damage"), damage + 9.0)
	check(_hud.worn_text().contains("Weapon: Fine Blade (+9 damage)"), _hud.worn_text())
	check(_hud.equip_button(1) == null, "one thing is left in the bag")
	check_eq(_cues.back(), SoundKit.PLACE)
	var price := GearItems.worth(_hero().content.gear, _hero().bag[0])
	check_eq(_hud.sell_button(0).text, "Sell  ·  %d" % price)
	_hud.sell_button(0).pressed.emit()
	check_eq(_hero().gold, price)
	check(_hero().bag.is_empty())
	check(_hud.equip_button(0) == null)
	var words: Array[String] = []
	TranslationCheck.words(_scene, words)
	check(words.has("There is nothing in the bag."), str(words))
	var close: Button = null
	for button: Button in _hud.find_children("*", "Button", true, false):
		if button.text == "Close" and button.is_visible_in_tree():
			close = button
	close.pressed.emit()
	check(not _hud.sheet_open() and _shell.pause_button_shown)
	_play(1.0)
	check(run.tick > tick, "closed, the game goes on")
	check_eq(_label(2), "Level 1  ·  Gold: %d" % price)
	SceneHarness.close(_scene)


func test_a_floor_cleared_goes_down_to_the_next() -> void:
	_open()
	var run := _start()
	_hero().level = 20
	_scene.set(&"_pilot", CrawlPilot.new())
	for second in 300:
		_play(1.0)
		if run.is_over():
			break
	check(run.is_done)
	check(not _hud.end_open(), "the floor is looked at a moment first")
	_play(1.5)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "Floor cleared")
	check(_hud.end_text().contains("Felled: %d" % run.kills), _hud.end_text())
	check(_hud.end_text().contains("Time "), _hud.end_text())
	check_eq(_hud.go_button().text, "Go down")
	check_eq(_events.count(GameApp.GAME_FINISHED), 1)
	check_eq(_app.bests.best(&"deepest"), 1)
	check_eq(_hero().floor_index, 1)
	_hud.go_button().pressed.emit()
	check(not _hud.sheet_open())
	check(_run() != run and _run().tick == 0, "a fresh floor")
	check_eq(_label(0), "Floor 2  ·  The crypt")
	check_eq(_events.count(GameApp.GAME_STARTED), 2)
	SceneHarness.close(_scene)


func test_the_boss_awake_shows_its_life() -> void:
	_open()
	var run := _start()
	run.boss()["state"] = &"chasing"
	_play(0.1)
	check(_hud.boss_shown())
	var words: Array[String] = []
	TranslationCheck.words(_scene, words)
	check(words.has("Brute"), str(words))
	SceneHarness.close(_scene)


func test_a_fall_keeps_what_is_carried_and_begins_the_floor_again() -> void:
	_open()
	var run := _start()
	_hero().take(_thing(4))
	_hero().gold = 30
	run.life = 1.0
	run.call(&"_hurt", 50.0)
	_play(1.5)
	check(_hud.end_open())
	check_eq(_hud.end_title(), "You fell")
	check_eq(_hud.go_button().text, "Try again")
	check_eq(_hero().deaths, 1)
	# The bag can be seen to from here, and comes back to the sheet.
	var bag: Button = null
	for button: Button in _hud.find_children("*", "Button", true, false):
		if button.text == "Bag" and button.is_visible_in_tree():
			bag = button
	bag.pressed.emit()
	check(_hud.bag_open() and not _hud.end_open())
	_hud.equip_button(0).pressed.emit()
	_hud.close_sheets()
	_scene.call(&"_on_sheet_shown", false)
	check(_hud.end_open(), "closing the bag comes back to the sheet")
	_hud.go_button().pressed.emit()
	check_eq(_hero().floor_index, 0)
	check(_run() != run and not _run().is_over())
	check(_run().layout.rooms != run.layout.rooms, "the floor is laid afresh")
	check_eq(_hero().gold, 30)
	check(_hero().worn.has(&"weapon"), "and everything carried is kept")
	check_near(_run().life, _hero().max_life())
	SceneHarness.close(_scene)


func test_the_last_floor_cleared_begins_the_dungeon_again_deeper() -> void:
	_open()
	_scene.call(&"debug_cleared", 4)
	check_eq(_hud.end_title(), "The dungeon is cleared")
	check(_hud.end_text().contains("The dungeon begins again, deeper."), _hud.end_text())
	check_eq([_hero().floor_index, _hero().depth], [0, 1])
	check_eq(_app.bests.best(&"deepest"), 5)
	_hud.go_button().pressed.emit()
	check_eq(_label(0), "Floor 6  ·  The cellars")
	check(_run().danger > 5)
	SceneHarness.close(_scene)


func test_the_hero_is_saved_and_continued() -> void:
	var saving: PackedStringArray = ["--language=en"]
	_open(saving)
	_app.erase_game(&"hero")
	_scene.set(&"_has_save", false)
	_start()
	_hero().take(_thing(6))
	_scene.call(&"equip", 0)
	_hud.close_sheets()
	_hero().gold = 55
	_hero().gain_xp(200)
	_play(1.0)
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"), "there is a hero to go on with")
	SceneHarness.close(_scene)

	_open(saving)
	check(SceneHarness.peek(_shell, &"_can_continue"))
	check_eq(_hero().gold, 55)
	check(_hero().level > 1)
	check_eq(_hero().worn[&"weapon"]["stats"][&"damage"], 6)
	_shell.start_playing()
	_shell.continue_requested.emit()
	check(_hud.visible and _run().tick == 0)
	check_eq(_label(2), "Level %d  ·  Gold: 55" % _hero().level)
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq([_hero().level, _hero().gold], [1, 0], "a new game is a new hero")
	check(_hero().worn.is_empty())
	_app.erase_game(&"hero")
	SceneHarness.close(_scene)


func test_tips_teach_walking_striking_and_the_bag() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	var run := _start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"move")
	_scene.call(&"steer", Vector2(1, 0))
	_play(0.2)
	_scene.call(&"steer", Vector2.ZERO)
	_play(0.1)
	check_eq(coach.showing(), &"attack")
	_scene.call(&"press", &"attack", true)
	_scene.call(&"press", &"attack", false)
	_play(0.2)
	check_eq(coach.showing(), &"", "the bag is not spoken of while it is empty")
	run.hero.take(_thing(3))
	_play(0.2)
	check_eq(coach.showing(), &"bag")
	_scene.call(&"press", &"bag", true)
	check(_app.tips.pending().is_empty())
	SceneHarness.close(_scene)


func test_a_floor_can_fight_itself_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_fight", 2)
	var run := _run()
	check_eq(run.described["id"], &"cisterns")
	check(run.tick > TPS * 10)
	var tick := run.tick
	_play(2.0)
	check(run.tick > tick, "and it goes on fighting")
	_scene.call(&"debug_bag")
	check(_hud.bag_open())
	check(_hero().bag.size() >= 5 and _hero().worn.size() == 3)
	_scene.call(&"debug_fell")
	check_eq(_hud.end_title(), "You fell")
	_scene.call(&"debug_fresh")
	check_eq(_run().tick, 0)
	check_eq(_hero().level, 1)
	SceneHarness.close(_scene)


func test_reduced_motion_skips_the_wait_and_the_bursts() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	var run := _start()
	run.life = 1.0
	run.call(&"_hurt", 50.0)
	_play(0.2)
	check(_hud.end_open(), "the sheet comes at once")
	SceneHarness.close(_scene)
