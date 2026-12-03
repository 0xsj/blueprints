class_name Languages
extends RefCounted
## Finds the translations a game ships and lets the player choose between
## them. A game is offered in a language when it has a file for it in
## res://locale, named by its code: es.po, fr.po. Addons keep translations
## of their own text beside them, and those are loaded for the languages the
## game offers and no others, so a game is never half translated because an
## addon knew a language it did not. The contract is
## contracts/behavior/shell.md.

const SETTING := &"language"
const SYSTEM := "system"
## The language the game's own text is written in.
const SOURCE := "en"
const GAME_DIRECTORY := "res://locale"
const ADDONS_DIRECTORY := "res://addons"
## What each language calls itself. One that is not listed is shown as the
## engine names it, in English.
const NAMES := {
	"en": "English",
	"es": "Español",
	"fr": "Français",
	"de": "Deutsch",
	"it": "Italiano",
	"pt": "Português",
	"nl": "Nederlands",
	"pl": "Polski",
	"tr": "Türkçe",
	"ru": "Русский",
	"ja": "日本語",
	"ko": "한국어",
	"zh": "中文",
}


## The codes of the languages a directory has files for, sorted, without the
## source language.
static func find(directory: String = GAME_DIRECTORY) -> Array[String]:
	var codes: Array[String] = []
	if not DirAccess.dir_exists_absolute(directory):
		return codes
	for file in DirAccess.get_files_at(directory):
		if file.get_extension() != "po":
			continue
		var code := file.get_basename()
		if code != SOURCE and not code.is_empty() and not codes.has(code):
			codes.append(code)
	codes.sort()
	return codes


## Gives the engine every translation there is for these languages: the
## game's own, then each addon's. Returns how many files were taken.
static func load_all(
	codes: Array[String], game: String = GAME_DIRECTORY, addons: String = ADDONS_DIRECTORY
) -> int:
	var directories: Array[String] = [game]
	var names := DirAccess.get_directories_at(addons)
	names.sort()
	for addon in names:
		directories.append("%s/%s/locale" % [addons, addon])
	var taken := 0
	for directory in directories:
		for code in codes:
			var path := "%s/%s.po" % [directory, code]
			if not ResourceLoader.exists(path):
				continue
			var translation := load(path) as Translation
			if translation == null:
				continue
			TranslationServer.add_translation(translation)
			taken += 1
	# Controls made before now worded themselves without these. The engine
	# tells them only when the language changes, and it may not: a device
	# set to plain "es" starts in "es". So they are told here.
	var tree := Engine.get_main_loop() as SceneTree
	if taken > 0 and tree != null and tree.root != null:
		tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	return taken


## What a language calls itself.
static func name_of(code: String) -> String:
	if NAMES.has(code):
		return NAMES[code]
	var named := TranslationServer.get_locale_name(code)
	return named if not named.is_empty() else code


## A setting ready to define on a settings store: follow the device, the
## source language, or one of [param codes]. Empty when there are none, so a
## game with one language offers no choice.
static func setting(codes: Array[String]) -> Dictionary:
	if codes.is_empty():
		return {}
	var options: Array[String] = [SYSTEM, SOURCE]
	var labels := {SYSTEM: "Automatic", SOURCE: name_of(SOURCE)}
	for code in codes:
		options.append(code)
		labels[code] = name_of(code)
	return {
		"key": SETTING,
		"kind": &"choice",
		"label": "Language",
		"default": SYSTEM,
		"options": options,
		"labels": labels,
	}


## The language to show for what the player chose: their choice when the
## game has it, the device's language when they follow it and the game has
## that, and otherwise the source language. [param device] is the device's
## language code; a region after it, as in es_MX, is ignored.
static func resolve(choice: String, codes: Array[String], device: String) -> String:
	if choice == SOURCE or codes.has(choice):
		return choice
	if choice == SYSTEM:
		var language := device.split("_")[0].split("-")[0].to_lower()
		if codes.has(language):
			return language
	return SOURCE


## Shows the game in the language chosen.
static func apply(choice: String, codes: Array[String]) -> void:
	TranslationServer.set_locale(resolve(choice, codes, OS.get_locale_language()))
