extends TestCase
## The game in Spanish: every word a player meets from the menu to the
## results is translated, and the file translates nothing the game no longer
## says. Every language with a file in locale/ is tested; `make language CODE=fr`
## starts one.

## Text that is the same in every language.
const NAMES: Array[String] = ["II", "OK", "1×", "2×", "4×"]

var _scene: Node
var _hud: CrisisHud
var _shell: AppShell
var _rig: OrbitCameraRig
var _view: CrisisMapView

## What the walk found cut off, off the screen or out of its panel.
var _misfits: Array[String] = []
## True while the walk is in the made-up long language.
var _long := false
var _stretched: Translation
## The text size the walk is made at; the standard one when empty.
var _text_size := ""


func _open(language: String) -> void:
	_misfits.clear()
	var arguments: PackedStringArray = ["--no-save", "--seed=2026", "--language=%s" % language]
	if not _text_size.is_empty():
		arguments.append("--text-size=%s" % _text_size)
	_scene = SceneHarness.open("res://main.tscn", arguments)
	if _long:
		_stretched = TranslationCheck.show_long()
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_rig = _scene.get_node("CameraRig")
	_view = _scene.get_node("Map")
	_scene.get_node("Feel").enabled = false


func _tap_region(index: int) -> void:
	_rig.tapped.emit(_rig.camera.unproject_position(_view.region_top(index)))


func _burning(game: CrisisGame) -> int:
	for index in game.map.size():
		if game.region(index)["burning"]:
			return index
	return HexMap.NONE


## Reads the words on the screen, and notes any that do not fit it.
func _look(seen: Array[String]) -> void:
	TranslationCheck.words(_scene, seen)
	FitCheck.settle(_scene)
	FitCheck.problems(_scene, _misfits)


## Plays a season from the menu to its results, the same way each time, and
## returns every word shown on the way.
func _walk(language: String) -> Array[String]:
	_open(language)
	var seen: Array[String] = []
	_look(seen)
	_shell.call(&"_on_settings_pressed")
	_look(seen)
	_shell.call(&"_on_settings_done")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	_look(seen)
	# By road, so that what is said of crews on their way is looked at too.
	_hud.call(&"_choose_season", true)
	var game: CrisisGame = SceneHarness.peek(_scene, &"_game")
	var app: Node = _scene.get_node("App")
	_hud.speed_chosen.emit(4.0)
	var looked := 0
	for step in 6000:
		if game.phase != CrisisGame.Phase.PLAYING:
			break
		var burning := _burning(game)
		if burning != HexMap.NONE and SceneHarness.peek(_scene, &"_selected") != burning:
			_tap_region(burning)
			if game.free_crews() > 0:
				_hud.action_pressed.emit(CrisisHud.ASSIGN)
		# A look every so often, at whatever the season has come to by then.
		if step % 5 == 0 and looked < 14:
			looked += 1
			_look(seen)
		if step == 12:
			_hud.call(&"_open_upgrades")
			_look(seen)
			_hud.close_upgrades()
		SceneHarness.play([_scene, app], 0.5)
	check(game.phase != CrisisGame.Phase.PLAYING, "the season ended")
	_look(seen)
	seen.append(_shell.results_text())
	_shell.call(&"_on_menu_pressed")
	_shell.call(&"_on_new_game_pressed")
	_look(seen)
	SceneHarness.close(_scene)
	return seen


func test_every_word_from_menu_to_results_is_translated() -> void:
	var in_english := _walk("en")
	check(_misfits.is_empty(), "en: these do not fit: %s" % [_misfits])
	check(in_english.size() > 100, "the walk met plenty of words: %d" % in_english.size())
	check(in_english.has("Send crew") and in_english.has("Upgrades"))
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
		check(translation.get_message_count() > 40)
		var stale := TranslationCheck.unused(translation, source)
		check(stale.is_empty(), "%s translates text the game no longer has: %s" % [language, stale])
		var bad := TranslationCheck.broken(translation)
		check(bad.is_empty(), "%s lost a translation or a placeholder in: %s" % [language, bad])


func test_everything_with_a_name_has_a_translation() -> void:
	check(Languages.find().has("es"), "Spanish is offered")
	_open("en")
	var app: GameApp = _scene.get_node("App")
	check(app.settings.keys().has(Languages.SETTING), "the settings offer a language")
	# The walk meets only what one season happens to bring up.
	var named: Array[String] = []
	for id in app.tips.pending():
		named.append(app.tips.text(id))
	var definitions: CrisisDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for id in definitions.terrain_ids:
		named.append(definitions.terrain(id)["name"])
	for id in definitions.upgrade_ids:
		named.append(definitions.upgrade(id)["name"])
		named.append(definitions.upgrade(id)["description"])
	for event in definitions.events:
		named.append(event["text"])
	check(named.size() > 20, "names were found to check: %d" % named.size())
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		for text in named:
			var translated := String(translation.get_message(text))
			check(not translated.is_empty(), "%s has a word for '%s'" % [language, text])
	SceneHarness.close(_scene)
