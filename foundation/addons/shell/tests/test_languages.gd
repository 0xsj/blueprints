extends TestCase
## Which languages a game offers, how the player's choice is followed, and
## whether the translations the addons carry are complete and current.

const DIRECTORY := "user://_test_locale"
## Text on the shell's screens that is not words.
const _NOT_WORDS: Array[String] = ["II"]


func _clear() -> void:
	var directory := DirAccess.open(DIRECTORY)
	if directory == null:
		return
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(DIRECTORY)


func _write(file_name: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file := FileAccess.open("%s/%s" % [DIRECTORY, file_name], FileAccess.WRITE)
	file.store_string('msgid ""\nmsgstr ""\n')
	file.close()


func test_a_game_offers_the_languages_it_has_files_for() -> void:
	_clear()
	check(Languages.find(DIRECTORY).is_empty(), "no directory, no languages")
	for file_name: String in ["fr.po", "es.po", "en.po", "notes.txt", "de.pot"]:
		_write(file_name)
	check_eq(Languages.find(DIRECTORY), ["es", "fr"] as Array[String])
	_clear()


func test_a_game_with_one_language_offers_no_choice() -> void:
	check(Languages.setting([] as Array[String]).is_empty())
	var setting := Languages.setting(["es", "ja"] as Array[String])
	check_eq(setting["options"], ["system", "en", "es", "ja"] as Array[String])
	check_eq(setting["default"], "system")
	check_eq(setting["labels"]["es"], "Español", "a language is named in its own words")
	check_eq(setting["labels"]["ja"], "日本語")
	var settings := SettingsStore.new()
	check(settings.define(setting))
	check_eq(settings.option_label(Languages.SETTING, "es"), "Español")
	check_eq(settings.option_label(Languages.SETTING, "system"), "Automatic")


func test_the_choice_is_followed_only_as_far_as_the_game_goes() -> void:
	var codes: Array[String] = ["es", "fr"]
	check_eq(Languages.resolve("fr", codes, "de"), "fr", "a language chosen is shown")
	check_eq(Languages.resolve("en", codes, "es"), "en")
	check_eq(Languages.resolve("system", codes, "es"), "es", "the device's when it is offered")
	check_eq(Languages.resolve("system", codes, "es_MX"), "es", "whatever the region")
	check_eq(Languages.resolve("system", codes, "FR-ca"), "fr")
	check_eq(Languages.resolve("system", codes, "de"), "en", "and English when it is not")
	check_eq(Languages.resolve("it", codes, "es"), "en", "a language since removed falls back")
	check_eq(Languages.resolve("", codes, ""), "en")


func test_options_without_a_label_are_shown_capitalised() -> void:
	var settings := SettingsStore.new()
	settings.define_choice(&"graphics", "Graphics", "auto", ["auto", "low"], {"low": "Battery"})
	check_eq(settings.option_label(&"graphics", "auto"), "Auto")
	check_eq(settings.option_label(&"graphics", "low"), "Battery")
	check_eq(settings.option_label(&"nothing", "x"), "X")
	check_eq(settings.definition(&"graphics")["labels"], {"low": "Battery"})


## Every word shown on a control under a node, as the control holds it.
func _words(node: Node, found: Array[String]) -> void:
	var text := ""
	if node is Button or node is Label:
		text = node.get("text")
	if not text.is_empty() and not _NOT_WORDS.has(text) and not found.has(text):
		found.append(text)
	for child in node.get_children():
		_words(child, found)


func test_every_word_on_the_shells_screens_has_a_spanish_one() -> void:
	# Whatever the project offers, the addons carry Spanish for their own text.
	var codes: Array[String] = ["es"]
	check(Languages.load_all(codes) >= 3, "the addons' translations were found")
	var settings := SettingsStore.new()
	for entry: Dictionary in [
		{"key": &"sound", "kind": &"slider", "label": "Sound", "default": 0.8},
		{"key": &"haptics", "kind": &"toggle", "label": "Vibration", "default": true},
		{"key": &"reduced_motion", "kind": &"toggle", "label": "Reduce motion", "default": false},
		{
			"key": &"graphics",
			"kind": &"choice",
			"label": "Graphics",
			"default": "auto",
			"options": ["auto", "low", "medium", "high"]
		},
		Languages.setting(codes),
	]:
		check(settings.define(entry))
	var shell := AppShell.new()
	shell.pause_tree = false
	SceneHarness.add(shell)
	# No title: that is the game's own text, and not for an addon to translate.
	shell.setup("", settings)
	shell.set_settings_action(&"restore_purchases", "Restore purchases")
	TranslationServer.set_locale("es")
	shell.call(&"_on_language_changed")

	var words: Array[String] = []
	_words(shell, words)
	check(words.size() > 15, "the shell's screens were read: %d texts" % words.size())
	for text in words:
		if text.contains(": "):
			# A choice button is put together in the language already.
			check(not text.contains("Graphics") and not text.contains("Language"), text)
			continue
		check(TranslationServer.translate(text) != StringName(text), "'%s' is translated" % text)
	check(words.has("Gráficos: Automático"), "a choice shows its name and value: %s" % [words])
	check(words.has("Idioma: Automático"))
	check_eq(
		Bests.line({"known": true, "first": false, "new_best": true, "previous": 7}),
		"¡Nuevo récord! Era 7"
	)

	TranslationServer.set_locale("en")
	check_eq(
		Bests.line({"known": true, "first": false, "new_best": false, "previous": 7}),
		"Your best is 7"
	)
	SceneHarness.close(shell)


## Every script under a directory, as one text.
func _source(path: String) -> String:
	var text := ""
	for file in DirAccess.get_files_at(path):
		if file.get_extension() == "gd":
			text += FileAccess.get_file_as_string("%s/%s" % [path, file])
	for directory in DirAccess.get_directories_at(path):
		if directory != "tests" and directory != "locale":
			text += _source("%s/%s" % [path, directory])
	return text


func test_an_addons_translations_are_of_text_it_still_has() -> void:
	var checked := 0
	for addon in DirAccess.get_directories_at("res://addons"):
		var directory := "res://addons/%s/locale" % addon
		if not DirAccess.dir_exists_absolute(directory):
			continue
		var source := ""
		for file in DirAccess.get_files_at(directory):
			if file.get_extension() != "po":
				continue
			var translation := load("%s/%s" % [directory, file]) as Translation
			check(translation != null, "%s/%s can be read" % [addon, file])
			if translation == null:
				continue
			if source.is_empty():
				source = _source("res://addons/%s" % addon)
			for message in translation.get_message_list():
				checked += 1
				check(source.contains('"%s"' % message), "%s still says '%s'" % [addon, message])
				var translated := translation.get_message(message)
				check(
					not String(translated).is_empty(), "%s: '%s' is translated" % [addon, message]
				)
				check_eq(
					String(translated).count("%d"),
					message.count("%d"),
					"%s: '%s' keeps its numbers" % [addon, message]
				)
	check(checked > 20, "translations were found to check: %d" % checked)


func test_a_language_offered_here_has_a_name_that_can_be_drawn() -> void:
	check_eq(UiTheme.lacks(Languages.name_of("es") + Languages.name_of("en")), "")
	for code in Languages.find():
		var name := Languages.name_of(code)
		check_eq(UiTheme.lacks(name), "", "add a font to res://fonts for '%s'" % name)


## Counts how often it is told the words may have changed.
class Listener:
	extends Node
	var told := 0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			told += 1


## An iPhone set to plain "es" starts the game in "es" before any file is
## loaded, so choosing "es" afterwards changes nothing and tells nobody.
func test_loading_translations_tells_controls_already_made() -> void:
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("es")
	var listener := Listener.new()
	SceneHarness.add(listener)
	listener.told = 0
	check(Languages.load_all(["es"], "res://no/such/place") >= 1, "the addons' Spanish is found")
	check(listener.told >= 1, "a control made earlier is told to word itself again")
	listener.told = 0
	check_eq(Languages.load_all(["xx"], "res://no/such/place"), 0)
	check_eq(listener.told, 0, "nothing loaded, nothing said")
	SceneHarness.close(listener)
	TranslationServer.set_locale(before)
