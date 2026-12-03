class_name StoryProgress
extends RefCounted
## What a reader keeps between readings: which endings they have found.

var _content: StoryDefinitions
## Ending id to true, for those found.
var _found: Dictionary = {}


static func create(definitions: StoryDefinitions) -> StoryProgress:
	var progress := StoryProgress.new()
	progress._content = definitions
	return progress


func has_found(ending: StringName) -> bool:
	return _found.has(ending)


func found_count() -> int:
	return _found.size()


func ending_count() -> int:
	return _content.ending_ids.size()


## Notes an ending found. Returns true when it was new.
func find(ending: StringName) -> bool:
	if not _content.ending_ids.has(ending) or _found.has(ending):
		return false
	_found[ending] = true
	return true


## The progress as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var found: Array = []
	for id in _content.ending_ids:
		if _found.has(id):
			found.append(String(id))
	return {"endings": found}


## Rebuilds progress from [method to_dictionary] output. An ending the
## story no longer has is dropped. Anything else that does not fit is
## refused with [code]save_incompatible[/code].
static func restore(definitions: StoryDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var progress := StoryProgress.create(definitions)
	for named: Variant in reader.list(data, "endings", "save", true, true):
		if not (named is String):
			reader.problem("save.endings", "every ending must be a name")
		elif definitions.ending_ids.has(StringName(named)):
			progress._found[StringName(named)] = true
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved progress cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(progress)
