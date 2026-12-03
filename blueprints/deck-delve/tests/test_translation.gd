extends TestCase
## The game in Spanish: every word a player meets from the menu to the
## results is translated, and the file translates nothing the game no longer
## says. Every language with a file in locale/ is tested; `make language CODE=fr`
## starts one.

## Text that is the same in every language.
const NAMES: Array[String] = ["II", "OK"]

var _scene: Node
var _hud: DeckHud
var _shell: AppShell
var _view: DeckView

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
	_view = _scene.get_node("Stage")
	_scene.get_node("Feel").enabled = false


func _play(seconds: float) -> void:
	SceneHarness.play([_scene, _scene.get_node("App")], seconds)


## Reads the words on the screen, and notes any that do not fit it.
func _look(seen: Array[String]) -> void:
	TranslationCheck.words(_scene, seen)
	FitCheck.settle(_scene)
	FitCheck.problems(_scene, _misfits)


## Plays from the menu to the results, the same way each time, and
## returns every word shown on the way: each tip, every card in a hand
## and in the deck, every enemy with every move it has, a card offered, a
## rest, a run lost and a run the pilot plays to its end.
func _walk(language: String) -> Array[String]:
	_open(language)
	var seen: Array[String] = []
	var content: DeckDefinitions = SceneHarness.peek(_scene, &"_definitions")
	_look(seen)
	_shell.call(&"_on_settings_pressed")
	_look(seen)
	_shell.call(&"_on_settings_done")
	_shell.start_playing()
	_shell.new_game_requested.emit()
	var run: DeckRun = SceneHarness.peek(_scene, &"_run")
	# Each tip in turn.
	_play(0.2)
	_look(seen)
	_hud.card_pressed.emit(0)
	_play(0.2)
	_look(seen)
	_hud.enemy_pressed.emit(0)
	_play(0.2)
	_look(seen)
	# Every card there is, a hand at a time, and then all in the deck.
	var battle := run.battle
	battle.block = 3
	battle.weak = 1
	battle.exposed = 1
	for from in range(0, content.card_ids.size(), 6):
		battle.hand = content.card_ids.slice(from, from + 6)
		_scene.call(&"_after")
		_look(seen)
	run.deck = content.card_ids.duplicate()
	_hud.open_deck(run, false)
	_look(seen)
	_hud.open_deck(run, true)
	_look(seen)
	_hud.close_sheets()
	# Every enemy, at each of its moves, with everything that can ail it.
	for id in content.enemy_ids:
		var moves: Array = content.enemy(id)["moves"]
		for move in moves.size():
			battle.enemies = [
				{
					"kind": id,
					"health": 9,
					"full": 12,
					"block": 2,
					"weak": 1,
					"exposed": 1,
					"next": move,
					"strength": 1.0
				}
			]
			battle.target = 0
			_scene.call(&"_after")
			_look(seen)
	_shell.call(&"_on_pause_pressed")
	_look(seen)
	_shell.call(&"_on_menu_pressed")
	# What follows a fight, each kind of stage, and both ways a run ends.
	_scene.call(&"debug_reward")
	_look(seen)
	_scene.call(&"debug_rest")
	_look(seen)
	for stage in content.stages.size():
		_scene.call(&"debug_stage", stage)
		_look(seen)
	_scene.call(&"debug_fresh")
	run = SceneHarness.peek(_scene, &"_run")
	run.battle.health = 1
	for turn in 4:
		_hud.end_turn_pressed.emit()
	_play(1.0)
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS, "the run nobody defended ended")
	_look(seen)
	seen.append(_shell.results_text())
	_shell.play_again_requested.emit()
	_scene.call(&"debug_stage", content.stages.size() - 1)
	run = SceneHarness.peek(_scene, &"_run")
	if not run.is_over():
		for enemy in run.battle.enemies:
			enemy["health"] = 0
		run.battle.is_won = true
		run.settle()
		_scene.call(&"_show_stage")
	check_eq(_shell.flow.screen, ShellFlow.Screen.RESULTS, "and the run won ended")
	_look(seen)
	seen.append(_shell.results_text())
	_shell.call(&"_on_menu_pressed")
	_look(seen)
	SceneHarness.close(_scene)
	return seen


func test_every_word_from_menu_to_results_is_translated() -> void:
	var in_english := _walk("en")
	check(_misfits.is_empty(), "en: these do not fit: %s" % [_misfits])
	check(in_english.size() > 40, "the walk met plenty of words: %d" % in_english.size())
	for met: String in ["Take a card", "You fell", "End turn", "A place to rest", "Your deck"]:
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
	var named: Array[String] = [
		"Furthest stage", "Most health left at the end", "Something went wrong"
	]
	for id in app.tips.pending():
		named.append(app.tips.text(id))
	var definitions: DeckDefinitions = SceneHarness.peek(_scene, &"_definitions")
	for id in definitions.card_ids:
		named.append(definitions.card(id)["name"])
		named.append(definitions.card(id)["description"])
	for id in definitions.enemy_ids:
		named.append(definitions.enemy(id)["name"])
	var things := definitions.card_ids.size() * 2 + definitions.enemy_ids.size()
	check_eq(named.size(), 6 + things)
	for language in Languages.find():
		var translation := load("res://locale/%s.po" % language) as Translation
		for text in named:
			var translated := String(translation.get_message(text))
			check(not translated.is_empty(), "%s has a word for '%s'" % [language, text])
	SceneHarness.close(_scene)
