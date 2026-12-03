extends TestCase
## The game in Spanish: every word a player meets from the menu to the end
## of the last level is translated, and the file translates nothing the game no
## longer says. Every language with a file in locale/ is tested;
## `make language CODE=fr` starts one.

## Text that is the same in every language.
const NAMES: Array[String] = ["II", "OK"]

var _scene: Node
var _hud: CrawlHud
var _shell: AppShell

## What the walk found cut off, off the screen or out of its panel.
var _misfits: Array[String] = []
## True while the walk is in the made-up long language.
var _long := false
var _stretched: Translation
## The text size the walk is made at; the standard one when empty.
var _text_size := ""


func _open(language: String) -> void:
	_misfits.clear()
	var arguments: PackedStringArray = ["--no-save", "--language=%s" % language]
	if not _text_size.is_empty():
		arguments.append("--text-size=%s" % _text_size)
	_scene = SceneHarness.open("res://main.tscn", arguments)
	if _long:
		_stretched = TranslationCheck.show_long()
	_hud = _scene.get_node("Hud")
	_shell = _scene.get_node("Shell")
	_scene.get_node("Feel").enabled = false


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _scene.get_node("App")], seconds)


## Reads the words on the screen, and notes any that do not fit it.
func _look(seen: Array[String]) -> void:
	TranslationCheck.words(_scene, seen)
	FitCheck.settle(_scene)
	FitCheck.problems(_scene, _misfits)


func _run() -> CrawlRun:
	return SceneHarness.peek(_scene, &"_run")


## Plays from the menu through a new hero's first steps and each tip, the
## bag with things in it, every floor fought by itself with its boss
## awake, what is said large, and each way a floor can end, the same way
## each time, and returns every word shown on the way.
func _walk(language: String) -> Array[String]:
	_open(language)
	var seen: Array[String] = []
	var content: CrawlDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_look(seen)
	_shell.call(&"_on_settings_pressed")
	_look(seen)
	_shell.call(&"_on_settings_done")
	_scene.call(&"debug_fresh")
	_play(0.2)
	_look(seen)
	_scene.call(&"steer", Vector2(1, 0))
	_play(0.3)
	_scene.call(&"steer", Vector2.ZERO)
	_look(seen)
	_scene.call(&"press", &"attack", true)
	_scene.call(&"press", &"attack", false)
	var hero: CrawlHero = SceneHarness.peek(_scene, &"_hero")
	hero.take(CrawlItems.roll(content, SeededRng.new(3), 1))
	_play(0.3)
	_look(seen)
	_scene.call(&"debug_bag")
	_look(seen)
	_hud.equip_button(0).pressed.emit()
	_look(seen)
	_hud.sell_button(0).pressed.emit()
	_look(seen)
	hero = SceneHarness.peek(_scene, &"_hero")
	while not hero.bag.is_empty():
		_scene.call(&"sell", 0)
	_look(seen)
	for index in content.floors.size():
		_scene.call(&"debug_fight", index)
		_run().boss()["state"] = &"chasing"
		_play(0.2)
		_look(seen)
	for said: StringName in [&"bag_full", &"boss_down"]:
		_scene.call(&"_react", {"kind": said})
		_look(seen)
	_scene.call(&"_react", {"kind": &"level_up", "level": 12})
	_look(seen)
	_scene.call(&"debug_cleared", 0)
	_look(seen)
	_scene.call(&"debug_cleared", content.floors.size() - 1)
	_look(seen)
	_scene.call(&"debug_fell")
	_look(seen)
	_hud.go_button().pressed.emit()
	_shell.pause()
	_look(seen)
	_shell.call(&"_on_menu_pressed")
	_look(seen)
	SceneHarness.close(_scene)
	return seen


func test_every_word_from_menu_to_the_last_level_is_translated() -> void:
	var in_english := _walk("en")
	check(_misfits.is_empty(), "en: these do not fit: %s" % [_misfits])
	check(in_english.size() > 40, "the walk met plenty of words: %d" % in_english.size())
	for met: String in [
		"Floor cleared",
		"The dungeon is cleared",
		"You fell",
		"The bag is full",
		"Level 12",
		"The way down is open",
		"Warden",
		"Better",
		"There is nothing in the bag.",
		"Attack"
	]:
		check(in_english.has(met), "the walk met '%s'" % met)
	for language in Languages.find():
		var in_other := _walk(language)
		check(_misfits.is_empty(), "%s: these do not fit: %s" % [language, _misfits])
		# The walk leaves the language showing, which is what is asked of it.
		var left := TranslationCheck.untranslated(in_english, in_other, NAMES)
		# The game's own name is not translated.
		var title: String = ProjectSettings.get_setting("application/config/name", "")
		left.erase(title)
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
	_long = false
	check(seen.size() > 40, "the walk met plenty of words: %d" % seen.size())
	check(_misfits.is_empty(), "longer words do not fit: %s" % [_misfits])


## A player who asks for the largest text is given an interface drawn
## three tenths larger, on a screen that many times smaller to it.
func test_the_largest_text_still_fits() -> void:
	_text_size = TextSize.LARGEST
	var seen := _walk("en")
	check(seen.size() > 40, "the walk met plenty of words: %d" % seen.size())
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
	check(seen.size() > 40, "the walk met plenty of words: %d" % seen.size())
	check(_misfits.is_empty(), "longer words at the largest text do not fit: %s" % [_misfits])


func test_the_file_translates_only_what_the_game_says() -> void:
	var source := TranslationCheck.source_of(["res://game", "res://rules", "res://data"])
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		check(translation != null, "%s can be read" % language)
		if translation == null:
			continue
		check(translation.get_message_count() > 10)
		var stale := TranslationCheck.unused(translation, source)
		check(stale.is_empty(), "%s translates text the game no longer has: %s" % [language, stale])
		var bad := TranslationCheck.broken(translation)
		check(bad.is_empty(), "%s lost a translation or a placeholder in: %s" % [language, bad])


func test_the_game_offers_the_languages_it_has() -> void:
	check(Languages.find().has("es"), "Spanish is offered")
	_open("en")
	var app: GameApp = _scene.get_node("App")
	check(app.settings.keys().has(Languages.SETTING), "the settings offer a language")
	var named: Array[String] = ["Something went wrong"]
	for id in app.tips.pending():
		named.append(app.tips.text(id))
	var definitions: CrawlDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for floor in definitions.floors:
		named.append(floor["name"])
	for id in definitions.enemy_ids:
		named.append(definitions.enemy(id)["name"])
	check_eq(named.size(), 4 + definitions.floors.size() + definitions.enemy_ids.size())
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		for text in named:
			var translated := String(translation.get_message(text))
			check(not translated.is_empty(), "%s has a word for '%s'" % [language, text])
	SceneHarness.close(_scene)
