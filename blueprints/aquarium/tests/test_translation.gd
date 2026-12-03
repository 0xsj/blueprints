extends TestCase
## The game in Spanish: every word a player meets in ten minutes of keeping
## an aquarium, with every list opened, is translated, and the file
## translates nothing the game no longer says. Every language with a file
## in locale/ is tested; `make language CODE=fr` starts one.

const NONE := AquariumGame.NONE
## Text that is the same in every language. The stand-in store's price is
## among it: a copy of this game generated with a store shows it.
const NAMES: Array[String] = ["II", "OK", "Free (test)"]

var _scene: Node
var _hud: AquariumHud
var _shell: AppShell
var _rig: OrbitCameraRig
var _view: AquariumView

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
	_view = _scene.get_node("Tanks")
	_scene.get_node("Feel").enabled = false


func _tap_slot(index: int) -> void:
	var middle := _view.slot_top(index) - Vector3(0.0, 0.9, 0.0)
	_rig.tapped.emit(_rig.camera.unproject_position(middle))


func _selected() -> int:
	return SceneHarness.peek(_scene, &"_selected")


## Does what the suggested keeper would, through the HUD and the camera.
func _keep(game: AquariumGame) -> void:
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


## Every list the HUD has, opened in turn over the first tank.
func _look_at_lists(seen: Array[String]) -> void:
	if _selected() != 0:
		_tap_slot(0)
	_look(seen)
	var sheets: Array[StringName] = [
		AquariumHud.SHOP,
		AquariumHud.RESIDENTS,
		AquariumHud.TANKS,
		AquariumHud.UPGRADES,
		AquariumHud.GOALS
	]
	for sheet in sheets:
		_hud.open_sheet(sheet)
		_look(seen)
		_hud.close_sheet()
	_tap_slot(3)
	_look(seen)
	_hud.slot_closed.emit()


## Reads the words on the screen, and notes any that do not fit it.
func _look(seen: Array[String]) -> void:
	TranslationCheck.words(_scene, seen)
	FitCheck.settle(_scene)
	FitCheck.problems(_scene, _misfits)


## Keeps an aquarium for ten minutes, the same way each time, and returns
## every word shown on the way.
func _walk(language: String) -> Array[String]:
	_open(language)
	var app: Node = _scene.get_node("App")
	var seen: Array[String] = []
	_look(seen)
	_shell.call(&"_on_settings_pressed")
	_look(seen)
	_shell.call(&"_on_settings_done")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	var game: AquariumGame = SceneHarness.peek(_scene, &"_game")
	_look_at_lists(seen)
	for second in 600:
		_keep(game)
		SceneHarness.play([_scene, app], 1.0)
		if second % 15 == 0:
			_look(seen)
		if second % 150 == 149:
			_look_at_lists(seen)
	check(game.creature_count() >= 8, "the aquarium grew: %d creatures" % game.creature_count())
	# Half an hour away, and the sheet that says so.
	_shell.paused.emit()
	var left_at: float = SceneHarness.peek(_scene, &"_away_since")
	_scene.set(&"_away_since", left_at - 1800.0)
	_shell.resumed.emit()
	check_eq(_hud.open_sheet_name(), AquariumHud.AWAY, "coming back is announced")
	_look(seen)
	_hud.close_sheet()
	_shell.call(&"_on_pause_pressed")
	_shell.call(&"_on_menu_pressed")
	_shell.call(&"_on_new_game_pressed")
	_look(seen)
	SceneHarness.close(_scene)
	return seen


func test_every_word_in_ten_minutes_of_keeping_is_translated() -> void:
	var in_english := _walk("en")
	check(_misfits.is_empty(), "en: these do not fit: %s" % [_misfits])
	check(in_english.size() > 500, "the walk met plenty of words: %d" % in_english.size())
	check(in_english.has("Welcome back") and in_english.has("Residents"))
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
	# A line break is written as two characters in a script and one in a file.
	source = source.replace("\\n", "\n")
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
	# The walk meets only what ten minutes happen to bring up.
	var named: Array[String] = []
	for id in app.tips.pending():
		named.append(app.tips.text(id))
	var definitions: AquariumDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for id in definitions.tank_ids:
		named.append(definitions.tank(id)["name"])
	for id in definitions.species_ids:
		named.append(definitions.kind(id)["name"])
		named.append(definitions.kind(id)["description"])
	for id in definitions.upgrade_ids:
		named.append(definitions.upgrade(id)["name"])
		named.append(definitions.upgrade(id)["description"])
	for id in definitions.goal_ids:
		named.append(definitions.goal(id)["text"])
	for event in definitions.events:
		named.append(event["text"])
	var words: Array[String] = ["unwell", "hungry", "lonely", "unhappy", "growing", "content"]
	named.append_array(words)
	named.append_array(["dirty", "cloudy", "clean", "Sick", "Hungry", "Dirty"] as Array[String])
	check(named.size() > 50, "names were found to check: %d" % named.size())
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		for text in named:
			var translated := String(translation.get_message(text))
			check(not translated.is_empty(), "%s has a word for '%s'" % [language, text])
	SceneHarness.close(_scene)
