class_name LaunchOptions
extends RefCounted
## What the command line asked for when the game was started. Used by
## captures and smoke runs to get the same game every time. The contract is
## contracts/behavior/app.md.

## Neither load nor write saves or settings.
const NO_SAVE := "--no-save"
## Use this seed whenever the game would otherwise pick its own.
const SEED := "--seed="
## Start with the frame meter showing. Debug builds only.
const FRAME_TIME := "--frame-time"
## Show the game in this language whatever the device or the settings say,
## as far as the game is translated: --language=es.
const LANGUAGE := "--language="
## Draw the interface at this text size whatever the settings say:
## --text-size=largest.
const TEXT_SIZE := "--text-size="
## Open straight into a state the game's scene can show, in a debug build
## only: --show=debug_fight or --show=debug_fight:40, the number being the
## method's one argument. Only methods named debug_ can be asked for.
const SHOW := "--show="
## Where a debug build looks for more options, one to a line, since a phone
## has no command line to give them on. A release build never reads it.
const DEBUG_FILE := "user://launch_options.txt"
const _SHOW_PREFIX := "debug_"
const _MAX_FILE_LENGTH := 2000
const _MAX_SEED_DIGITS := 9
const _CLOCK_SEEDS := 1000000

var saving := true
var show_frame_time := false
## The seed asked for, or -1 when none was.
var fixed_seed := -1
## The language asked for, or nothing when none was.
var language := ""
## The text size asked for, or nothing when none was.
var text_size := ""
## The scene method asked for with --show, or nothing when none was.
var show_method := ""
## The whole number to pass to it, or null when it takes nothing.
var show_argument: Variant = null


## Options from the arguments given after a bare "--" when starting the game,
## followed in a debug build by those in [constant DEBUG_FILE].
static func from_command_line() -> LaunchOptions:
	var arguments := OS.get_cmdline_user_args()
	if OS.is_debug_build():
		arguments.append_array(read_file(DEBUG_FILE))
	return parse(arguments)


## The options written in a file, one to a line or with spaces between.
## Nothing when there is no such file or it is longer than a list of options
## could be.
static func read_file(path: String) -> PackedStringArray:
	if not FileAccess.file_exists(path):
		return PackedStringArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > _MAX_FILE_LENGTH:
		return PackedStringArray()
	return _words(file.get_as_text())


static func _words(text: String) -> PackedStringArray:
	var words := PackedStringArray()
	for line in text.split("\n", false):
		for word in line.strip_edges().split(" ", false):
			words.append(word)
	return words


## Options from a list of arguments. Arguments it does not know, and seeds
## that are not whole numbers of up to nine digits, are ignored.
static func parse(arguments: PackedStringArray) -> LaunchOptions:
	var options := LaunchOptions.new()
	for argument in arguments:
		if argument == NO_SAVE:
			options.saving = false
		elif argument == FRAME_TIME:
			options.show_frame_time = true
		elif argument.begins_with(LANGUAGE):
			var code := argument.trim_prefix(LANGUAGE)
			if code.length() >= 2 and code.length() <= 10 and code.is_valid_identifier():
				options.language = code
		elif argument.begins_with(TEXT_SIZE):
			var size := argument.trim_prefix(TEXT_SIZE)
			if TextSize.CHOICES.has(size):
				options.text_size = size
		elif argument.begins_with(SHOW):
			options._read_show(argument.trim_prefix(SHOW))
		elif argument.begins_with(SEED):
			var text := argument.trim_prefix(SEED)
			if _is_count(text):
				options.fixed_seed = text.to_int()
	return options


func _read_show(text: String) -> void:
	var parts := text.split(":")
	var method := parts[0]
	if parts.size() > 2 or not method.begins_with(_SHOW_PREFIX):
		return
	if not method.is_valid_identifier():
		return
	if parts.size() == 2 and not _is_count(parts[1]):
		return
	show_method = method
	show_argument = parts[1].to_int() if parts.size() == 2 else null


static func _is_count(text: String) -> bool:
	return text.is_valid_int() and text.length() <= _MAX_SEED_DIGITS and text.to_int() >= 0


## The seed to start a new game with: [param requested] when it is zero or
## more, otherwise the seed fixed on the command line, otherwise
## [param fallback].
func seed_for(requested: int, fallback: int) -> int:
	if requested >= 0:
		return requested
	if fixed_seed >= 0:
		return fixed_seed
	return fallback


## A seed taken from the clock, from 0 to 999999, for when nothing asked for
## a particular one.
static func clock_seed() -> int:
	return int(Time.get_unix_time_from_system()) % _CLOCK_SEEDS
