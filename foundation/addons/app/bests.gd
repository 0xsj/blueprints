class_name Bests
extends RefCounted
## The best result a player has had at each thing a game keeps score of: a
## highest score, a fastest time. The game says what it keeps and hands in
## each result; this remembers the best of them and says when one is beaten.
## It knows nothing of other players: a leaderboard would listen to
## [signal beaten]. The contract is contracts/behavior/app.md.

## A result was better than any before it, or the first of its kind.
signal beaten(id: StringName, value: int)

const MAX_KINDS := 32
const MAX_VALUE := 1000000000

var _order: Array[StringName] = []
var _kinds := {}
var _held := {}


## Adds something to keep the best of. [param higher_is_better] is false for
## a time or a count of mistakes. An empty id or title, an id already used,
## or one more than [constant MAX_KINDS] is refused.
func define(id: StringName, title: String, higher_is_better: bool = true) -> bool:
	if id == &"" or title.is_empty() or _kinds.has(id) or _order.size() >= MAX_KINDS:
		return false
	_kinds[id] = {"id": id, "title": title, "higher": higher_is_better}
	_order.append(id)
	return true


## The ids defined, in order.
func ids() -> Array[StringName]:
	return _order.duplicate()


## A kind's id, title and whether higher is better, or an empty dictionary.
func describe(id: StringName) -> Dictionary:
	return (_kinds[id] as Dictionary).duplicate() if _kinds.has(id) else {}


## Whether any result has been handed in for a kind.
func has(id: StringName) -> bool:
	return _held.has(id)


## The best result so far, or [param otherwise] when there is none.
func best(id: StringName, otherwise: int = 0) -> int:
	return _held.get(id, otherwise)


## Hands in a result. Returns what came of it: [code]known[/code], false for
## a kind nobody defined, when nothing else is filled in; [code]value[/code]
## as it was counted, kept within plus and minus [constant MAX_VALUE];
## [code]new_best[/code], true for the first result and for one that beats
## the best; [code]first[/code]; and [code]previous[/code], the best before
## this one, or the value itself when it is the first. A result that only
## equals the best is not a new one.
func submit(id: StringName, value: int) -> Dictionary:
	if not _kinds.has(id):
		return {"known": false}
	var counted := clampi(value, -MAX_VALUE, MAX_VALUE)
	var first := not _held.has(id)
	var previous: int = _held.get(id, counted)
	var better := counted > previous if _kinds[id]["higher"] else counted < previous
	var improved := first or better
	if improved:
		_held[id] = counted
		beaten.emit(id, counted)
	return {
		"known": true, "value": counted, "new_best": improved, "first": first, "previous": previous
	}


## A line for a results screen after [method submit]: that this is a new
## best, or what the best still is. Nothing for the first result of a kind,
## which has nothing to be compared with, or for an unknown one.
static func line(result: Dictionary) -> String:
	if not result.get("known", false) or result.get("first", true):
		return ""
	if result["new_best"]:
		return TranslationServer.translate("New best! It was %d") % result["previous"]
	return TranslationServer.translate("Your best is %d") % result["previous"]


## The bests, for saving.
func to_dictionary() -> Dictionary:
	var saved := {}
	for id: StringName in _held:
		saved[String(id)] = _held[id]
	return saved


## Takes back what [method to_dictionary] gave. Kinds nobody defined and
## values that are not whole numbers are left out, so define before this.
func restore(saved: Variant) -> void:
	if not saved is Dictionary:
		return
	for key: Variant in saved:
		var id := StringName(str(key))
		var value: Variant = saved[key]
		if not _kinds.has(id) or not (value is int or value is float):
			continue
		if value is float and (is_nan(value) or is_inf(value) or value != floorf(value)):
			continue
		_held[id] = clampi(int(value), -MAX_VALUE, MAX_VALUE)


## Forgets every best, keeping what is defined.
func clear() -> void:
	_held.clear()
