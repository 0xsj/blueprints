class_name StoryExplorer
extends RefCounted
## Reads a story every way it can be read, to find what its author
## cannot see by reading it once: a passage nothing leads to, an ending
## nobody can reach, and a place where every choice is shut.

## The most different states looked at before giving up.
const MOST_STATES := 200000


## Explores a story from its start. On success the value has: reached (an
## Array[StringName] of every passage that can be come to), unreached
## (those that cannot), endings (a Dictionary from each ending that can
## be reached to the fewest choices that reach it), stuck (an
## Array[StringName] of passages where, in some reading, no choice is
## open), paths (a Dictionary from each passage reached to the choices,
## by their places, that reach it soonest) and states (int, how many
## were looked at). Fails with [code]too_many[/code] past the limit.
static func explore(content: StoryDefinitions, most: int = MOST_STATES) -> Outcome:
	var first := StoryRun.create(content)
	var seen := {first.key(): true}
	var waiting: Array = [[first, [] as Array[int]]]
	var paths := {first.at: [] as Array[int]}
	var endings := {}
	var stuck: Array[StringName] = []
	var next := 0
	while next < waiting.size():
		var run: StoryRun = waiting[next][0]
		var path: Array[int] = waiting[next][1]
		next += 1
		if run.is_over():
			if not endings.has(run.at):
				endings[run.at] = path.size()
			continue
		var open := run.choices()
		if open.is_empty() and not stuck.has(run.at):
			stuck.append(run.at)
		for choice in open:
			var onward := run.copy()
			onward.choose(choice["index"])
			var onward_path := path.duplicate()
			onward_path.append(int(choice["index"]))
			if not paths.has(onward.at):
				paths[onward.at] = onward_path
			if seen.has(onward.key()):
				continue
			seen[onward.key()] = true
			if seen.size() > most:
				return Outcome.failure(&"too_many", "Too many ways through to read them all.")
			waiting.append([onward, onward_path])
	var reached: Array[StringName] = []
	var unreached: Array[StringName] = []
	for id in content.passage_ids:
		if paths.has(id):
			reached.append(id)
		else:
			unreached.append(id)
	return (
		Outcome
		. success(
			{
				"reached": reached,
				"unreached": unreached,
				"endings": endings,
				"stuck": stuck,
				"paths": paths,
				"states": seen.size(),
			}
		)
	)
