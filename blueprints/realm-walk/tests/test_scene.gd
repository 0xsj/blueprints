extends TestCase
## The scene itself, played through its touches, its pads, its buttons and
## the signals its shell sends, with no window and no real time.

const ARGUMENTS: PackedStringArray = ["--no-save", "--language=en"]
const TPS := RealmRun.TICKS_PER_SECOND

var _scene: Node
var _hud: RealmHud
var _shell: AppShell
var _app: GameApp
var _view: RealmView
var _events: Array[StringName] = []
var _cues: Array[StringName] = []


func _open(arguments: PackedStringArray = ARGUMENTS) -> void:
	_events.clear()
	_cues.clear()
	_scene = SceneHarness.open("res://main.tscn", arguments)
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_app = _scene.get_node("App")
	_view = _scene.get_node("Island")
	_app.tracked.connect(
		func(event: StringName, _details: Dictionary) -> void: _events.append(event)
	)
	var feel: Feel = _scene.get_node("Feel")
	feel.enabled = false
	feel.cued.connect(func(sound: StringName) -> void: _cues.append(sound))


func _start() -> RealmRun:
	_shell.start_playing()
	_shell.new_game_requested.emit()
	return _run()


func _run() -> RealmRun:
	return SceneHarness.peek(_scene, &"_run")


func _hero() -> RealmHero:
	return SceneHarness.peek(_scene, &"_hero")


func _content() -> RealmDefinitions:
	return SceneHarness.peek(_scene, &"_definitions")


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


func _tap(id: StringName) -> void:
	_touch(7, _pad(id), true)
	_touch(7, _pad(id), false)


## Stands the hero beside a person or a place of the island.
func _go_to(at: Vector2) -> void:
	_run().at = at + Vector2(1.0, 0.5)
	_play(0.1)


func _button(text: String) -> Button:
	for button: Button in _hud.find_children("*", "Button", true, false):
		if button.text == text and button.is_visible_in_tree():
			return button
	return null


func test_the_island_lies_behind_the_menu_and_nothing_moves() -> void:
	_open()
	check_eq(_shell.flow.screen, ShellFlow.Screen.MENU)
	check(not _hud.visible)
	check_eq(_view.chunk_count(), 25, "the ground is laid two squares out all round")
	check(_view.has_ground(_run().at))
	check_eq(_view.mark_of(&"mara"), "!", "who has work shows it")
	check_eq(_view.mark_of(&"tovin"), "", "who has none yet does not")
	check(not SceneHarness.peek(_shell, &"_can_continue"))
	_play(3.0)
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_a_new_game_begins_in_the_village_pointed_at_someone_with_work() -> void:
	_open()
	var run := _start()
	check(_hud.visible and not _hud.sheet_open())
	check_eq(run.at, _content().place(&"hearthcombe")["at"])
	check_eq(_hud.quest_text(), "Someone has work for you")
	check(_hud.step_text().begins_with("Speak to Elder Mara  ·  "), _hud.step_text())
	for id: StringName in [&"attack", &"skill_0", &"skill_1", &"potion", &"bag", &"journal"]:
		check(_hud.pad_of(id) != null and _hud.pad_of(id).visible, "a pad for %s" % id)
	check(not _hud.pad_of(&"act").visible, "nobody is near enough to speak to")
	check_eq(_hud.pad_of(&"potion").text(), "Potion: 3")
	check_eq(_events.count(GameApp.GAME_STARTED), 1)
	_play(1.0)
	check_eq(run.tick, TPS)
	SceneHarness.close(_scene)


func test_the_stick_walks_the_way_the_camera_looks() -> void:
	_open()
	var run := _start()
	var forward: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	var right: Vector2 = _scene.call(&"to_world", Vector2(1, 0))
	check_near(forward.length(), 1.0)
	check_near(forward.dot(right), 0.0, 1e-6, "right is square to forward")
	var from := run.at
	_touch(0, Vector2(200, 500), true)
	_drag(0, Vector2(200, 410))
	_play(1.0)
	var walked := run.at - from
	check(walked.length() > 5.0, "a second at a full push")
	check(walked.normalized().dot(forward) > 0.9, "up the screen is away from the camera")
	_touch(0, Vector2(200, 410), false)
	# Turn the camera a quarter round and push the same way.
	_scene.call(&"look", Vector2(PI / 2.0 / 3.6, 0.0))
	var turned: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	check_near(turned.dot(forward), 0.0, 1e-4, "the camera turned, and forward with it")
	from = run.at
	_scene.call(&"steer", Vector2(0, -1))
	_play(0.5)
	check((run.at - from).normalized().dot(turned) > 0.9)
	SceneHarness.close(_scene)


func test_three_fingers_walk_look_and_strike_at_once() -> void:
	_open()
	var run := _start()
	var before: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	_touch(0, Vector2(200, 500), true)
	_drag(0, Vector2(200, 410))
	# A second finger, on no pad, drags to look.
	_touch(1, Vector2(700, 300), true)
	_drag(1, Vector2(900, 300))
	var after: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	check(before.dot(after) < 0.95, "the camera turned under the second finger")
	check(_hud.stick.is_held(), "and the first is still on the stick")
	# A third, on the pad.
	_touch(2, _pad(&"attack"), true)
	check(_hud.pad_of(&"attack").held)
	var from := run.at
	_play(0.5)
	check(run.at.distance_to(from) > 2.0, "still walking")
	_touch(2, _pad(&"attack"), false)
	_touch(1, Vector2(900, 300), false)
	_touch(0, Vector2(200, 410), false)
	check(not _hud.pad_of(&"attack").held and not _hud.stick.is_held())
	SceneHarness.close(_scene)


func test_speaking_to_someone_with_work_gives_a_quest() -> void:
	_open()
	var run := _start()
	_go_to(_content().npc(&"mara")["at"])
	var act := _hud.pad_of(&"act")
	check(act.visible)
	check_eq(act.text(), "Talk")
	_tap(&"act")
	check(_hud.talk_open())
	check(not _shell.pause_button_shown)
	check_eq(_hud.talk_title(), "Elder Mara")
	check(_hud.talk_text().begins_with("Isolde keeps the grove"), _hud.talk_text())
	check(_hud.talk_text().ends_with("New quest: A walk to the grove"), _hud.talk_text())
	var tick := run.tick
	_play(2.0)
	check_eq(run.tick, tick, "nothing moves while someone is speaking")
	_button("OK").pressed.emit()
	check(not _hud.sheet_open() and _shell.pause_button_shown)
	check_eq(_hud.quest_text(), "A walk to the grove")
	check(_hud.step_text().begins_with("Find Whisper grove  ·  "), _hud.step_text())
	check(_view.beam_shown(), "a beam stands where the quest leads")
	check_eq(_view.mark_of(&"mara"), "", "she has nothing more for now")
	_play(0.5)
	check(run.tick > tick)
	SceneHarness.close(_scene)


func test_a_quest_is_carried_through_and_handed_in_for_its_reward() -> void:
	_open()
	var run := _start()
	_go_to(_content().npc(&"bram")["at"])
	_tap(&"act")
	_button("OK").pressed.emit()
	check_eq(_hero().journal.tracked(), &"wolves")
	check(_hud.step_text().begins_with("Wolf: 0 of 5"), _hud.step_text())
	_hero().journal.active[&"wolves"] = [5] as Array[int]
	_play(0.1)
	check(_hud.step_text().begins_with("Return to Bram the hunter"), _hud.step_text())
	check_eq(_view.mark_of(&"bram"), "?")
	_tap(&"act")
	check(_hud.talk_text().begins_with("That will keep the lambs alive."), _hud.talk_text())
	check(_hud.talk_text().contains("You are given: 90 xp, 20 gold, something for the bag."))
	check_eq(_hero().gold, 20)
	check_eq(_hero().gear.held.size(), 1)
	check(_hero().level >= 1 and _hero().journal.is_done(&"wolves"))
	check_eq(_cues.back(), SoundKit.FINISH)
	_button("OK").pressed.emit()
	check_eq(run.hero.journal.offered_by(&"mara"), &"to_the_grove")
	SceneHarness.close(_scene)


func test_something_to_gather_is_gathered_and_grows_back_out_of_sight() -> void:
	_open()
	var run := _start()
	var node: Dictionary = _content().nodes[5]
	check(_view.node_shown(5))
	_go_to(node["at"])
	check_eq(_hud.pad_of(&"act").text(), "Gather")
	_tap(&"act")
	check(not _hud.sheet_open(), "gathering stops nothing")
	check_eq(_hero().materials[&"herb"], 1)
	check(not _view.node_shown(5))
	check(not _hud.pad_of(&"act").visible)
	check_eq(_cues.back(), SoundKit.PLACE)
	check(run.tick > 0)
	SceneHarness.close(_scene)


func test_the_ground_is_laid_ahead_and_let_go_behind() -> void:
	_open()
	var run := _start()
	var began := run.at
	check(not _view.has_ground(Vector2(0, -60)))
	run.at = Vector2(0, -60)
	_play(0.1)
	check(_view.has_ground(Vector2(0, -60)))
	check(not _view.has_ground(began), "what is far behind is let go")
	check_eq(_view.chunk_count(), 25)
	SceneHarness.close(_scene)


func test_a_camp_is_fought_with_the_pads() -> void:
	_open()
	var run := _start()
	var camp: Dictionary = _content().camps[0]
	run.at = camp["at"]
	_play(0.2)
	var out := run.enemies.size()
	check(out >= 3 and _view.enemy_count() == out, "the wolves are out, and drawn")
	for enemy in run.enemies:
		enemy["at"] = run.at + Vector2(1.4, 0)
		enemy["life"] = 1.0
	_tap(&"skill_0")
	check(run.enemies.is_empty(), "a whirl through all of them at their last")
	check_near(_hud.pad_of(&"skill_0").share, 1.0)
	_tap(&"skill_0")
	check_eq(_cues.back(), SoundKit.ERROR, "and not again so soon")
	check_eq(_hero().kills, out)
	_play(0.2)
	check_eq(_view.enemy_count(), 0)
	run.life = 20.0
	_tap(&"potion")
	check(run.life > 60.0)
	check_eq(_hud.pad_of(&"potion").text(), "Potion: 2")
	SceneHarness.close(_scene)


func test_a_blow_coming_is_shown_and_a_fall_wakes_in_the_village() -> void:
	_open()
	var run := _start()
	var camp: Dictionary = _content().camps[2]
	run.at = camp["at"]
	_play(0.2)
	var boars := run.enemies.filter(
		func(enemy: Dictionary) -> bool: return enemy["kind"] == &"boar"
	)
	var boar: Dictionary = boars[0]
	boar["at"] = run.at + Vector2(1.2, 0)
	boar["state"] = &"chasing"
	_play(0.3)
	check(_view.warning_count() >= 1, "a ring under the blow that is coming")
	_hero().gold = 44
	run.life = 1.0
	run.call(&"_hurt", 99.0)
	_play(0.2)
	check(_hud.fallen_open())
	check(not _shell.pause_button_shown)
	var words: Array[String] = []
	TranslationCheck.words(_scene, words)
	check(words.has("You will wake in Hearthcombe, with everything you carry."), str(words))
	var tick := run.tick
	_play(1.0)
	check_eq(run.tick, tick)
	_button("Wake").pressed.emit()
	check(not _hud.sheet_open())
	check_eq(run.at, _content().place(&"hearthcombe")["at"])
	check_near(run.life, _hero().max_life())
	check_eq(_hero().gold, 44)
	check_eq(_hero().deaths, 1)
	_play(0.5)
	check(run.tick > tick, "and the game goes on")
	SceneHarness.close(_scene)


func test_the_bag_and_the_journal_open_from_their_pads() -> void:
	_open()
	var run := _start()
	var blade := {"base": &"blade", "slot": &"weapon", "rarity": &"fine", "level": 1}
	blade["stats"] = {&"damage": 9}
	_hero().gear.take(blade)
	_play(0.1)
	check_eq(_hud.pad_of(&"bag").text(), "Bag: 1")
	_tap(&"bag")
	check(_hud.bag_open())
	var damage := _hero().stat(&"damage")
	_hud.equip_button(0).pressed.emit()
	check_near(_hero().stat(&"damage"), damage + 9.0)
	check(_hud.equip_button(0) == null)
	_button("Close").pressed.emit()
	check(not _hud.sheet_open())
	_go_to(_content().npc(&"bram")["at"])
	_tap(&"act")
	_button("OK").pressed.emit()
	run.hero.journal.note(&"kill", &"wolf", 2)
	_tap(&"journal")
	check(_hud.journal_open())
	var text := _hud.journal_text()
	check(text.contains("Wolves at the door\n    Wolf: 2 of 5"), text)
	check(text.contains("Quests done: 0 of 9"), text)
	check(text.contains("Places found: 1 of 5"), text)
	_button("Close").pressed.emit()
	check(not _hud.sheet_open())
	SceneHarness.close(_scene)


func test_the_hero_is_saved_where_they_stand_and_continued() -> void:
	var saving: PackedStringArray = ["--language=en"]
	_open(saving)
	_app.erase_game(&"hero")
	_scene.set(&"_has_save", false)
	var run := _start()
	_go_to(_content().npc(&"mara")["at"])
	_tap(&"act")
	_button("OK").pressed.emit()
	run.at = Vector2(-40, 70)
	_hero().gold = 31
	_play(0.5)
	var stood := run.at
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	check(SceneHarness.peek(_shell, &"_can_continue"))
	SceneHarness.close(_scene)

	_open(saving)
	check(SceneHarness.peek(_shell, &"_can_continue"))
	check(_run().at.distance_to(stood) < 0.01, "the island lies behind the menu where they stood")
	check_eq(_hero().gold, 31)
	check_eq(_hero().journal.tracked(), &"to_the_grove")
	_shell.start_playing()
	_shell.continue_requested.emit()
	check_eq(_hud.quest_text(), "A walk to the grove")
	_shell.pause()
	_shell.call(&"_on_menu_pressed")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check_eq(_hero().gold, 0, "a new game is a new hero")
	check_eq(_run().at, _content().place(&"hearthcombe")["at"])
	_app.erase_game(&"hero")
	SceneHarness.close(_scene)


func test_tips_teach_walking_looking_and_talking() -> void:
	_open()
	_app.settings.set_value(GameApp.TIPS, true)
	_start()
	var coach: UiCoach = SceneHarness.peek(_scene, &"_coach")
	_play(0.1)
	check_eq(coach.showing(), &"move")
	_scene.call(&"steer", Vector2(0, -1))
	_play(0.2)
	_scene.call(&"steer", Vector2.ZERO)
	_play(0.1)
	check_eq(coach.showing(), &"look")
	_scene.call(&"look", Vector2(0.1, 0.0))
	_play(0.1)
	check_eq(coach.showing(), &"talk")
	_go_to(_content().npc(&"mara")["at"])
	_tap(&"act")
	_button("OK").pressed.emit()
	_play(0.2)
	check_eq(coach.showing(), &"", "striking is spoken of when there is a fight")
	SceneHarness.close(_scene)


func test_the_island_can_walk_itself_for_a_capture() -> void:
	_open()
	_scene.call(&"debug_walk", 9)
	var run := _run()
	check(run.tick >= TPS * 90)
	check(_hero().journal.done.size() >= 1, "it has got somewhere with the story")
	check_eq(_hud.word(), "", "and what was said on the way is not said now")
	var tick := run.tick
	_play(2.0)
	check(run.tick > tick, "and it goes on walking")
	_scene.call(&"debug_bag")
	check(_hud.bag_open() and _hero().gear.worn.size() == 3)
	_scene.call(&"debug_talk")
	check(_hud.talk_open())
	_scene.call(&"debug_journal")
	check(_hud.journal_open())
	_scene.call(&"debug_fresh")
	check_eq(_run().tick, 0)
	SceneHarness.close(_scene)


func test_reduced_motion_holds_the_camera_and_the_bursts() -> void:
	_open()
	_app.settings.set_value(Feel.REDUCED_MOTION, true)
	check(_view.still)
	_start()
	var before: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	_scene.call(&"steer", Vector2(1, 0))
	_play(5.0)
	var after: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	check_near(before.dot(after), 1.0, 1e-6, "the camera does not come round by itself")
	SceneHarness.close(_scene)


func test_left_alone_the_camera_comes_round_behind_a_hero_who_walks() -> void:
	_open()
	_start()
	var before: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	_scene.call(&"steer", Vector2(1, 0))
	_play(4.0)
	var after: Vector2 = _scene.call(&"to_world", Vector2(0, -1))
	check(before.dot(after) < 0.9, "it has turned towards the way they walk")
	SceneHarness.close(_scene)
