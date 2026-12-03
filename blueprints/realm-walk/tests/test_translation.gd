extends TestCase
## The game in Spanish: every word a player meets from the menu to the end
## of the last level is translated, and the file translates nothing the game no
## longer says. Every language with a file in locale/ is tested;
## `make language CODE=fr` starts one.

## Text that is the same in every language.
const NAMES: Array[String] = ["II", "OK", "Tovin"]

var _scene: Node
var _hud: RealmHud
var _shell: AppShell
var _seen: Array[String] = []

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


func _run() -> RealmRun:
	return SceneHarness.peek(_scene, &"_run")


func _close_sheet() -> void:
	_look(_seen)
	_hud.close_sheets()


## Plays from the menu through a new hero's first steps and each tip,
## every quest taken from its giver and handed back, everyone's small
## talk, something gathered, the journal, the bag, what is said large and
## a fall, the same way each time, and returns every word shown.
func _walk(language: String) -> Array[String]:
	_open(language)
	_seen = []
	var content: RealmDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_look(_seen)
	_shell.call(&"_on_settings_pressed")
	_look(_seen)
	_shell.call(&"_on_settings_done")
	_scene.call(&"debug_fresh")
	_play(0.2)
	_look(_seen)
	_scene.call(&"steer", Vector2(0, -1))
	_play(0.3)
	_scene.call(&"steer", Vector2.ZERO)
	_look(_seen)
	_scene.call(&"look", Vector2(0.1, 0.0))
	_play(0.2)
	_look(_seen)
	var run := _run()
	var journal := run.hero.journal
	for id in content.quest_ids:
		var quest := content.quest(id)
		run.at = content.npc(quest["giver"])["at"] + Vector2(1.0, 0.5)
		_play(0.1)
		_look(_seen)
		_scene.call(&"interact")
		_close_sheet()
		_play(0.1)
		_look(_seen)
		for index in (quest["steps"] as Array).size():
			journal.active[id][index] = quest["steps"][index]["count"]
		_play(0.1)
		_look(_seen)
		_scene.call(&"interact")
		_close_sheet()
	for id in content.npc_ids:
		run.at = content.npc(id)["at"] + Vector2(1.0, 0.5)
		_play(0.1)
		_scene.call(&"interact")
		_close_sheet()
	run.at = content.nodes[0]["at"] + Vector2(1.0, 0.5)
	_play(0.1)
	_look(_seen)
	_scene.call(&"press", &"journal", true)
	_close_sheet()
	for said: StringName in [&"bag_full", &"quest_ready"]:
		_scene.call(&"_react", {"kind": said})
		_look(_seen)
	_scene.call(&"_react", {"kind": &"level_up", "level": 12})
	_look(_seen)
	for id in content.place_ids:
		_scene.call(&"_react", {"kind": &"discovered", "place": id})
		_look(_seen)
	_scene.call(&"debug_bag")
	_look(_seen)
	_hud.equip_button(0).pressed.emit()
	_look(_seen)
	_hud.sell_button(0).pressed.emit()
	_close_sheet()
	_scene.call(&"debug_fresh")
	_scene.call(&"press", &"journal", true)
	_close_sheet()
	_run().call(&"_hurt", 9999.0)
	_play(0.2)
	_look(_seen)
	_scene.call(&"wake")
	_shell.pause()
	_look(_seen)
	_shell.call(&"_on_menu_pressed")
	_look(_seen)
	SceneHarness.close(_scene)
	return _seen


func test_every_word_from_menu_to_the_last_level_is_translated() -> void:
	var in_english := _walk("en")
	check(_misfits.is_empty(), "en: these do not fit: %s" % [_misfits])
	check(in_english.size() > 40, "the walk met plenty of words: %d" % in_english.size())
	for met: String in [
		"You fell",
		"The bag is full",
		"Level 12",
		"Found: Stormcrown",
		"Quest ready to hand in",
		"Journal",
		"Talk",
		"Gather",
		"Elder Mara",
		"Wake"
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
	var definitions: RealmDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for id in definitions.quest_ids:
		for part: String in ["name", "offer", "thanks"]:
			named.append(definitions.quest(id)[part])
	for id in definitions.enemy_ids:
		named.append(definitions.enemy(id)["name"])
	for id in definitions.place_ids:
		named.append(definitions.place(id)["name"])
	for id in definitions.npc_ids:
		named.append(definitions.npc(id)["name"])
		named.append(definitions.npc(id)["says"])
	check(named.size() > 50)
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		for text in named:
			var translated := String(translation.get_message(text))
			check(not translated.is_empty(), "%s has a word for '%s'" % [language, text])
	SceneHarness.close(_scene)
