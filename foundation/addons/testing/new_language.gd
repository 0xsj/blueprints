extends SceneTree
## Starts a translation: writes an empty file for a new language beside
## every translation file of a language the project already has, with the
## same messages in the same order and nothing translated yet.
##
##   godot --headless --path . -s res://addons/testing/new_language.gd -- --code=fr
##
## Options, after the bare "--":
##   --code=CODE   the new language's code: fr, de, pt_BR (required)
##   --from=CODE   the language to copy the messages of (default: the first
##                 one res://locale has)
## It never writes over a file that is there. Exits 0 when at least one file
## was written. The contract is contracts/behavior/testing.md.

const _GAME := "res://locale"
const _ADDONS := "res://addons"


func _initialize() -> void:
	var code := ""
	var from := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--code="):
			code = argument.trim_prefix("--code=")
		elif argument.begins_with("--from="):
			from = argument.trim_prefix("--from=")
	if from.is_empty():
		from = _first_language()
	if not _is_code(code) or from.is_empty() or code == from or code == "en":
		printerr("usage: -- --code=fr [--from=es]; the project needs one translation to copy")
		quit(2)
		return
	var written := 0
	for directory in _directories():
		var source := "%s/%s.po" % [directory, from]
		var target := "%s/%s.po" % [directory, code]
		if not FileAccess.file_exists(source):
			continue
		if FileAccess.file_exists(target):
			print("kept     %s (already there)" % target)
			continue
		var text := emptied(FileAccess.get_file_as_string(source), code)
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			printerr("could not write %s" % target)
			continue
		file.store_string(text)
		file.close()
		written += 1
		print("wrote    %s (%d messages to translate)" % [target, text.count('\nmsgstr ""') - 1])
	if written == 0:
		printerr("nothing written")
		quit(1)
		return
	print("Translate each msgstr, then run the tests: they list what is left.")
	quit(0)


## The text of a translation file with every translation taken out and its
## language set to [param code]. Comments, order and messages are kept.
static func emptied(text: String, code: String) -> String:
	var lines := PackedStringArray()
	# The first entry is the file's header, whose msgstr is kept.
	var entries := 0
	var dropping := false
	for line in text.split("\n"):
		if line.begins_with("msgid "):
			entries += 1
			dropping = false
		if dropping and line.begins_with('"'):
			continue
		dropping = false
		if line.begins_with('"Language:'):
			lines.append('"Language: %s\\n"' % code)
		elif line.begins_with("msgstr ") and entries > 1:
			lines.append('msgstr ""')
			dropping = true
		elif line.begins_with("#") and entries == 0:
			# The source file's own opening comment describes another language.
			continue
		else:
			lines.append(line)
	return "# %s: to be translated.\n" % code + "\n".join(lines)


static func _is_code(code: String) -> bool:
	if code.length() < 2 or code.length() > 8:
		return false
	for index in code.length():
		var character := code[index]
		if not (character == "_" or character.to_lower() != character.to_upper()):
			return false
	return true


static func _first_language() -> String:
	if not DirAccess.dir_exists_absolute(_GAME):
		return ""
	var files := Array(DirAccess.get_files_at(_GAME))
	files.sort()
	for file: String in files:
		if file.get_extension() == "po":
			return file.get_basename()
	return ""


static func _directories() -> Array[String]:
	var found: Array[String] = [_GAME]
	if DirAccess.dir_exists_absolute(_ADDONS):
		var names := Array(DirAccess.get_directories_at(_ADDONS))
		names.sort()
		for addon: String in names:
			found.append("%s/%s/locale" % [_ADDONS, addon])
	return found
