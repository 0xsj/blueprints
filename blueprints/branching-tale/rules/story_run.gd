class_name StoryRun
extends RefCounted
## One reading of the story: the passage the reader is at, the flags set
## and the stats, as the choices made have left them. Nothing in it is
## left to chance. The contract is contracts/behavior/branching-tale.md.

var content: StoryDefinitions
var at: StringName = &""
## How many choices have been made.
var steps := 0
var events := EventLog.new()

## Flag to true, for those set.
var _flags: Dictionary = {}
## Stat id to its value.
var _stats: Dictionary = {}


## A reading from the story's first passage.
static func create(definitions: StoryDefinitions) -> StoryRun:
	var run := StoryRun.new()
	run.content = definitions
	run.at = definitions.start
	for id in definitions.stat_ids:
		run._stats[id] = definitions.stat(id)["start"]
	return run


## The passage the reader is at, as StoryDefinitions describes one.
func passage() -> Dictionary:
	return content.passage(at)


func is_over() -> bool:
	return content.is_ending(at)


func has_flag(flag: StringName) -> bool:
	return _flags.has(flag)


## A stat's value, 0 for one the story does not have.
func stat(id: StringName) -> int:
	return _stats.get(id, 0)


## The choices open now, in the order they are written: each a dictionary
## with index (int, its place among all the passage's choices, which is
## what [method choose] takes) and text (String). A choice whose
## conditions are not met is not among them.
func choices() -> Array[Dictionary]:
	var open: Array[Dictionary] = []
	var all: Array = passage().get("choices", [])
	for index in all.size():
		if _allows(all[index]["needs"]):
			open.append({"index": index, "text": all[index]["text"]})
	return open


## Takes a choice, by its place among the passage's choices: what it does
## is done, and the reader goes to where it leads. Fails with
## [code]over[/code] at an ending, [code]no_choice[/code] for a place
## that is not one, and [code]not_open[/code] for a choice whose
## conditions are not met.
func choose(index: int) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The story has ended.")
	var all: Array = passage().get("choices", [])
	if index < 0 or index >= all.size():
		return Outcome.failure(&"no_choice", "There is no such choice.")
	var choice: Dictionary = all[index]
	if not _allows(choice["needs"]):
		return Outcome.failure(&"not_open", "That choice is not open.")
	for effect: Dictionary in choice["does"]:
		_apply(effect)
	var from := at
	at = choice["to"]
	steps += 1
	events.add({"kind": &"chose", "from": from, "to": at, "choice": index})
	if is_over():
		events.add({"kind": &"ended", "ending": at})
	return Outcome.success(at)


## Everything that decides what happens next, as one piece of text: the
## same for two readings that can no longer be told apart.
func key() -> String:
	var set_flags: Array = _flags.keys()
	set_flags.sort()
	var values := PackedStringArray()
	for id in content.stat_ids:
		values.append(str(_stats[id]))
	return "%s|%s|%s" % [at, ",".join(set_flags), ",".join(values)]


## A reading that stands where this one does and can go its own way.
func copy() -> StoryRun:
	var other := StoryRun.new()
	other.content = content
	other.at = at
	other.steps = steps
	other._flags = _flags.duplicate()
	other._stats = _stats.duplicate()
	return other


## The reading as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var set_flags: Array = []
	for flag: StringName in _flags:
		set_flags.append(String(flag))
	set_flags.sort()
	var values := {}
	for id: StringName in _stats:
		values[String(id)] = _stats[id]
	return {"at": String(at), "steps": steps, "flags": set_flags, "stats": values}


## Rebuilds a reading from [method to_dictionary] output. Anything that
## does not fit the given story is refused with
## [code]save_incompatible[/code] and every problem listed.
static func restore(definitions: StoryDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var run := StoryRun.create(definitions)
	run.at = StringName(reader.text(data, "at", "save"))
	if definitions.passage(run.at).is_empty():
		reader.problem("save", "unknown passage '%s'" % run.at)
	run.steps = reader.whole(data, "steps", "save", 0, 1000000, 0)
	for named: Variant in reader.list(data, "flags", "save", true, true):
		if not (named is String) or not definitions.flags.has(StringName(named)):
			reader.problem("save.flags", "unknown flag '%s'" % str(named))
			continue
		run._flags[StringName(named)] = true
	var values := reader.object(data, "stats", "save", not definitions.stat_ids.is_empty())
	for id in definitions.stat_ids:
		var described := definitions.stat(id)
		run._stats[id] = reader.whole(
			values, String(id), "save.stats", described["least"], described["most"], 0
		)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved reading cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(run)


func _allows(conditions: Array) -> bool:
	for condition: Dictionary in conditions:
		if condition.has("flag") and not _flags.has(condition["flag"]):
			return false
		if condition.has("without") and _flags.has(condition["without"]):
			return false
		if condition.has("at_least") and stat(condition["stat"]) < int(condition["at_least"]):
			return false
		if condition.has("at_most") and stat(condition["stat"]) > int(condition["at_most"]):
			return false
	return true


func _apply(effect: Dictionary) -> void:
	if effect.has("set_flag"):
		_flags[effect["set_flag"]] = true
	elif effect.has("clear_flag"):
		_flags.erase(effect["clear_flag"])
	elif effect.has("stat"):
		var described := content.stat(effect["stat"])
		var value: int = stat(effect["stat"]) + int(effect["add"])
		_stats[effect["stat"]] = clampi(value, described["least"], described["most"])
