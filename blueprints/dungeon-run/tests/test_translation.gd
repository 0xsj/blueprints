extends TestCase
## The game in Spanish: every word a player meets from the menu, through
## choosing a run and its upgrades, to the results of two runs is translated,
## and the file translates nothing the game no longer says. Every language
## with a file in locale/ is tested; `make language CODE=fr` starts one.

const PARTY: Array = ["warden", "mender", "blade", "pyre"]
## Text that is the same in every language.
const NAMES: Array[String] = ["II", "OK", "+", "−"]

var _scene: Node
var _hud: DungeonHud
var _shell: AppShell
var _rig: OrbitCameraRig
var _view: DungeonView

## What the walk found cut off, off the screen or out of its panel.
var _misfits: Array[String] = []
## True while the walk is in the made-up long language.
var _long := false
var _stretched: Translation
## The text size the walk is made at; the standard one when empty.
var _text_size := ""


func _open(language: String) -> void:
	_misfits.clear()
	var arguments: PackedStringArray = ["--no-save", "--seed=7", "--language=%s" % language]
	if not _text_size.is_empty():
		arguments.append("--text-size=%s" % _text_size)
	_scene = SceneHarness.open("res://main.tscn", arguments)
	if _long:
		_stretched = TranslationCheck.show_long()
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_rig = _scene.get_node("CameraRig")
	_view = _scene.get_node("Dungeon")
	_scene.get_node("Feel").enabled = false


func _run() -> DungeonRun:
	return SceneHarness.peek(_scene, &"_run")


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


## Plays the run on show to its end, looking at the screen all the way.
func _play_out(seen: Array[String], give_up_at: int) -> void:
	var run := _run()
	var app: Node = _scene.get_node("App")
	for step in 1500:
		if run.phase != DungeonRun.Phase.PLAYING:
			break
		if step == give_up_at:
			_hud.call(&"_on_give_up_pressed")
			_look(seen)
			_hud.call(&"_on_give_up_pressed")
			break
		_lead()
		SceneHarness.play([_scene, _view, app], 0.5)
		if step % 4 == 0:
			_look(seen)
			# The words over the casters are drawn, not held by a control.
			for mark in _view.marks(_rig.camera):
				seen.append(_hud.tr(mark["cast_name"]))
	check(run.phase != DungeonRun.Phase.PLAYING, "the run ended")
	_look(seen)
	seen.append(_shell.results_text())


## Reads the words on the screen, and notes any that do not fit it.
func _look(seen: Array[String]) -> void:
	TranslationCheck.words(_scene, seen)
	FitCheck.settle(_scene)
	FitCheck.problems(_scene, _misfits)


## Plays one run to its end and gives up a second, the same way each time,
## and returns every word shown on the way.
func _walk(language: String) -> Array[String]:
	_open(language)
	var seen: Array[String] = []
	_look(seen)
	_shell.call(&"_on_settings_pressed")
	_look(seen)
	_shell.call(&"_on_settings_done")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	check(_hud.setup_open(), "a new game opens the choice of run")
	_look(seen)
	_hud.open_upgrades()
	_look(seen)
	_hud.call(&"_close_upgrades")
	_hud.setup_done.emit(&"crypt", 1, PARTY)
	_play_out(seen, -1)
	# The second run is in the other dungeon, a level up, with valor to spend.
	_shell.play_again_requested.emit()
	_hud.call(&"_choose_dungeon", &"foundry")
	_look(seen)
	_hud.open_upgrades()
	_hud.upgrade_pressed.emit(&"rations")
	_look(seen)
	_hud.call(&"_close_upgrades")
	var progress: KeystoneProgress = SceneHarness.peek(_scene, &"_progress")
	_hud.setup_done.emit(&"foundry", progress.key_level, PARTY)
	_play_out(seen, 120)
	_shell.call(&"_on_menu_pressed")
	_shell.call(&"_on_new_game_pressed")
	_look(seen)
	SceneHarness.close(_scene)
	return seen


func test_every_word_from_menu_to_results_is_translated() -> void:
	var in_english := _walk("en")
	check(_misfits.is_empty(), "en: these do not fit: %s" % [_misfits])
	check(in_english.size() > 300, "the walk met plenty of words: %d" % in_english.size())
	check(in_english.has("Choose a run") and in_english.has("Really give up?"))
	for language in Languages.find():
		var in_other := _walk(language)
		check(_misfits.is_empty(), "%s: these do not fit: %s" % [language, _misfits])
		var left := TranslationCheck.untranslated(in_english, in_other, NAMES)
		# The game's own name is not translated.
		left.erase(ProjectSettings.get_setting("application/config/name", ""))
		check(left.is_empty(), "%s leaves these in English: %s" % [language, left])
		var undrawn := UiTheme.lacks("".join(in_english) + "".join(in_other))
		check_eq(undrawn, "", "%s shows letters no font here has" % language)
	TranslationServer.set_locale("en")


## German, Portuguese and Russian run a third or more longer than English.
## The same walk in a made-up language two fifths longer says whether the
## screens would hold them, before anyone has translated a word.
func test_a_language_two_fifths_longer_still_fits() -> void:
	_long = true
	var seen := _walk("en")
	TranslationCheck.hide_long(_stretched)
	check(seen.size() > 100, "the walk met plenty of words: %d" % seen.size())
	check(_misfits.is_empty(), "longer words do not fit: %s" % [_misfits])


## A player who asks for the largest text is given an interface drawn
## three tenths larger, on a screen that many times smaller to it.
func test_the_largest_text_still_fits() -> void:
	_text_size = TextSize.LARGEST
	var seen := _walk("en")
	check(seen.size() > 100, "the walk met plenty of words: %d" % seen.size())
	check(_misfits.is_empty(), "en at the largest text: these do not fit: %s" % [_misfits])
	for language in Languages.find():
		_walk(language)
		check(
			_misfits.is_empty(),
			"%s at the largest text: these do not fit: %s" % [language, _misfits]
		)
	_text_size = ""
	TranslationServer.set_locale("en")


## The hardest case there is: a language two fifths longer than English,
## read at the largest text.
func test_a_longer_language_at_the_largest_text_still_fits() -> void:
	_long = true
	_text_size = TextSize.LARGEST
	var seen := _walk("en")
	TranslationCheck.hide_long(_stretched)
	_long = false
	_text_size = ""
	check(seen.size() > 100, "the walk met plenty of words: %d" % seen.size())
	check(_misfits.is_empty(), "longer words at the largest text do not fit: %s" % [_misfits])


func test_the_file_translates_only_what_the_game_says() -> void:
	var source := TranslationCheck.source_of(["res://game", "res://rules", "res://data"])
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		check(translation != null, "%s can be read" % language)
		if translation == null:
			continue
		check(translation.get_message_count() > 100)
		var stale := TranslationCheck.unused(translation, source)
		check(stale.is_empty(), "%s translates text the game no longer has: %s" % [language, stale])
		var bad := TranslationCheck.broken(translation)
		check(bad.is_empty(), "%s lost a translation or a placeholder in: %s" % [language, bad])


func test_everything_with_a_name_has_a_translation() -> void:
	check(Languages.find().has("es"), "Spanish is offered")
	_open("en")
	var app: GameApp = _scene.get_node("App")
	check(app.settings.keys().has(Languages.SETTING), "the settings offer a language")
	# The walk meets only what two runs happen to bring up.
	var named: Array[String] = []
	for id in app.tips.pending():
		named.append(app.tips.text(id))
	var definitions: DungeonDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for id in definitions.hero_ids:
		var hero := definitions.hero(id)
		named.append_array([hero["name"], hero["role"]] as Array[String])
		named.append_array(
			[hero["ability"]["name"], hero["ability"]["description"]] as Array[String]
		)
	for id in definitions.enemy_ids:
		named.append(definitions.enemy(id)["name"])
		var cast: Dictionary = definitions.enemy(id).get("cast", {})
		if cast.has("name"):
			named.append(cast["name"])
	for id in definitions.dungeon_ids:
		named.append(definitions.dungeon(id)["name"])
		for section: Dictionary in definitions.dungeon(id)["sections"]:
			named.append(section["name"])
			for pack: Dictionary in section["packs"]:
				named.append(pack["name"])
	for id in definitions.affix_ids:
		named.append(definitions.affix(id)["name"])
		named.append(definitions.affix(id)["description"])
	for id in definitions.upgrade_ids:
		named.append(definitions.upgrade(id)["name"])
		named.append(definitions.upgrade(id)["description"])
	var lines: Array[String] = [
		"In time!", "Out of time", "Given up", "Stopped!", "Down!", "fallen", "%s falls."
	]
	named.append_array(lines)
	check(named.size() > 90, "names were found to check: %d" % named.size())
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		for text in named:
			var translated := String(translation.get_message(text))
			check(not translated.is_empty(), "%s has a word for '%s'" % [language, text])
	SceneHarness.close(_scene)
