class_name Tips
extends RefCounted
## The things a new player is told once, in order, and which of them are
## done with. The game says when each has been done or dismissed; this keeps
## the list and nothing else. The contract is contracts/behavior/app.md.

const MAX_TIPS := 64

var _order: Array[StringName] = []
var _texts: Dictionary = {}
var _done: Dictionary = {}


## Adds a tip after those already defined. Returns false, adding nothing,
## for an empty id or text, an id already used, or a full list.
func define(id: StringName, text: String) -> bool:
	if id == &"" or text.is_empty() or _texts.has(id) or _order.size() >= MAX_TIPS:
		return false
	_order.append(id)
	_texts[id] = text
	return true


func has(id: StringName) -> bool:
	return _texts.has(id)


## What a tip says, or nothing for an unknown one.
func text(id: StringName) -> String:
	return _texts.get(id, "")


func done(id: StringName) -> bool:
	return _done.has(id)


## The tips not yet done, in the order they were defined.
func pending() -> Array[StringName]:
	var left: Array[StringName] = []
	for id in _order:
		if not _done.has(id):
			left.append(id)
	return left


## Marks a tip as done. Returns true when that changed anything.
func complete(id: StringName) -> bool:
	if not _texts.has(id) or _done.has(id):
		return false
	_done[id] = true
	return true


## Makes every tip pending again.
func reset() -> void:
	_done.clear()


## The ids of the tips that are done, as JSON values, for saving.
func to_array() -> Array:
	var ids := []
	for id in _order:
		if _done.has(id):
			ids.append(String(id))
	return ids


## Takes in what [method to_array] gave. Ids it does not know are ignored,
## so tips can be added and removed between versions of a game.
func restore(saved: Variant) -> void:
	_done.clear()
	if not (saved is Array):
		return
	for given: Variant in saved:
		var id := StringName(str(given))
		if _texts.has(id):
			_done[id] = true
