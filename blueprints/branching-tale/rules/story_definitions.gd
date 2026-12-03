class_name StoryDefinitions
extends RefCounted
## The game's content: a story written as passages, each with its words,
## where it is set, who is there, and the choices that lead on from it or
## the ending it is, checked on the way in. The contract is
## contracts/behavior/branching-tale.md.

const MAX_PASSAGES := 500
const MAX_CHOICES := 5
const MAX_STATS := 8
const MAX_FLAGS := 24

var title: String = ""
## The passage a story begins at.
var start: StringName = &""
## Stat ids in file order.
var stat_ids: Array[StringName] = []
## Passage ids in file order, and those of them that are endings.
var passage_ids: Array[StringName] = []
var ending_ids: Array[StringName] = []
## Every flag any passage sets, clears or asks about.
var flags: Array[StringName] = []

var _stats: Dictionary = {}
var _passages: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := StoryDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The stat with this id, or an empty dictionary. A stat has: id
## (StringName), name (String), start, least and most (int) and shown
## (bool, whether the player is shown it).
func stat(id: StringName) -> Dictionary:
	return _stats.get(id, {})


## The passage with this id, or an empty dictionary. A passage has: id
## (StringName), text (String), scene and mood (StringName), cast (an
## Array[StringName] of who is in the scene), ending (String, the title
## of the ending this is, empty for a passage that goes on) and choices,
## an Array of dictionaries with text (String), to (StringName), needs
## (an Array of conditions) and does (an Array of effects).
##
## A condition is a dictionary with one of: flag (StringName, which must
## be set), without (StringName, a flag that must not be), or stat
## (StringName) with at_least or at_most (int).
##
## An effect is a dictionary with one of: set_flag or clear_flag
## (StringName), or stat (StringName) with add (int).
func passage(id: StringName) -> Dictionary:
	return _passages.get(id, {})


func is_ending(id: StringName) -> bool:
	return not (passage(id).get("ending", "") as String).is_empty()


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	title = reader.text(data, "title", "definitions")
	var listed := reader.list(data, "stats", "definitions", false, true)
	if listed.size() > MAX_STATS:
		reader.problem("definitions", "stats must hold at most %d" % MAX_STATS)
		listed = []
	for index in listed.size():
		var where := "stats[%d]" % index
		_read_stat(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "passages", "definitions")
	if listed.size() > MAX_PASSAGES:
		reader.problem("definitions", "passages must hold at most %d" % MAX_PASSAGES)
		return
	# Every id first, so that a choice can lead to a passage written later.
	var sources: Array[Dictionary] = []
	for index in listed.size():
		var where := "passages[%d]" % index
		var source := reader.entry(listed[index], where)
		sources.append(source)
		if source.is_empty():
			continue
		var id := StringName(reader.text(source, "id", where))
		if _passages.has(id):
			reader.problem(where, "duplicate id '%s'" % id)
			sources[index] = {}
			continue
		_passages[id] = {}
		passage_ids.append(id)
	for index in sources.size():
		if not sources[index].is_empty():
			_read_passage(sources[index], "passages[%d]" % index, reader)
	start = StringName(reader.text(data, "start", "definitions"))
	if not _passages.has(start):
		reader.problem("definitions", "start names no passage: '%s'" % start)
	if ending_ids.is_empty() and not passage_ids.is_empty():
		reader.problem("definitions", "a story needs at least one ending")
	if flags.size() > MAX_FLAGS:
		reader.problem("definitions", "a story uses at most %d flags" % MAX_FLAGS)


func _read_stat(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _stats.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var least := reader.whole(source, "least", where, -99, 99, 0, false)
	var most := reader.whole(source, "most", where, least, 99, maxi(least, 9), false)
	_stats[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"least": least,
		"most": most,
		"start": reader.whole(source, "start", where, least, most, least, false),
		"shown": reader.flag(source, "shown", where, true),
	}
	stat_ids.append(id)


func _read_passage(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var id := StringName(source.get("id", ""))
	var cast: Array[StringName] = []
	for named: Variant in reader.list(source, "cast", where, false, true):
		if named is String and not (named as String).is_empty():
			cast.append(StringName(named))
		else:
			reader.problem(where, "cast must be a list of names")
	var ending := reader.text(source, "ending", where, "", false)
	var choices: Array[Dictionary] = []
	var listed := reader.list(source, "choices", where, ending.is_empty(), true)
	if listed.size() > MAX_CHOICES:
		reader.problem(where, "a passage has at most %d choices" % MAX_CHOICES)
		listed = []
	if not ending.is_empty() and not listed.is_empty():
		reader.problem(where, "an ending has no choices")
		listed = []
	if ending.is_empty() and listed.is_empty():
		reader.problem(where, "a passage that is not an ending needs a choice")
	for index in listed.size():
		var spot := "%s.choices[%d]" % [where, index]
		var choice := reader.entry(listed[index], spot)
		if choice.is_empty():
			continue
		var to := StringName(reader.text(choice, "to", spot))
		if not _passages.has(to):
			reader.problem(spot, "leads to no passage: '%s'" % to)
		(
			choices
			. append(
				{
					"text": reader.text(choice, "text", spot),
					"to": to,
					"needs": _read_conditions(choice, spot, reader),
					"does": _read_effects(choice, spot, reader),
				}
			)
		)
	_passages[id] = {
		"id": id,
		"text": reader.text(source, "text", where),
		"scene": StringName(reader.text(source, "scene", where, "", false)),
		"mood": StringName(reader.text(source, "mood", where, "", false)),
		"cast": cast,
		"ending": ending,
		"choices": choices,
	}
	if not ending.is_empty():
		ending_ids.append(id)


func _read_conditions(choice: Dictionary, where: String, reader: DefinitionReader) -> Array:
	var conditions: Array[Dictionary] = []
	var listed := reader.list(choice, "if", where, false, true)
	for index in listed.size():
		var spot := "%s.if[%d]" % [where, index]
		var source := reader.entry(listed[index], spot)
		if source.has("flag"):
			conditions.append({"flag": _flag(source, "flag", spot, reader)})
		elif source.has("without"):
			conditions.append({"without": _flag(source, "without", spot, reader)})
		elif source.has("stat") and (source.has("at_least") or source.has("at_most")):
			var id := _stat(source, spot, reader)
			var key := "at_least" if source.has("at_least") else "at_most"
			conditions.append({"stat": id, key: reader.whole(source, key, spot, -99, 99, 0)})
		elif not source.is_empty():
			reader.problem(spot, "a condition is a flag, a without, or a stat with a bound")
	return conditions


func _read_effects(choice: Dictionary, where: String, reader: DefinitionReader) -> Array:
	var effects: Array[Dictionary] = []
	var listed := reader.list(choice, "do", where, false, true)
	for index in listed.size():
		var spot := "%s.do[%d]" % [where, index]
		var source := reader.entry(listed[index], spot)
		if source.has("set_flag"):
			effects.append({"set_flag": _flag(source, "set_flag", spot, reader)})
		elif source.has("clear_flag"):
			effects.append({"clear_flag": _flag(source, "clear_flag", spot, reader)})
		elif source.has("stat") and source.has("add"):
			var id := _stat(source, spot, reader)
			effects.append({"stat": id, "add": reader.whole(source, "add", spot, -99, 99, 0)})
		elif not source.is_empty():
			reader.problem(spot, "an effect is a set_flag, a clear_flag, or a stat with an add")
	return effects


## A flag named in a condition or an effect, noted as one the story uses.
func _flag(source: Dictionary, key: String, where: String, reader: DefinitionReader) -> StringName:
	var named := StringName(reader.text(source, key, where))
	if named != &"" and not flags.has(named):
		flags.append(named)
	return named


func _stat(source: Dictionary, where: String, reader: DefinitionReader) -> StringName:
	var id := StringName(reader.text(source, "stat", where))
	if not _stats.has(id):
		reader.problem(where, "unknown stat '%s'" % id)
	return id
