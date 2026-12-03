class_name TranslationCheck
extends RefCounted
## Helpers for testing that a game is translated: reading the words a scene
## shows, finding the ones a language leaves in the source language, and
## finding translations of text the game no longer says. The contract is
## contracts/behavior/testing.md.

## The locale the made-up long language is shown under: one no game here
## offers.
const LONG_LOCALE := "eo"
## Messages up to this long are stretched as a single word.
const _ONE_WORD := 14


## The text of every visible button and label under a node, in tree order,
## as each control holds it. A control translates its own text when it is
## drawn, so what it holds may still be in the source language.
static func words(node: Node, found: Array[String] = []) -> Array[String]:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return found
	if node is CanvasLayer and not (node as CanvasLayer).visible:
		return found
	if node is Button or node is Label:
		var text: String = node.get("text")
		if not text.is_empty():
			found.append(text)
	for child in node.get_children():
		words(child, found)
	return found


## Which of the words a scene showed are still in the source language.
## [param in_source] is what [method words] gave with the source language
## showing and [param in_other] what it gave at the same moments with the
## other language showing, which must be the one showing now. A word is
## translated when it differs between the two, or when the control will
## translate it as it draws. Words with no letters, and those in
## [param names], are let be. A different number of words is reported too.
static func untranslated(
	in_source: Array[String], in_other: Array[String], names: Array[String] = []
) -> Array[String]:
	var left: Array[String] = []
	if in_source.size() != in_other.size():
		left.append(
			"%d words in one language and %d in the other" % [in_source.size(), in_other.size()]
		)
		return left
	for index in in_source.size():
		if names.has(in_source[index]):
			continue
		# A label of several lines is judged line by line, or one translated
		# line would hide the others.
		var before := in_source[index].split("\n")
		var after := in_other[index].split("\n")
		if before.size() != after.size():
			before = PackedStringArray([in_source[index]])
			after = PackedStringArray([in_other[index]])
		for line in before.size():
			if not _has_letters(before[line]) or names.has(before[line]):
				continue
			var changed := after[line] != before[line]
			if changed or TranslationServer.translate(after[line]) != StringName(after[line]):
				continue
			if not left.has(before[line]):
				left.append(before[line])
	return left


## The messages of a translation that appear nowhere in [param source], the
## text of the scripts and data they should have come from. Capitals are not
## compared, since a name in the data may be shown capitalised.
static func unused(translation: Translation, source: String) -> Array[String]:
	var stale: Array[String] = []
	var lowered := source.to_lower()
	for message in translation.get_message_list():
		if not lowered.contains(message.to_lower()):
			stale.append(message)
	return stale


## The messages of a translation whose translation is empty or has lost one
## of its placeholders.
static func broken(translation: Translation) -> Array[String]:
	var bad: Array[String] = []
	for message in translation.get_message_list():
		var translated := String(translation.get_message(message))
		var same_slots := true
		for slot: String in ["%d", "%s", "%+d"]:
			if translated.count(slot) != message.count(slot):
				same_slots = false
		if translated.is_empty() or not same_slots:
			bad.append(message)
	return bad


## Every script and data file under these directories, as one text. Tests
## and translations themselves are left out.
static func source_of(directories: Array[String]) -> String:
	var text := ""
	for path in directories:
		if not DirAccess.dir_exists_absolute(path):
			continue
		for file in DirAccess.get_files_at(path):
			if file.get_extension() in ["gd", "json"]:
				text += FileAccess.get_file_as_string("%s/%s" % [path, file])
		for directory in DirAccess.get_directories_at(path):
			if directory != "tests" and directory != "locale":
				text += source_of(["%s/%s" % [path, directory]])
	return text


## A made-up language in which every message of [param language] that the
## project and its addons translate says what the source says, made
## [param by] times as long. German, Portuguese and Russian run a third or
## more longer than English; a screen that holds this holds them. Short
## messages grow as one word, as compounds do, and longer ones gain words,
## so wrapping is tried too. Placeholders are kept.
static func long_version(language: String = "es", by: float = 1.4) -> Translation:
	var long := Translation.new()
	long.locale = LONG_LOCALE
	var directories: Array[String] = ["res://locale"]
	if DirAccess.dir_exists_absolute("res://addons"):
		for addon in DirAccess.get_directories_at("res://addons"):
			directories.append("res://addons/%s/locale" % addon)
	for directory in directories:
		var path := "%s/%s.po" % [directory, language]
		if not ResourceLoader.exists(path):
			continue
		var translation := load(path) as Translation
		if translation == null:
			continue
		for message in translation.get_message_list():
			long.add_message(message, stretched(message, by))
	return long


## [param text] made [param by] times as long, a line at a time.
static func stretched(text: String, by: float = 1.4) -> String:
	var lines := PackedStringArray()
	for line in text.split("\n"):
		var extra := ceili(line.length() * (by - 1.0))
		if not _has_letters(line) or extra <= 0:
			lines.append(line)
		elif line.length() <= _ONE_WORD:
			lines.append(line + "e".repeat(extra))
		else:
			var filler := ""
			while filler.length() < extra:
				filler += " und"
			lines.append(line + filler.left(maxi(extra, 2)).rstrip(" "))
	return "\n".join(lines)


## Shows the made-up long language in place of whatever was showing.
## Returns what to give [method hide_long] afterwards.
static func show_long(language: String = "es", by: float = 1.4) -> Translation:
	var long := long_version(language, by)
	TranslationServer.add_translation(long)
	TranslationServer.set_locale(LONG_LOCALE)
	return long


## Takes the long language away again and shows the source language.
static func hide_long(long: Translation) -> void:
	TranslationServer.remove_translation(long)
	TranslationServer.set_locale("en")


## Whether a text of the source language has a letter in it. A letter is
## what has a capital and a small form, which leaves out digits, arrows and
## signs such as the one for times.
static func _has_letters(text: String) -> bool:
	for index in text.length():
		var character := text[index]
		if character.to_upper() != character.to_lower():
			return true
	return false
