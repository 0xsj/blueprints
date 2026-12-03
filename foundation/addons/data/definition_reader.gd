class_name DefinitionReader
extends RefCounted
## Reads game content from parsed data, checking every value and collecting
## every problem, so a content mistake is reported in full, with its location,
## the first time the game starts. The contract is contracts/behavior/data.md.
##
## Each read takes the object to read from, the key, and a description of
## where that object sits, such as "buildings[2]". A value that is missing or
## unusable adds a problem and the read returns its fallback, so reading can
## carry on and find the rest.

const MISSING := &"definitions_missing"
const INVALID := &"definitions_invalid"

var _problems := PackedStringArray()


## Loads a JSON file whose top level is an object. Fails with
## [code]definitions_missing[/code] or [code]definitions_invalid[/code].
static func load_json(path: String) -> Outcome:
	if not FileAccess.file_exists(path):
		return Outcome.failure(MISSING, "No definitions file at %s." % path)
	# An instance reports nothing to the engine log on bad input.
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return Outcome.failure(
			INVALID,
			(
				"%s is not valid JSON: %s on line %d."
				% [path, parser.get_error_message(), parser.get_error_line()]
			)
		)
	if not (parser.data is Dictionary):
		return Outcome.failure(INVALID, "%s must contain an object." % path)
	return Outcome.success(parser.data)


func problems() -> PackedStringArray:
	return _problems.duplicate()


func has_problems() -> bool:
	return not _problems.is_empty()


## Records a problem found by the caller's own checks.
func problem(where: String, message: String) -> void:
	_problems.append("%s: %s" % [where, message])


## [param value] when nothing went wrong, otherwise a failure whose details
## list every problem.
func outcome(value: Variant) -> Outcome:
	if _problems.is_empty():
		return Outcome.success(value)
	return Outcome.failure(
		INVALID,
		"%d problem(s) in the definitions." % _problems.size(),
		{"problems": Array(_problems)}
	)


## A non-empty string.
func text(
	source: Dictionary, key: String, where: String, fallback: String = "", required: bool = true
) -> String:
	if _absent(source, key, where, required):
		return fallback
	var value: Variant = source[key]
	if value is String and not value.is_empty():
		return value
	problem(where, "%s must be a non-empty string" % key)
	return fallback


## A whole number in a range. JSON numbers arrive as floats, so 3.0 is
## accepted and 3.5 is not.
func whole(
	source: Dictionary,
	key: String,
	where: String,
	lowest: int,
	highest: int,
	fallback: int,
	required: bool = true
) -> int:
	if _absent(source, key, where, required):
		return fallback
	var value: Variant = source[key]
	var is_whole: bool = (
		value is int or (value is float and is_finite(value) and value == floorf(value))
	)
	if not is_whole or int(value) < lowest or int(value) > highest:
		problem(where, "%s must be a whole number from %d to %d" % [key, lowest, highest])
		return fallback
	return int(value)


## A finite number in a range.
func number(
	source: Dictionary,
	key: String,
	where: String,
	lowest: float,
	highest: float,
	fallback: float,
	required: bool = true
) -> float:
	if _absent(source, key, where, required):
		return fallback
	var value: Variant = source[key]
	var is_number: bool = (value is float or value is int) and is_finite(value)
	if not is_number or value < lowest or value > highest:
		problem(where, "%s must be a number from %s to %s" % [key, lowest, highest])
		return fallback
	return float(value)


## True or false. Optional unless said otherwise.
func flag(
	source: Dictionary, key: String, where: String, fallback: bool, required: bool = false
) -> bool:
	if _absent(source, key, where, required):
		return fallback
	if source[key] is bool:
		return source[key]
	problem(where, "%s must be true or false" % key)
	return fallback


## A colour written as hex, such as "#c8553d". Optional unless said otherwise.
func color(
	source: Dictionary, key: String, where: String, fallback: Color, required: bool = false
) -> Color:
	if _absent(source, key, where, required):
		return fallback
	var value: Variant = source[key]
	if value is String and Color.html_is_valid(value):
		return Color.html(value)
	problem(where, "%s must be a hex colour such as #c8553d" % key)
	return fallback


## One of a fixed list of strings.
func choice(
	source: Dictionary,
	key: String,
	where: String,
	options: Array,
	fallback: String,
	required: bool = true
) -> String:
	if _absent(source, key, where, required):
		return fallback
	var value: Variant = source[key]
	if value is String and options.has(value):
		return value
	problem(where, "%s must be one of: %s" % [key, ", ".join(options)])
	return fallback


## A list. An empty list is a problem unless [param allow_empty] is true.
func list(
	source: Dictionary, key: String, where: String, required: bool = true, allow_empty: bool = false
) -> Array:
	if _absent(source, key, where, required):
		return []
	var value: Variant = source[key]
	if not (value is Array):
		problem(where, "%s must be a list" % key)
		return []
	if value.is_empty() and not allow_empty:
		problem(where, "%s must not be empty" % key)
	return value


## An object with string keys.
func object(source: Dictionary, key: String, where: String, required: bool = true) -> Dictionary:
	if _absent(source, key, where, required):
		return {}
	if source[key] is Dictionary:
		return source[key]
	problem(where, "%s must be an object" % key)
	return {}


## A list entry that must itself be an object; anything else is a problem and
## comes back empty.
func entry(value: Variant, where: String) -> Dictionary:
	if value is Dictionary:
		return value
	problem(where, "must be an object")
	return {}


func _absent(source: Dictionary, key: String, where: String, required: bool) -> bool:
	if source.has(key):
		return false
	if required:
		problem(where, "%s is required" % key)
	return true
